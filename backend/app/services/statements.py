import csv
import io
import re
import zipfile
from decimal import Decimal, InvalidOperation
from difflib import get_close_matches
from hashlib import sha256
from pathlib import PurePosixPath

from openpyxl import load_workbook
from pypdf import PdfReader

from app.core.errors import DomainError, require
from app.core.security import identifier, now
from app.models.database import as_dict

MAX_FILE_SIZE = 8 * 1024 * 1024
MAX_ROWS = 5000
TYPES = {1: "资产负债表", 2: "利润表", 3: "现金流量表"}
TYPE_CODES = {"bs": 1, "balance": 1, "balance_sheet": 1, "is": 2, "pl": 2, "profit": 2,
              "income": 2, "income_statement": 2, "cf": 3, "cashflow": 3, "cash_flow": 3,
              "cash_flow_statement": 3}
TYPE_CODES.update({str(key): key for key in TYPES})
TYPE_CODES.update({value: key for key, value in TYPES.items()})
ACCOUNT_TYPES = {"资产": 1, "负债": 1, "权益": 1, "损益": 2, "现金流": 3,
                 "ASSET": 1, "LIABILITY": 1, "EQUITY": 1, "PROFIT": 2, "CASHFLOW": 3}


def statement_type(value):
    result = TYPE_CODES.get(str(value).strip().lower())
    require(result, "报表类型无效")
    return result


def group(ctx, company_id, period, stmt_type=None):
    filters = {"company_id": company_id, "period": period}
    if stmt_type is not None:
        filters["stmt_type"] = stmt_type
    return ctx.all("fin_statement_header", **filters)


def sorted_versions(headers):
    return sorted(headers, key=lambda item: (item.period, item.version_num, item.header_id), reverse=True)


def active_headers(ctx, company_id, period):
    return ctx.all("fin_statement_header", company_id=company_id, period=period, is_active=1)


def ordered_lines(ctx, header_id):
    return sorted(ctx.all("fin_statement", header_id=header_id), key=lambda line: (line.line_no, line.stmt_id))


def raw_lines(ctx, header):
    missing = set(ctx.state("statement_missing", header.header_id) or [])
    return [(line, None if line.account_code in missing else Decimal(str(line.amount)))
            for line in ordered_lines(ctx, header.header_id)]


def details(ctx, header):
    accounts = {account.account_code: account.std_code for account in ctx.all("fin_account")}
    entries = []
    for line, amount in raw_lines(ctx, header):
        if ctx.account_allowed(header.company_id, line.account_code, accounts.get(line.account_code), line.account_name):
            entries.append(as_dict(line) | {"amount": amount, "is_low_confidence": line.parse_confidence < 80})
    return {"header": as_dict(header), "lines": entries}


def add_mapping(ctx, body):
    ctx.need("fin_stmt_template", body.template_id)
    account = ctx.one("fin_account", std_code=body.std_code, status=1)
    require(account, "标准科目不存在")
    ctx.lock(f"mapping:{body.template_id}")
    require(not ctx.one("fin_account_mapping", template_id=body.template_id, source_account_name=body.source_account_name),
            "来源科目映射已存在", 409)
    require(not ctx.one("fin_account_mapping", template_id=body.template_id, std_code=body.std_code),
            "标准科目在模板中已被映射", 409)
    return as_dict(ctx.add("fin_account_mapping", template_id=body.template_id,
        source_account_name=body.source_account_name, std_account_id=account.account_id, std_code=account.std_code,
        created_at=now(), updated_at=now()))


def cell_text(value):
    if isinstance(value, float) and value.is_integer():
        return str(int(value))
    return str(value).strip() if value is not None else ""


