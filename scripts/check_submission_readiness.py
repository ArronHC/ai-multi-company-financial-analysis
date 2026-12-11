"""Pure Python stdlib readiness gate checker for V2.0 course submission deliverables.

Validates:
1. Three required distinct video categories (promo <= 180s, demo, env setup), playability & non-empty streams.
2. Team evaluation workbook (`E5:E7` non-empty, distinct numeric values summing to 100, zero placeholders).
3. Absence of draft/confirmation placeholders in PPTX slides, 3 meeting minutes, test report, RTM, and group name.

Zero third-party imports (pure stdlib: zipfile, xml.etree.ElementTree, struct, shutil, subprocess).
"""
from __future__ import annotations

import argparse
import json
import re
import shutil
import struct
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile
from pathlib import Path

VIDEO_EXTS = {".mp4", ".mkv", ".mov", ".avi"}
PROMO_MAX_SECONDS = 180.0


def _parse_mp4_boxes(blob: bytes) -> dict:
    """Strict minimal ISO BMFF MP4 validator & mvhd duration parser (pure stdlib fallback)."""
    pos = 0
    total = len(blob)
    top_boxes: list[tuple[str, int, int]] = []
    while pos + 8 <= total:
        size = struct.unpack(">I", blob[pos : pos + 4])[0]
        box_type = blob[pos + 4 : pos + 8].decode("latin1", errors="replace")
        hdr = 8
        if size == 1:
            if pos + 16 > total:
                raise ValueError("Truncated extended MP4 box")
            size = struct.unpack(">Q", blob[pos + 8 : pos + 16])[0]
            hdr = 16
        elif size == 0:
            size = total - pos
        if size < hdr or pos + size > total:
            raise ValueError(f"Corrupted MP4 box '{box_type}' size={size}")
        top_boxes.append((box_type, pos + hdr, pos + size))
        pos += size

    types = {b[0] for b in top_boxes}
    if "ftyp" not in types or "moov" not in types or "mdat" not in types:
        raise ValueError("Missing required MP4 containers (ftyp/moov/mdat)")
    mdat_sizes = [end - start for bt, start, end in top_boxes if bt == "mdat"]
    if not any(s > 0 for s in mdat_sizes):
        raise ValueError("Empty mdat media payload")

    moov_start, moov_end = next((start, end) for bt, start, end in top_boxes if bt == "moov")
    duration_sec = None
    has_video_handler = False

    def walk(start: int, end: int) -> None:
        nonlocal duration_sec, has_video_handler
        p = start
        while p + 8 <= end:
            sz = struct.unpack(">I", blob[p : p + 4])[0]
            bt = blob[p + 4 : p + 8].decode("latin1", errors="replace")
            hdr = 8
            if sz == 1:
                if p + 16 > end:
                    break
                sz = struct.unpack(">Q", blob[p + 8 : p + 16])[0]
                hdr = 16
            elif sz == 0:
                sz = end - p
            if sz < hdr or p + sz > end:
                break
            body_s, body_e = p + hdr, p + sz
            if bt == "mvhd":
                ver = blob[body_s]
                if ver == 0 and body_s + 20 <= body_e:
                    timescale = struct.unpack(">I", blob[body_s + 12 : body_s + 16])[0]
                    dur = struct.unpack(">I", blob[body_s + 16 : body_s + 20])[0]
                    if timescale > 0:
                        duration_sec = dur / timescale
                elif ver == 1 and body_s + 32 <= body_e:
                    timescale = struct.unpack(">I", blob[body_s + 20 : body_s + 24])[0]
                    dur = struct.unpack(">Q", blob[body_s + 24 : body_s + 32])[0]
                    if timescale > 0:
                        duration_sec = dur / timescale
            elif bt == "hdlr" and body_s + 12 <= body_e:
                if blob[body_s + 8 : body_s + 12] == b"vide":
                    has_video_handler = True
            elif bt in ("trak", "mdia"):
                walk(body_s, body_e)
            p += sz

    walk(moov_start, moov_end)
    if not has_video_handler:
        raise ValueError("No video track ('vide' handler) found in MP4")
    if duration_sec is None or duration_sec <= 0:
        raise ValueError("Invalid or zero video duration")
    return {"duration": duration_sec, "method": "stdlib_mp4"}


