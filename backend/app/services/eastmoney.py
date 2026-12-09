"""Eastmoney F10 public statutory financial statement fetcher and normalizer
for `POST /api/v1/data-sources/sync-public`.
"""
from __future__ import annotations

import gzip
import json
import time
import urllib.request
from decimal import Decimal, ROUND_HALF_UP
from pathlib import Path

BASE_URL = "https://emweb.securities.eastmoney.com/PC_HSF10/NewFinanceAnalysis"
HEADERS = {
    "User-Agent": (
        "Mozilla/5.0 (Windows NT 10.0; Win64; x64) "
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/126.0.0.0 Safari/537.36"
    ),
    "Referer": "https://emweb.securities.eastmoney.com/",
    "Accept": "application/json, text/plain, */*",
}

DEFAULT_PERIODS = [
    ("2022-12", "2022-12-31", "FY"),
    ("2023-12", "2023-12-31", "FY"),
    ("2024-12", "2024-12-31", "FY"),
    ("2025-09", "2025-09-30", "Q3"),
    ("2025-12", "2025-12-31", "FY"),
    ("2026-09", "2026-09-30", "Q3"),
]

PERIOD_TO_DATE = {
    "03": ("03-31", "Q1"),
    "06": ("06-30", "H1"),
    "09": ("09-30", "Q3"),
    "12": ("12-31", "FY"),
}

STMT_LINE_ORDER = {
    1: [
        "CASH", "AR", "INV", "OTHER_CA", "CA_TOTAL",
        "FA", "INTANGIBLE", "NCA_TOTAL", "ASSET_TOTAL",
        "ST_DEBT", "AP", "CONTRACT_LIAB", "CL_TOTAL",
        "LT_DEBT", "NCL_TOTAL", "LIAB_TOTAL",
        "CAPITAL", "SURPLUS", "RETAINED", "PARENT_EQUITY", "EQUITY_TOTAL",
    ],
    2: [
        "REV", "COGS", "SELL_EXP", "ADMIN_EXP", "RND_EXP", "FIN_EXP",
        "OPEX", "INTEREST_EXP", "OPER_PROFIT", "TOTAL_PROFIT",
        "TAX_EXP", "NET_PROFIT", "PARENT_NET_PROFIT",
    ],
    3: [
        "OCF", "ICF", "CAPEX", "FCF_FIN",
    ],
}


def stock_to_em_code(stock_code: str) -> str:
    raw = (stock_code or "").strip().upper()
    if raw.endswith(".SZ"):
        return "SZ" + raw[:-3]
    if raw.endswith(".SH"):
        return "SH" + raw[:-3]
    if raw.startswith(("SZ", "SH")):
        return raw
    if raw.startswith(("6", "9")):
        return "SH" + raw
    return "SZ" + raw


def period_to_report_meta(period: str) -> tuple[str, str]:
    year, month = period.split("-")
    md, rtype = PERIOD_TO_DATE.get(month, (f"{month}-28", "M"))
    return f"{year}-{md}", rtype


def _to_wanyuan(val) -> Decimal | None:
    if val is None or val == "":
        return None
    return (Decimal(str(val)) / Decimal("10000")).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)


def _to_wanyuan_zero(val) -> Decimal:
    res = _to_wanyuan(val)
    return res if res is not None else Decimal("0.00")


def _fetch_json(url: str, retries: int = 2) -> dict:
    last_err = None
    for attempt in range(retries):
        try:
            req = urllib.request.Request(url, headers=HEADERS)
            with urllib.request.urlopen(req, timeout=20) as resp:
                raw = resp.read()
                if raw[:2] == b"\x1f\x8b" or resp.headers.get("Content-Encoding", "").lower() == "gzip":
                    raw = gzip.decompress(raw)
                return json.loads(raw.decode("utf-8"))
        except Exception as exc:
            last_err = exc
            time.sleep(0.5 * (attempt + 1))
    raise RuntimeError(f"东财公开财报接口请求失败：{last_err}")