def rows_from_file(filename, content, stmt_type):
    extension = PurePosixPath(filename.replace("\\", "/")).suffix.lower()
    if extension == ".csv":
        decoded = None
        for encoding in ("utf-8-sig", "gb18030"):
            try:
                decoded = content.decode(encoding)
                break
            except UnicodeDecodeError:
                continue
        require(decoded is not None, "CSV 须采用 UTF-8 或 GB18030 编码")
        dialect = csv.excel
        try:
            dialect = csv.Sniffer().sniff(decoded[:4096], delimiters=",;\t")
        except csv.Error:
            pass
        return list(csv.reader(io.StringIO(decoded), dialect))
    if extension == ".xlsx":
        with zipfile.ZipFile(io.BytesIO(content)) as zipped:
            require(sum(item.file_size for item in zipped.infolist()) <= 32 * 1024 * 1024,
                    "Excel 解压内容过大")
        workbook = load_workbook(io.BytesIO(content), read_only=True, data_only=True)
        try:
            sheet = next((item for item in workbook.worksheets if TYPES[stmt_type] in item.title), workbook.active)
            return list(sheet.iter_rows(values_only=True, max_row=min(sheet.max_row or MAX_ROWS + 1, MAX_ROWS + 1),
                                        max_col=min(sheet.max_column or 50, 50)))
        finally:
            workbook.close()
    if extension == ".pdf":
        reader = PdfReader(io.BytesIO(content))
        require(not reader.is_encrypted and len(reader.pages) <= 50, "PDF 文件加密或页数超过 50 页")
        lines = []
        for page in reader.pages:
            for line in (page.extract_text() or "").splitlines():
                match = re.match(r"(.+?)\s+((?:[+-]?\d[\d,]*(?:\.\d+)?)|[-—])\s*$", line)
                if match:
                    lines.append([match[1], match[2]])
        return lines
    raise DomainError(400, "仅支持 CSV、XLSX 和文本型 PDF 报表")


def parse_amount(value):
    value = cell_text(value).replace("，", ",").replace(",", "").replace(" ", "")
    if value in {"", "-", "–", "—", "N/A", "n/a"}:
        return None
    if value.startswith(("(", "（")) and value.endswith((")", "）")):
        value = "-" + value[1:-1]
    try:
        number = Decimal(value)
        if number.is_finite() and abs(number) < Decimal("1e15"):
            return number.quantize(Decimal("0.0001"))
    except InvalidOperation:
        pass
    return None


def normalize(value):
    return re.sub(r"\s+", "", cell_text(value)).upper().rstrip("：:")


def parse(ctx, filename, content, template, stmt_type):
    require(content and len(content) <= MAX_FILE_SIZE, "报表文件为空或超过 8 MiB")
    try:
        records = rows_from_file(filename, content, stmt_type)
    except DomainError:
        raise
    except Exception:
        raise DomainError(400, "报表文件损坏或格式无法读取") from None
    require(len(records) <= MAX_ROWS, "单份报表不得超过 5000 行")
    accounts = ctx.all("fin_account", status=1)
    addresses = {normalize(key): account for account in accounts for key in
                 (account.account_code, account.account_name, account.std_code) if key}
    mappings = {normalize(item.source_account_name): ctx.get("fin_account", item.std_account_id)
                for item in ctx.all("fin_account_mapping", template_id=template.template_id, map_status=1)}
    config = as_dict(template)["structure_config"] or {}
    aliases = {"code": {"科目编码", "科目代码", "ACCOUNT_CODE", "STD_CODE", "编码"},
               "name": {"科目", "科目名称", "项目", "ACCOUNT_NAME", "名称"},
               "amount": {"金额", "期末余额", "本期金额", "AMOUNT", "本月金额", "期末数", "本期数", "期末金额"}}
    indices = {}
    parsed = {}
    for number, record in enumerate(records, 1):
        cells = [normalize(item) for item in record]
        if not any(cells):
            continue
        if any(cell in aliases["amount"] for cell in cells):
            if any(cell in aliases["code"] | aliases["name"] for cell in cells):
                indices = {key: next((i for i, item in enumerate(cells) if item in options), None)
                           for key, options in aliases.items()}
                continue
        if not indices and isinstance(config, dict) and isinstance(config.get("columns"), dict):
            indices = {key: value for key, value in config["columns"].items() if isinstance(value, int) and value >= 0}
        if len(record) < 2:
            continue

        def value_at(key, default=None):
            index = indices.get(key, default)
            return record[index] if index is not None and index < len(record) else None

        code = normalize(value_at("code", 0))
        label = normalize(value_at("name", 1 if len(record) > 2 else 0)) or code
        if not label or any(label.startswith(prefix) for prefix in ("单位", "编制单位", "制表", "注：", "报告期")):
            continue
        amount = parse_amount(value_at("amount", len(record) - 1))
        account = mappings.get(label) or addresses.get(code) or addresses.get(label)
        confidence = 100
        if not account and label:
            near = get_close_matches(label, addresses.keys(), n=1, cutoff=0.76)
            if near:
                account = addresses[near[0]]
                confidence = 72
        if not account and amount is None:
            continue
        if account:
            require(ACCOUNT_TYPES.get(account.category, stmt_type) == stmt_type,
                    f"科目 {account.account_code} 不属于所选报表类型")
            key = account.account_code
            name = account.account_name
        else:
            key = f"UNMAPPED-{number}"
            name = cell_text(value_at("name", 1 if len(record) > 2 else 0))[:120] or label[:120]
            confidence = 45
        if amount is None:
            confidence = min(confidence, 45)
        require(key not in parsed, f"科目 {key} 在同一报表中重复出现")
        parsed[key] = {"account_id": account.account_id if account else None, "account_code": key,
                       "account_name": name, "amount": amount, "parse_confidence": confidence, "line_no": number}
    require(parsed, "未识别到报表明细，请检查文件列名或科目映射")
    return list(parsed.values())