def inspect_video(path: Path) -> dict:
    if not path.exists() or not path.is_file():
        return {"ok": False, "error": "文件不存在"}
    size = path.stat().st_size
    if size <= 0:
        return {"ok": False, "error": "空文件 (0 字节)"}

    ffprobe = shutil.which("ffprobe")
    if ffprobe:
        proc = subprocess.run(
            [
                ffprobe,
                "-v",
                "error",
                "-show_entries",
                "format=duration",
                "-show_entries",
                "stream=codec_type,duration",
                "-of",
                "json",
                str(path),
            ],
            capture_output=True,
            text=True,
            timeout=20,
            check=False,
        )
        if proc.returncode != 0:
            err = (proc.stderr or proc.stdout or "").strip().splitlines()
            return {"ok": False, "error": f"ffprobe 无法解析视频 ({err[-1] if err else 'exit ' + str(proc.returncode)})"}
        info = json.loads(proc.stdout)
        streams = info.get("streams") or []
        if not any(s.get("codec_type") == "video" for s in streams):
            return {"ok": False, "error": "未检测到有效视频流 (codec_type=video)"}
        raw_dur = (info.get("format") or {}).get("duration")
        try:
            dur = float(raw_dur)
        except (TypeError, ValueError):
            dur = 0.0
        if dur <= 0:
            return {"ok": False, "error": f"视频时长无效 ({raw_dur})"}
        return {"ok": True, "duration": dur, "method": "ffprobe"}

    # Fallback without ffprobe
    if path.suffix.lower() in (".mp4", ".mov"):
        try:
            res = _parse_mp4_boxes(path.read_bytes())
            return {"ok": True, **res}
        except Exception as exc:
            return {"ok": False, "error": f"MP4 容器解析失败: {exc}"}
    return {"ok": False, "error": f"缺少 ffprobe 且无法用标准库验证 {path.suffix} 视频格式"}


def check_videos(videos_dir: Path) -> list[str]:
    issues: list[str] = []
    files = (
        sorted(
            p for p in videos_dir.iterdir()
            if p.is_file() and p.suffix.lower() in VIDEO_EXTS
        )
        if videos_dir.exists() and videos_dir.is_dir()
        else []
    )

    promo = next((f for f in files if re.search(r"宣传片|promo", f.stem, re.I)), None)
    demo = next(
        (
            f for f in files
            if f != promo and re.search(r"演示|操作|demo", f.stem, re.I) and not re.search(r"搭建|环境|setup", f.stem, re.I)
        ),
        None,
    )
    setup = next(
        (f for f in files if f not in (promo, demo) and re.search(r"搭建|环境|setup", f.stem, re.I)),
        None,
    )

    missing = []
    if not promo:
        missing.append("项目宣传片(<=180秒，文件名含 宣传片/promo)")
    if not demo:
        missing.append("项目操作演示视频(现场兜底，文件名含 演示/操作/demo)")
    if not setup:
        missing.append("开发环境搭建视频(文件名含 搭建/环境/setup)")
    if missing:
        issues.append(
            f"视频缺失或类别不齐（需 3 类各至少 1 份，在 '{videos_dir}' 找到 {len(files)} 份视频；缺少：{'、'.join(missing)}）"
        )

    for label, f in [("项目宣传片", promo), ("项目操作演示视频", demo), ("开发环境搭建视频", setup)]:
        if f is None:
            continue
        meta = inspect_video(f)
        if not meta["ok"]:
            issues.append(f"{label} '{f.name}' 不可播放或无效：{meta['error']}")
            continue
        dur = float(meta["duration"])
        if label == "项目宣传片" and round(dur, 3) > PROMO_MAX_SECONDS:
            issues.append(f"项目宣传片 '{f.name}' 时长 {dur:.3f}s 超过课程上限 {int(PROMO_MAX_SECONDS)}s")
    return issues


def _xlsx_shared_strings(zf: zipfile.ZipFile) -> list[str]:
    if "xl/sharedStrings.xml" not in zf.namelist():
        return []
    root = ET.fromstring(zf.read("xl/sharedStrings.xml"))
    ns = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
    strings = []
    for si in root.findall(f"{ns}si"):
        parts = [t.text or "" for t in si.iter(f"{ns}t")]
        strings.append("".join(parts))
    return strings


def _xlsx_cells(zf: zipfile.ZipFile) -> list[tuple[str, dict[str, tuple[str | None, object]]]]:
    shared = _xlsx_shared_strings(zf)
    ns = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
    sheets = []
    wb_xml = ET.fromstring(zf.read("xl/workbook.xml"))
    sheet_names = [s.attrib.get("name", f"sheet{i+1}") for i, s in enumerate(wb_xml.iter(f"{ns}sheet"))]
    sheet_paths = sorted(
        (n for n in zf.namelist() if re.fullmatch(r"xl/worksheets/sheet\d+\.xml", n)),
        key=lambda p: int(re.search(r"(\d+)\.xml$", p).group(1)),
    )
    for idx, sp in enumerate(sheet_paths):
        sname = sheet_names[idx] if idx < len(sheet_names) else sp
        root = ET.fromstring(zf.read(sp))
        cells: dict[str, tuple[str | None, object]] = {}
        for c in root.iter(f"{ns}c"):
            ref = c.attrib.get("r", "")
            ctype = c.attrib.get("t")
            v_el = c.find(f"{ns}v")
            is_el = c.find(f"{ns}is")
            val: object = None
            if ctype == "s" and v_el is not None and v_el.text is not None:
                val = shared[int(v_el.text)]
            elif ctype == "inlineStr" and is_el is not None:
                val = "".join(t.text or "" for t in is_el.iter(f"{ns}t"))
            elif v_el is not None and v_el.text is not None:
                raw = v_el.text
                if ctype in (None, "n"):
                    try:
                        val = float(raw) if ("." in raw or "e" in raw.lower()) else int(raw)
                    except ValueError:
                        val = raw
                else:
                    val = raw
            cells[ref] = (ctype, val)
        sheets.append((sname, cells))
    return sheets