def _fetch_rows(em_code: str, endpoint: str, report_dates: list[str]) -> dict[str, dict]:
    result: dict[str, dict] = {}
    for idx in range(0, len(report_dates), 5):
        chunk = report_dates[idx:idx + 5]
        url = (
            f"{BASE_URL}/{endpoint}"
            f"?companyType=4&reportDateType=0&reportType=1&dates={','.join(chunk)}&code={em_code}"
        )
        payload = _fetch_json(url)
        for row in payload.get("data") or []:
            rdate = str(row.get("REPORT_DATE", ""))[:10]
            if rdate in chunk:
                result[rdate] = row
    return result


def map_balance_sheet(row: dict) -> dict[str, Decimal]:
    mapped = {
        "CASH": _to_wanyuan_zero(row.get("MONETARYFUNDS")),
        "AR": _to_wanyuan_zero(row.get("ACCOUNTS_RECE")),
        "INV": _to_wanyuan_zero(row.get("INVENTORY")),
        "OTHER_CA": _to_wanyuan_zero(row.get("OTHER_CURRENT_ASSET")),
        "CA_TOTAL": _to_wanyuan(row.get("TOTAL_CURRENT_ASSETS")),
        "FA": _to_wanyuan_zero(row.get("FIXED_ASSET")),
        "INTANGIBLE": _to_wanyuan_zero(row.get("INTANGIBLE_ASSET")),
        "NCA_TOTAL": _to_wanyuan(row.get("TOTAL_NONCURRENT_ASSETS")),
        "ASSET_TOTAL": _to_wanyuan(row.get("TOTAL_ASSETS")),
        "ST_DEBT": _to_wanyuan_zero(row.get("SHORT_LOAN")),
        "AP": _to_wanyuan_zero(row.get("ACCOUNTS_PAYABLE")),
        "CONTRACT_LIAB": _to_wanyuan_zero(row.get("CONTRACT_LIAB")),
        "CL_TOTAL": _to_wanyuan(row.get("TOTAL_CURRENT_LIAB")),
        "LT_DEBT": _to_wanyuan_zero(row.get("LONG_LOAN")),
        "NCL_TOTAL": _to_wanyuan(row.get("TOTAL_NONCURRENT_LIAB")),
        "LIAB_TOTAL": _to_wanyuan(row.get("TOTAL_LIABILITIES")),
        "CAPITAL": _to_wanyuan_zero(row.get("SHARE_CAPITAL")),
        "SURPLUS": _to_wanyuan_zero(row.get("SURPLUS_RESERVE")),
        "RETAINED": _to_wanyuan_zero(row.get("UNASSIGN_RPOFIT")),
        "PARENT_EQUITY": _to_wanyuan(row.get("TOTAL_PARENT_EQUITY")),
        "EQUITY_TOTAL": _to_wanyuan(row.get("TOTAL_EQUITY")),
    }
    return {k: v for k, v in mapped.items() if v is not None}


def map_income_statement(row: dict) -> dict[str, Decimal]:
    rev = _to_wanyuan(row.get("OPERATE_INCOME"))
    if rev is None:
        rev = _to_wanyuan(row.get("TOTAL_OPERATE_INCOME"))
    sell = _to_wanyuan_zero(row.get("SALE_EXPENSE"))
    admin = _to_wanyuan_zero(row.get("MANAGE_EXPENSE"))
    rnd = _to_wanyuan_zero(row.get("RESEARCH_EXPENSE"))
    fin = _to_wanyuan_zero(row.get("FINANCE_EXPENSE"))
    opex = (sell + admin + rnd + fin).quantize(Decimal("0.01"), rounding=ROUND_HALF_UP)
    interest_raw = row.get("FE_INTEREST_EXPENSE")
    interest = _to_wanyuan_zero(interest_raw) if interest_raw is not None else max(fin, Decimal("0.00"))
    mapped = {
        "REV": rev,
        "COGS": _to_wanyuan(row.get("OPERATE_COST")),
        "SELL_EXP": sell,
        "ADMIN_EXP": admin,
        "RND_EXP": rnd,
        "FIN_EXP": fin,
        "OPEX": opex,
        "INTEREST_EXP": interest,
        "OPER_PROFIT": _to_wanyuan(row.get("OPERATE_PROFIT")),
        "TOTAL_PROFIT": _to_wanyuan(row.get("TOTAL_PROFIT")),
        "TAX_EXP": _to_wanyuan_zero(row.get("INCOME_TAX")),
        "NET_PROFIT": _to_wanyuan(row.get("NETPROFIT")),
        "PARENT_NET_PROFIT": _to_wanyuan(row.get("PARENT_NETPROFIT")),
    }
    return {k: v for k, v in mapped.items() if v is not None}