def upload(ctx, filename, content, company_id, period, stmt_type, template_id, confirmed):
    ctx.company(company_id)
    template = ctx.need("fin_stmt_template", template_id)
    require(template.status == 1 and template.stmt_type in (0, stmt_type), "报表模板已停用或与报表类型不匹配")
    require(confirmed or not group(ctx, company_id, period, stmt_type), "报表已存在，请确认后生成新版本", 409)
    lines = parse(ctx, filename, content, template, stmt_type)
    ctx.lock(f"statement:{company_id}:{period}")
    versions = group(ctx, company_id, period, stmt_type)
    require(confirmed or not versions, "报表已存在，请确认后生成新版本", 409)
    numbers = [int(match[1]) for item in versions if (match := re.fullmatch(r"V1\.(\d+)", item.version))]
    version = f"V1.{max(numbers, default=-1) + 1}"
    version_num = max((item.version_num for item in versions), default=0) + 1
    low = sum(line["parse_confidence"] < 80 for line in lines)
    moment = now()
    header = ctx.add("fin_statement_header", company_id=company_id, stmt_type=stmt_type, period=period,
        version=version, version_num=version_num, template_id=template_id, created_by=ctx.uid,
        source_file_name=PurePosixPath(filename.replace("\\", "/")).name[:200],
        parse_status="needs_review" if low else "parsed", created_at=moment, updated_at=moment)
    missing = []
    for line in lines:
        if line["amount"] is None:
            missing.append(line["account_code"])
            line["amount"] = 0
        ctx.add("fin_statement", header_id=header.header_id, company_id=company_id, period=period,
                stmt_type=stmt_type, version=version_num, review_status=0, created_at=moment, updated_at=moment, **line)
    if missing:
        ctx.save_state("statement_missing", header.header_id, missing)
    ctx.audit(target_id=header.header_id, after_val={"version": version})
    return details(ctx, header) | {"low_confidence_count": low}


def mutable(ctx, identity, revision):
    header = ctx.scoped_get("fin_statement_header", identity)
    ctx.lock(f"statement:{header.company_id}:{header.period}")
    ctx.session.refresh(header)
    archived = header.parse_status == "archived" or header.activated_at or header.version.startswith("V0.")
    require(not header.is_active and not archived, "生效或历史版本为只读")
    require(header.revision == revision, "报表版本已变更，请刷新后重试", 409)
    return header


def change_header(ctx, header, **changes):
    ctx.change(header, **changes, revision=header.revision + 1, updated_at=now())
    return as_dict(header)