def check_eval_xlsx(path: Path) -> list[str]:
    issues: list[str] = []
    with zipfile.ZipFile(path) as zf:
        sheets = _xlsx_cells(zf)
    if not sheets:
        raise RuntimeError(f"Empty workbook: {path}")
    _, cells = sheets[0]
    vals = [cells.get(ref, (None, None))[1] for ref in ("E5", "E6", "E7")]
    if any(v is None or v == "" for v in vals):
        issues.append("分工评价 E5:E7 存在空值")
    elif not all(isinstance(v, (int, float)) and not isinstance(v, bool) for v in vals):
        issues.append(f"分工评价 E5:E7 须为数值 (当前: {vals})")
    elif round(sum(float(v) for v in vals), 4) != 100.0:
        issues.append(f"分工评价 E5:E7 总和={sum(float(v) for v in vals)} != 100")
    elif len({round(float(v), 4) for v in vals}) == 1:
        issues.append("分工评价 E5:E7 严禁所有成员均等分配")

    for sname, scells in sheets:
        for ref, (_, val) in scells.items():
            if isinstance(val, str) and re.search(r"待团队确认|待本人签字|待签字|草稿待补充|待补充", val):
                issues.append(f"分工评价[{sname}!{ref}] 存在未确认占位")
    return issues


def check_pptx(path: Path) -> list[str]:
    issues: list[str] = []
    with zipfile.ZipFile(path) as zf:
        slide_paths = sorted(
            (n for n in zf.namelist() if re.fullmatch(r"ppt/slides/slide\d+\.xml", n)),
            key=lambda p: int(re.search(r"(\d+)\.xml$", p).group(1)),
        )
        if not slide_paths:
            raise RuntimeError(f"No slides found in PPTX: {path}")
        ns = "{http://schemas.openxmlformats.org/drawingml/2006/main}"
        for idx, sp in enumerate(slide_paths, 1):
            root = ET.fromstring(zf.read(sp))
            text = "\n".join(el.text or "" for el in root.iter(f"{ns}t"))
            if re.search(r"待团队确认|草稿占位|草稿待办", text):
                issues.append(f"答辩PPT第{idx}页存在草稿/待确认占位")
    return issues


def check_xlsx_placeholders(path: Path, label: str) -> list[str]:
    issues: list[str] = []
    with zipfile.ZipFile(path) as zf:
        sheets = _xlsx_cells(zf)
    for sname, scells in sheets:
        for ref, (_, val) in scells.items():
            if isinstance(val, str) and "待团队确认" in val:
                issues.append(f"{label}[{sname}!{ref}] 存在待团队确认占位")
    return issues


def check_all(repo_root: Path, videos_dir: Path, group_name: str) -> list[str]:
    issues: list[str] = []
    issues.extend(check_videos(videos_dir))
    if re.search(r"待确认|第X小组", group_name):
        issues.append(f"小组名称仍为占位值 '{group_name}'，提交前须替换为真实小组编号")
    issues.extend(check_eval_xlsx(repo_root / "docs" / "release" / "小组人员分工评价.xlsx"))
    issues.extend(check_pptx(repo_root / "docs" / "release" / "答辩汇报_V2.0.pptx"))

    meetings = sorted((repo_root / "docs" / "pm").glob("会议记录_*.md"))
    if len(meetings) < 3:
        issues.append(f"会议记录不足 3 份 (当前 {len(meetings)})")
    for md in meetings:
        if re.search(r"待团队确认|待确认", md.read_text(encoding="utf-8")):
            issues.append(f"{md.name} 存在待团队确认项")

    issues.extend(check_xlsx_placeholders(
        repo_root / "docs" / "testing" / "基于AI智能体的多上市公司财务报表总览与分析系统_集成测试成绩书.xlsx",
        "集成测试成绩书",
    ))
    issues.extend(check_xlsx_placeholders(
        repo_root / "docs" / "rtm" / "基于AI智能体的多上市公司财务报表总览与分析系统_需求跟踪矩阵_V2.0.xlsx",
        "RTM",
    ))
    return issues


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate V2.0 submission readiness.")
    parser.add_argument("--repo-root", required=True)
    parser.add_argument("--videos-dir", required=True)
    parser.add_argument("--group-name", required=True)
    args = parser.parse_args()

    issues = check_all(Path(args.repo_root), Path(args.videos_dir), args.group_name)
    for item in issues:
        print(f"ISSUE:{item}")
    print(f"ISSUE_COUNT={len(issues)}")
    print(f"READY={str(len(issues) == 0).lower()}")
    print("GATE_CHECK_COMPLETE=1")
    return 0


if __name__ == "__main__":
    sys.exit(main())