def map_cash_flow(row: dict) -> dict[str, Decimal]:
    mapped = {
        "OCF": _to_wanyuan(row.get("NETCASH_OPERATE")),
        "CAPEX": _to_wanyuan_zero(row.get("CONSTRUCT_LONG_ASSET")),
        "ICF": _to_wanyuan(row.get("NETCASH_INVEST")),
        "FCF_FIN": _to_wanyuan(row.get("NETCASH_FINANCE")),
    }
    return {k: v for k, v in mapped.items() if v is not None}


def fetch_company_periods(stock_code: str, periods: list[str] | None = None, *, use_local_snapshot: bool = False) -> list[dict]:
    target = [(p, *period_to_report_meta(p)) for p in periods] if periods else list(DEFAULT_PERIODS)
    if use_local_snapshot:
        snapshot_path = Path(__file__).resolve().parents[3] / "data" / "verified_financials.json"
        if snapshot_path.exists():
            doc = json.loads(snapshot_path.read_text(encoding="utf-8"))
            wanted_periods = {p for p, _, _ in target}
            for item in doc.get("companies", []):
                if item.get("stock_code", "").upper() == (stock_code or "").upper():
                    out = []
                    for entry in item.get("periods", []):
                        if entry["period"] in wanted_periods:
                            out.append({
                                "period": entry["period"],
                                "report_date": entry["report_date"],
                                "report_type": entry["report_type"],
                                "disclosure_date": entry.get("disclosure_date"),
                                "source_name": entry.get("source_name") or "东方财富公开财报(沪深交易所法定披露)",
                                "source_urls": entry.get("source_urls", {}),
                                "statements": {
                                    int(st): {k: Decimal(str(v)) for k, v in lines.items()}
                                    for st, lines in entry["statements"].items()
                                },
                            })
                    return out

    em_code = stock_to_em_code(stock_code)
    dates = [rdate for _, rdate, _ in target]
    bs_rows = _fetch_rows(em_code, "zcfzbAjaxNew", dates)
    is_rows = _fetch_rows(em_code, "lrbAjaxNew", dates)
    cf_rows = _fetch_rows(em_code, "xjllbAjaxNew", dates)

    records = []
    for period, rdate, rtype in target:
        if rdate not in bs_rows or rdate not in is_rows or rdate not in cf_rows:
            continue
        bs_map = map_balance_sheet(bs_rows[rdate])
        is_map = map_income_statement(is_rows[rdate])
        cf_map = map_cash_flow(cf_rows[rdate])
        disclosure_date = str(bs_rows[rdate].get("NOTICE_DATE") or is_rows[rdate].get("NOTICE_DATE") or "")[:10] or None
        records.append({
            "period": period,
            "report_date": rdate,
            "report_type": rtype,
            "disclosure_date": disclosure_date,
            "source_name": "东方财富公开财报(沪深交易所法定披露)",
            "source_urls": {
                "balance_sheet": f"{BASE_URL}/zcfzbAjaxNew?companyType=4&reportDateType=0&reportType=1&dates={rdate}&code={em_code}",
                "income_statement": f"{BASE_URL}/lrbAjaxNew?companyType=4&reportDateType=0&reportType=1&dates={rdate}&code={em_code}",
                "cash_flow": f"{BASE_URL}/xjllbAjaxNew?companyType=4&reportDateType=0&reportType=1&dates={rdate}&code={em_code}",
            },
            "statements": {1: bs_map, 2: is_map, 3: cf_map},
        })
    return records