def correct_line(ctx, identity, line_id, body):
    header = mutable(ctx, identity, body.revision)
    line = ctx.one("fin_statement", header_id=identity, stmt_id=line_id)
    require(line, "报表明细不存在", 404)
    account = ctx.get("fin_account", line.account_id) if line.account_id else None
    require(ctx.account_allowed(header.company_id, line.account_code, account.std_code if account else None),
            "无权修改该科目", 403)
    missing = set(ctx.state("statement_missing", identity) or [])
    old = line.amount if line.account_code not in missing else None
    if line.account_code in missing:
        missing.remove(line.account_code)
        ctx.save_state("statement_missing", identity, sorted(missing))
    ctx.change(line, amount=body.amount, review_status=0, updated_at=now())
    ctx.delete_state("statement_reconciled", identity)
    updated = change_header(ctx, header, is_reviewed=0, is_reconciled=0, review_note=None,
                            reviewer_id=None, reviewed_at=None)
    ctx.audit(target_id=line_id, before_val={"amount": old}, after_val={"amount": body.amount})
    return as_dict(line) | {key: updated[key] for key in ("revision", "is_reviewed", "is_reconciled")}


def review(ctx, identity, body):
    header = mutable(ctx, identity, body.revision)
    require(body.review_note.strip(), "请填写人工复核说明")
    if body.approved:
        require(not ctx.state("statement_missing", identity), "存在未补齐的金额，请先修正明细")
    else:
        ctx.delete_state("statement_reconciled", identity)
    for line in ordered_lines(ctx, identity):
        ctx.change(line, review_status=int(body.approved))
    return change_header(ctx, header, is_reviewed=int(body.approved), review_note=body.review_note.strip(),
                         reviewer_id=ctx.uid, reviewed_at=now(), **({} if body.approved else {"is_reconciled": 0}))


def comparison_headers(ctx, target):
    available = sorted_versions(group(ctx, target.company_id, target.period))
    selected = {target.stmt_type: target}
    for kind in TYPES.keys() - {target.stmt_type}:
        candidates = [row for row in available if row.stmt_type == kind]
        active = next((row for row in candidates if row.is_active), None)
        candidate = next((row for row in candidates if row.is_reviewed and
                          row.parse_status != "archived" and not row.activated_at and
                          not row.version.startswith("V0.")), None)
        if active or candidate:
            selected[kind] = active or candidate
    return selected


def financial_values(ctx, headers):
    accounts = {account.account_code: account.std_code or account.account_code for account in ctx.all("fin_account")}
    values = {}
    for header in headers:
        for line, amount in raw_lines(ctx, header):
            if amount is not None:
                values[accounts.get(line.account_code, line.account_code)] = amount
    return values


def signature(ctx, selected):
    entries = []
    for kind, header in sorted(selected.items()):
        amounts = sorted((row.account_code, str(amount)) for row, amount in raw_lines(ctx, header))
        entries.append([kind, header.header_id, sha256(repr(amounts).encode()).hexdigest()])
    return entries


def reconciliation_signature(ctx, header, selected):
    previous = active_headers(ctx, header.company_id, prior_period(header.period))
    return {"same_period": signature(ctx, selected), "previous_period": signature(
        ctx, {row.stmt_type: row for row in previous if row.stmt_type == 1}
    )}


def prior_period(period, lag=1):
    year, month = map(int, period.split("-"))
    if lag == 0:
        return period
    if lag == 12:
        return f"{year - 1:04}-{month:02}"
    if month in (3, 6, 9, 12):
        # Statutory reporting periods (Q1/H1/Q3/FY) compare against prior year same statutory period.
        return f"{year - lag:04}-{month:02}"
    total = year * 12 + month - 1 - lag
    year, month = divmod(total, 12)
    return f"{year:04}-{month + 1:02}"


def reconciliation_rules(ctx, header, selected):
    values = financial_values(ctx, selected.values())
    previous = financial_values(ctx, active_headers(ctx, header.company_id, prior_period(header.period)))
    v = values.get
    rules = []

    def equation(code, name, left, operands, required=True):
        if not required and (left is None or any(value is None for _, value in operands)):
            return
        right = sum(sign * val for sign, val in operands) if all(value is not None for _, value in operands) else None
        rules.append((code, name, left, right))

    is_full_cas = any(v(k) is not None for k in ("NCA_TOTAL", "NCL_TOTAL", "PARENT_EQUITY", "TOTAL_PROFIT", "ICF"))

    equation("RC-BS-BALANCE", "资产＝负债＋权益", v("ASSET_TOTAL"), [(1, v("LIAB_TOTAL")), (1, v("EQUITY_TOTAL"))])
    if is_full_cas:
        equation("RC-BS-STRUCTURE", "流动资产＋非流动资产＝资产总计", v("ASSET_TOTAL"),
                 [(1, v("CA_TOTAL")), (1, v("NCA_TOTAL"))], required=False)
        equation("RC-LIAB-STRUCTURE", "流动负债＋非流动负债＝负债合计", v("LIAB_TOTAL"),
                 [(1, v("CL_TOTAL")), (1, v("NCL_TOTAL"))], required=False)
    else:
        equation("RC-BS-CA", "流动资产明细＝流动资产合计", v("CA_TOTAL"),
                 [(1, v(code)) for code in ("CASH", "AR", "INV", "OTHER_CA")], required=False)
        equation("RC-BS-EQUITY", "权益明细＝所有者权益合计", v("EQUITY_TOTAL"),
                 [(1, v(code)) for code in ("CAPITAL", "SURPLUS", "RETAINED")], required=False)

    if v("TOTAL_PROFIT") is not None:
        equation("RC-PNL", "利润总额减所得税费用＝净利润", v("NET_PROFIT"),
                 [(1, v("TOTAL_PROFIT")), (-1, v("TAX_EXP"))])
    else:
        equation("RC-PNL", "营业收入减成本及费用＝净利润", v("NET_PROFIT"),
                 [(1, v("REV")), (-1, v("COGS")), (-1, v("OPEX")), (-1, v("INTEREST_EXP")), (-1, v("TAX_EXP"))])

    equation("RC-RETAINED", "期初未分配利润加净利润及分配调整＝期末未分配利润", v("RETAINED"),
             [(1, previous.get("RETAINED")), (1, v("NET_PROFIT")), (1, v("RETAINED_ADJUSTMENT"))], required=False)
    cf = v("OCF")
    cf_present = int(v("OCF") is not None) + int(v("ICF") is not None or v("CAPEX") is not None) + int(v("FCF_FIN") is not None)
    equation("RC-CF-COMPONENTS", "现金流量表三类活动净额齐备", Decimal(3), [(1, Decimal(cf_present))])
    if not is_full_cas:
        equation("RC-CASH-CHANGE", "现金期初余额加三类活动现金流＝期末现金", v("CASH"),
                 [(1, previous.get("CASH")), (1, cf), (-1, v("CAPEX")), (1, v("FCF_FIN"))], required=False)
    return rules


def reconcile(ctx, identity, revision):
    header = mutable(ctx, identity, revision)
    selected = comparison_headers(ctx, header)
    ids = {str(kind): value.header_id for kind, value in selected.items()}
    values = financial_values(ctx, selected.values())
    is_full_cas = any(values.get(k) is not None for k in ("NCA_TOTAL", "NCL_TOTAL", "PARENT_EQUITY", "TOTAL_PROFIT", "ICF"))
    threshold = Decimal("0.15") if is_full_cas else Decimal("0.01")
    run = identifier("REC")
    results = []
    moment = now()
    all_rules = reconciliation_rules(ctx, header, selected)
    if len(selected) != len(TYPES):
        all_rules.insert(0, ("RC-COMPLETE", "同期间三大报表齐备", Decimal(len(selected)), Decimal(len(TYPES))))
    for code, name, left, right in all_rules:
        difference = left - right if left is not None and right is not None else None
        passed = difference is not None and abs(difference) <= threshold
        row = ctx.add("fin_reconciliation", company_id=header.company_id, period=header.period, header_id=identity,
                      recon_run_id=run, related_headers=ids, rule_code=code, rule_name=name, rule_version="V2.0",
                      left_value=left, right_value=right, diff_value=difference, threshold=threshold,
                      check_status=int(passed), reviewer_id=ctx.uid, checked_at=moment, created_at=moment,
                      review_note="通过" if passed else ("缺少参与勾稽的科目" if difference is None else "偏差超过容限"))
        results.append(as_dict(row))
    passed = all(row["check_status"] for row in results)
    if passed:
        ctx.save_state("statement_reconciled", identity, reconciliation_signature(ctx, header, selected))
    else:
        ctx.delete_state("statement_reconciled", identity)
    after = change_header(ctx, header, is_reconciled=int(passed))
    return {"recon_run_id": run, "passed": passed, "items": results, "revision": after["revision"], "header": after}


def activate(ctx, identity, body):
    header = mutable(ctx, identity, body.revision)
    require(header.is_reviewed and header.is_reconciled, "版本必须人工复核且勾稽通过后方可生效")
    selected = comparison_headers(ctx, header)
    require(ctx.state("statement_reconciled", identity) == reconciliation_signature(ctx, header, selected),
            "勾稽口径已变更，请重新运行勾稽")
    previous = ctx.one("fin_statement_header", company_id=header.company_id, stmt_type=header.stmt_type,
                       period=header.period, is_active=1)
    previous_version = previous.version if previous else None
    if previous:
        change_header(ctx, previous, is_active=0, parse_status="archived")
        for line in ordered_lines(ctx, previous.header_id):
            ctx.change(line, is_active=0, updated_at=now())
    updated = change_header(ctx, header, is_active=1, activated_by=ctx.uid, activated_at=now(),
                           adjust_reason=body.adjust_reason)
    for line in ordered_lines(ctx, identity):
        ctx.change(line, is_active=1, updated_at=now())
    ctx.audit(action_type="activate", target_id=identity, before_val={"version": previous_version},
              after_val={"version": header.version}, change_reason=body.adjust_reason or "")
    return {"activated_header": updated, "previous_active_version": previous_version}


def diff_versions(ctx, left_id, right_id):
    left = ctx.scoped_get("fin_statement_header", left_id)
    right = ctx.scoped_get("fin_statement_header", right_id)
    require((left.company_id, left.period, left.stmt_type) == (right.company_id, right.period, right.stmt_type),
            "仅可比较同上市公司主体、期间和类型的报表版本")
    a = details(ctx, left)
    b = details(ctx, right)
    a_rows = {row["account_code"]: row for row in a["lines"]}
    b_rows = {row["account_code"]: row for row in b["lines"]}
    diffs = []
    for key in sorted(a_rows.keys() | b_rows.keys()):
        first, second = a_rows.get(key, {}), b_rows.get(key, {})
        x, y = first.get("amount"), second.get("amount")
        diffs.append({"account_code": key, "account_name": (second or first)["account_name"], "left_amount": x,
                      "right_amount": y, "diff": y - x if x is not None and y is not None else None})
    return {"left": a["header"], "right": b["header"], "diffs": diffs}


def multi_period(ctx, company_id, stmt_type, periods):
    ctx.company(company_id)
    combined = {}
    for index, period in enumerate(periods):
        header = ctx.one("fin_statement_header", company_id=company_id, period=period, stmt_type=stmt_type, is_active=1)
        if not header:
            continue
        for line in details(ctx, header)["lines"]:
            key = line["account_code"]
            row = combined.setdefault(key, {"account_code": key, "account_name": line["account_name"],
                                            "values": [None] * len(periods)})
            row["values"][index] = line["amount"]
    for row in combined.values():
        values = row["values"]
        changes = [None]
        for before, after in zip(values, values[1:]):
            changes.append((after - before) / abs(before) * 100 if before and after is not None else None)
        row.update(mom_pct=changes, alert_flag=any(value is not None and abs(value) >= 20 for value in changes))
    return {"periods": periods, "rows": [combined[key] for key in sorted(combined)]}



