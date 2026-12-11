import asyncio
import csv
import io
import json
import logging
import re
import time
from contextlib import asynccontextmanager, suppress
from datetime import datetime, timedelta
from decimal import Decimal, InvalidOperation
from hashlib import sha256
from urllib.parse import urlsplit

import httpx
from croniter import croniter

from app.adapters import outbound
from app.core.errors import DomainError, require
from app.core.security import decrypt_credential, encrypt_credential, identifier, now
from app.models.database import Repository, as_dict

logger = logging.getLogger(__name__)
MONTH = re.compile(r"\d{4}-(0[1-9]|1[0-2])")


def setting(repo, code, default):
    row = repo.one("sys_param", param_code=code)
    return row.param_value if row else default


def next_run(cron, start=None):
    if not cron:
        return None
    require(len(cron.split()) == 5 and croniter.is_valid(cron), "抽取频率须为合法的五段 Cron 表达式")
    return croniter(cron, start or now()).get_next(datetime)


def set_schedule(repo, row, cron, retry_times, retry_interval_sec, **changes):
    due_at = next_run(cron)
    repo.change(row, extract_freq=cron, retry_times=retry_times, retry_interval_sec=retry_interval_sec,
                updated_at=now(), **changes)
    repo.save_state("etl_schedule", row.source_id, {
        "due_at": due_at.isoformat() if due_at else None, "attempt": 0,
    })
    return as_dict(row) | {"next_run_at": due_at}


def save_source(ctx, body):
    ctx.company(body.company_id)
    outbound.check_endpoint(ctx.settings, body.endpoint)
    ctx.lock("source-directory")
    row = ctx.one("data_source", source_code=body.source_code)
    if row:
        ctx.company(row.company_id)
        require(row.company_id == body.company_id, "已有数据源不能迁移上市公司主体", 409)
        ctx.lock(f"etl:{row.source_id}")
        ctx.session.refresh(row)
    options = {}
    for key in ("extract_freq", "retry_times", "retry_interval_sec"):
        options[key] = getattr(body, key) if not row or key in body.model_fields_set else getattr(row, key)
    next_run(options["extract_freq"])
    config = as_dict(row)["conn_config"].copy() if row else {}
    if isinstance(config.get("endpoint"), str) and config["endpoint"] != body.endpoint:
        require(not config.get("token_enc") or body.token not in (None, "***"), "更改地址时请重新提供或清空凭证")
    config["endpoint"] = body.endpoint
    if body.token is not None and body.token != "***":
        config["token_enc"] = encrypt_credential(ctx.settings, body.token)
    values = dict(source_name=body.source_name, source_type=body.source_type, conn_config=config,
                  operator_id=ctx.uid, status=1, is_deleted=0, updated_at=now())
    if body.field_map is not None:
        values["field_map"] = body.field_map
    if body.clean_strategy is not None:
        values["clean_strategy"] = body.clean_strategy
    if row:
        ctx.change(row, **values)
    else:
        row = ctx.add("data_source", source_code=body.source_code, company_id=body.company_id, **values)
    ctx.audit(target_id=row.source_id)
    return set_schedule(ctx, row, options["extract_freq"], options["retry_times"], options["retry_interval_sec"])


def demo_rows(source, endpoint, period):
    profile = urlsplit(endpoint).hostname or source.source_type
    fields = {
        "erp": [{"subject_code": "6001", "amount_yuan": 12800}, {"subject_code": "6401", "amount_yuan": 9216}],
        "bank": [{"acct_no": "6222020202021234", "amt": 500}, {"acct_no": "6222020202029876", "amt": -300}],
        "tax": [{"tax_item": "所得税费用", "tax_amt": 140}],
        "bad-quality": [{"account_code": "6001", "amount": None}, {"account_code": "6401", "amount": 800}],
    }
    return [row | {"period": period} for row in fields.get(profile, fields.get(source.source_type, [
        {"account_code": "6001", "amount": 12000}, {"account_code": "6401", "amount": 8400},
    ]))]


def fetch_source(settings, source):
    config = as_dict(source)["conn_config"]
    endpoint = config.get("endpoint") or "local://file"
    parts = outbound.check_endpoint(settings, endpoint)
    if parts.scheme == "local" or parts.hostname == "demo.example":
        period = parts.path.strip("/")
        period = period if MONTH.fullmatch(period) else now().strftime("%Y-%m")
        rows = demo_rows(source, endpoint, period)
        content = json.dumps(rows, ensure_ascii=False).encode()
        return rows, content
    secret = decrypt_credential(settings, config.get("token_enc", ""))
    try:
        content = outbound.request(settings, "GET", endpoint, token=secret)
    except httpx.HTTPError:
        raise DomainError(400, "数据源连接失败") from None
    return parse_source_rows(content), content


def reject_nonfinite(_value):
    raise ValueError("nonfinite JSON number")


def parse_source_rows(content):
    try:
        text = content.decode("utf-8-sig")
        if text.lstrip().startswith(("[", "{")):
            rows = json.loads(text, parse_constant=reject_nonfinite)
            if isinstance(rows, dict):
                rows = rows.get("rows", rows.get("data"))
        else:
            reader = csv.DictReader(io.StringIO(text))
            require(reader.fieldnames and len(reader.fieldnames) > 1, "数据源响应需提供 JSON 行数组或 CSV")
            rows = list(reader)
    except (ValueError, csv.Error):
        raise DomainError(400, "数据源响应格式无效") from None
    require(isinstance(rows, list) and len(rows) <= 20000 and all(isinstance(row, dict) for row in rows),
            "数据源行格式无效或超过 20000 行")
    require(all(None not in row for row in rows), "数据行与 CSV 表头列数不匹配")
    return rows


def connection_test(ctx, identity):
    source = ctx.scoped_get("data_source", identity)
    started = time.perf_counter()
    try:
        rows, _ = fetch_source(ctx.settings, source)
    except DomainError as error:
        return {"connected": False, "latency_ms": round((time.perf_counter() - started) * 1000),
                "message": error.message}
    return {"connected": True, "latency_ms": round((time.perf_counter() - started) * 1000),
            "message": f"连接成功，读取 {len(rows)} 行"}


def validate_rows(source, rows):
    field_map = as_dict(source)["field_map"] or {}
    cleaned = []
    issues = []
    for index, raw in enumerate(rows, 1):
        record = {field_map.get(key, key): value for key, value in raw.items()}
        identity = next((record.get(key) for key in ("account_code", "account_name", "bank_account") if record.get(key)), None)
        amount = record.get("amount")
        kind = None
        if identity is None or amount is None or str(amount).strip() == "":
            kind = "关键字段缺失"
        else:
            try:
                value = Decimal(str(amount).replace(",", "").strip())
                if not value.is_finite() or abs(value) >= Decimal("1e16"):
                    raise InvalidOperation()
                record["amount"] = str(value)
            except InvalidOperation:
                kind = "金额类型或范围错误"
        period = record.get("period")
        if not kind and period and not MONTH.fullmatch(str(period)):
            kind = "期间格式错误"
        if not kind and all(key in record for key in ("opening", "movement", "closing")):
            try:
                delta = Decimal(str(record["opening"])) + Decimal(str(record["movement"])) - Decimal(str(record["closing"]))
                if not delta.is_finite() or abs(delta) > Decimal("0.01"):
                    kind = "期初、发生额与期末勾稽异常"
            except InvalidOperation:
                kind = "勾稽字段类型错误"
        if kind:
            issues.append((index, raw, kind, str(record.get("account_name") or record.get("account_code") or "")))
        else:
            cleaned.append(record)
    return cleaned, issues


def batch_result(row):
    entry = as_dict(row)
    return {key: entry[key] for key in ("batch_id", "batch_no", "total_rows", "success_rows", "error_rows",
                                         "missing_rate", "quality_score", "is_blocked")}


def extract(repo, settings, source, key, actor, trigger="manual"):
    source_id = source.source_id
    number = "B-" + sha256(f"{source_id}:{key}".encode()).hexdigest()[:30] if key else identifier("B")
    previous = repo.one("etl_batch", batch_no=number)
    if previous:
        return batch_result(previous)
    require(source.status == 1 and not source.is_deleted, "数据源已停用")
    fetched_config = (source.conn_config, source.field_map, source.clean_strategy)
    rows, content = fetch_source(settings, source)
    cleaned, issues = validate_rows(source, rows)
    repo.lock(f"etl:{source_id}")
    existing = repo.one("etl_batch", batch_no=number)
    if existing:
        return batch_result(existing)
    repo.session.refresh(source)
    require(source.status == 1 and not source.is_deleted
            and (source.conn_config, source.field_map, source.clean_strategy) == fetched_config,
            "采集期间数据源配置已变更，请重试", 409)
    moment = now()
    batch_model = repo.table("etl_batch")
    upstream = repo.session.scalars(repo.query("etl_batch", source_id=source_id).order_by(
        batch_model.batch_id.desc()).limit(1)).first()
    cutoff = moment.date() + timedelta(days=int(setting(repo, "archive.retain_days", 365)))
    missing = sum("缺失" in item[2] for item in issues)
    total = len(rows)
    rate = round(100 * missing / total, 4) if total else 100
    score = round(100 * len(cleaned) / total, 4) if total else 0
    blocked = int(rate > float(setting(repo, "quality.missing_threshold", 1)))
    batch = repo.add("etl_batch", batch_no=number, source_id=source_id, trigger_user_id=actor,
                     trigger_type=trigger, upstream_batch_id=upstream.batch_id if upstream else None,
                     total_rows=total, success_rows=len(cleaned), error_rows=len(issues), missing_rate=rate,
                     quality_score=score, is_blocked=blocked, archive_status=1, retain_until=cutoff,
                     status=2, started_at=moment, finished_at=now(),
                     next_run_at=next_run(source.extract_freq), created_at=moment)
    for index, raw, kind, account in issues:
        repo.add("etl_quality_issue", batch_id=batch.batch_id, row_no=index, account_name=account,
                 raw_payload=raw, issue_type=kind, issue_desc=kind, severity=2, created_at=moment, updated_at=moment)
    archive = repo.add("etl_archive_file", batch_id=batch.batch_id, file_name=number + ".json",
                       storage_key=f"db://archive/{number}", file_hash=sha256(content).hexdigest(),
                       row_count=total, retain_until=cutoff, created_at=moment)
    import base64

    periods = sorted({str(row["period"]) for row in rows if MONTH.fullmatch(str(row.get("period", "")))})
    repo.save_state("etl_payload", batch.batch_id, {"raw_b64": base64.b64encode(content).decode(),
        "cleaned": cleaned, "archive_id": archive.archive_id,
        "periods": periods or [moment.strftime("%Y-%m")], "cutoff": cutoff.isoformat()})
    repo.change(source, last_sync_at=moment, quality_score=score)
    return batch_result(batch)


def source_batch(ctx, identity):
    batch = ctx.need("etl_batch", identity)
    source = check_source(ctx, batch.source_id)
    return batch, source


def check_source(ctx, identity):
    source = ctx.get("data_source", identity)
    require(source, "数据源不存在", 404)
    ctx.company(source.company_id)
    return source


def allowed_source_ids(ctx, identity=None, company_id=None):
    if company_id is not None:
        ctx.company(company_id)
    if identity is not None:
        src = check_source(ctx, identity)
        if company_id is not None and src.company_id != company_id:
            return []
        return [src.source_id]
    model = ctx.table("data_source")
    query = ctx.allowed_companies(ctx.query("data_source"), model.company_id)
    if company_id is not None:
        query = query.where(model.company_id == company_id)
    return [row.source_id for row in ctx.session.scalars(query)]


def issue_data(ctx, row, source):
    mapping = as_dict(source)["field_map"] or {}
    aliases = {source_field.lower(): target.lower() for source_field, target in mapping.items()}
    return ctx.output(as_dict(row), company=source.company_id, source=source.source_id, aliases=aliases)


def rescan_archive(ctx, batch, source, rows):
    import base64

    payload = ctx.state("etl_payload", batch.batch_id)
    if payload is None:
        return rows
    raw = parse_source_rows(base64.b64decode(payload["raw_b64"]))
    cleaned, issues = validate_rows(source, raw)
    present = {(index, kind) for index, _, kind, _ in issues}
    historical = {(row.row_no, row.issue_type): row for row in rows}
    auto_closed = {tuple(key) for key in payload.get("auto_closed", [])}
    for key, row in historical.items():
        if row.handle_status == 0 and key not in present:
            ctx.change(row, handle_status=1, updated_at=now())
            auto_closed.add(key)
        elif key in present and key in auto_closed:
            ctx.change(row, handle_status=0, updated_at=now())
            auto_closed.remove(key)
    for index, raw_row, kind, account in issues:
        if (index, kind) not in historical:
            rows.append(ctx.add("etl_quality_issue", batch_id=batch.batch_id, row_no=index,
                account_name=account, raw_payload=raw_row, issue_type=kind, issue_desc=kind,
                severity=2, created_at=now(), updated_at=now()))
    ctx.save_state("etl_payload", batch.batch_id, payload | {"cleaned": cleaned, "auto_closed": sorted(map(list, auto_closed))})
    return rows


def validate_batch(ctx, batch, source, *, rescan=False):
    ctx.lock(f"etl:{source.source_id}")
    ctx.session.refresh(batch)
    rows = ctx.all("etl_quality_issue", batch_id=batch.batch_id)
    baseline = ctx.state("etl_quality_baseline", batch.batch_id)
    if baseline is None:
        tracked_missing = sum("缺失" in row.issue_type and row.handle_status == 0 for row in rows)
        runtime_batch = ctx.state("etl_payload", batch.batch_id) is not None
        baseline = {"untracked_errors": 0 if runtime_batch else max(
                        0, batch.error_rows - sum(row.handle_status == 0 for row in rows)),
                    "untracked_missing": 0 if runtime_batch else max(
                        0, round(float(batch.missing_rate) * batch.total_rows / 100) - tracked_missing)}
        ctx.save_state("etl_quality_baseline", batch.batch_id, baseline)
    if rescan:
        ctx.session.refresh(source)
        rows = rescan_archive(ctx, batch, source, rows)
    total = batch.total_rows
    errors = baseline["untracked_errors"] + len({row.row_no for row in rows if row.handle_status == 0})
    missing = baseline["untracked_missing"] + len({row.row_no for row in rows if "缺失" in row.issue_type and row.handle_status == 0})
    rate = round(100 * missing / total, 4) if total else 100
    score = round(100 * (total - errors) / total, 4) if total else 0
    ctx.change(batch, success_rows=total - errors, error_rows=errors, missing_rate=rate, quality_score=score,
               is_blocked=int(rate > float(setting(ctx, "quality.missing_threshold", 1))))
    latest = max((row.batch_id for row in ctx.all("etl_batch", source_id=source.source_id)), default=None)
    if latest == batch.batch_id:
        ctx.change(source, quality_score=score)
    return batch_result(batch) | {"issues": [issue_data(ctx, row, source) for row in rows]}


def resolve_issue(ctx, identity, body):
    row = ctx.need("etl_quality_issue", identity)
    batch, source = source_batch(ctx, row.batch_id)
    ctx.lock(f"etl:{source.source_id}")
    ctx.session.refresh(row)
    ctx.session.refresh(batch)
    validate_batch(ctx, batch, source)
    ctx.change(row, handle_status=body.handle_status, handler_id=ctx.uid, updated_at=now())
    payload = ctx.state("etl_payload", batch.batch_id)
    if payload and [row.row_no, row.issue_type] in payload.get("auto_closed", []):
        payload = payload | {"auto_closed": [entry for entry in payload["auto_closed"]
                                            if entry != [row.row_no, row.issue_type]]}
        ctx.save_state("etl_payload", batch.batch_id, payload)
    ctx.audit(target_id=identity, change_reason=body.note or "")
    result = validate_batch(ctx, batch, source)
    return issue_data(ctx, row, source) | {"batch_id": batch.batch_id, "quality_score": result["quality_score"],
            "missing_rate": result["missing_rate"], "is_blocked": result["is_blocked"]}


def archive_list(ctx, batch_no):
    batch_model = ctx.table("etl_batch")
    visible = set(allowed_source_ids(ctx))
    query = ctx.query("etl_batch").where(batch_model.source_id.in_(visible))
    if batch_no:
        target = ctx.one("etl_batch", batch_no=batch_no)
        if target:
            check_source(ctx, target.source_id)
        query = query.where(batch_model.batch_no == batch_no)
    batches = ctx.session.scalars(query.order_by(batch_model.batch_id.desc())).all()
    entries = []
    for batch in batches:
        parent = ctx.get("etl_batch", batch.upstream_batch_id) if batch.upstream_batch_id else None
        children = ctx.all("etl_batch", upstream_batch_id=batch.batch_id)
        headers = [row for row in ctx.all("fin_statement_header", batch_id=batch.batch_id) if row.company_id in ctx.scopes]
        for archive in ctx.all("etl_archive_file", batch_id=batch.batch_id):
            entries.append(as_dict(archive) | {"batch_no": batch.batch_no, "batch": batch_result(batch),
                "lineage": {"upstream_batch_no": parent.batch_no if parent and parent.source_id in visible else None,
                            "downstream_batch_nos": [row.batch_no for row in children if row.source_id in visible],
                            "statement_header_ids": [row.header_id for row in headers]}})
    return entries


def sweep_scheduler(db, settings):
    with db.session() as session:
        repo = Repository(db, session)
        ids = [row.source_id for row in repo.all("data_source", status=1, is_deleted=0) if row.extract_freq]
    for identity in ids:
        with db.session() as session:
            repo = Repository(db, session)
            source = repo.get("data_source", identity)
            if not source or not source.extract_freq or source.status != 1 or source.is_deleted:
                continue
            state = repo.state("etl_schedule", identity)
            if not state:
                with db.session() as setup:
                    setup_repo = Repository(db, setup)
                    setup_repo.lock(f"etl:{identity}")
                    if not setup_repo.state("etl_schedule", identity):
                        setup_repo.save_state("etl_schedule", identity, {
                            "due_at": next_run(source.extract_freq).isoformat(), "attempt": 0})
                        setup.commit()
                continue
            due = state.get("due_at")
            if not due or datetime.fromisoformat(due) > now():
                continue
            origin = state.get("origin", due)
            try:
                extract(repo, settings, source, origin, source.operator_id, trigger="schedule")
                attempt = 0
                next_due = next_run(source.extract_freq)
            except DomainError as error:
                session.rollback()
                repo.lock(f"etl:{identity}")
                attempt = state.get("attempt", 0) + 1
                if attempt <= source.retry_times:
                    next_due = now() + timedelta(seconds=source.retry_interval_sec)
                else:
                    next_due = next_run(source.extract_freq)
                    attempt = 0
                logger.warning("定时抽取失败 source_id=%s status=%s", identity, error.status)
            repo.lock(f"etl:{identity}")
            session.expire_all()
            if repo.state("etl_schedule", identity) == state:
                repo.save_state("etl_schedule", identity, {
                    "due_at": next_due.isoformat(), "attempt": attempt, "origin": origin if attempt else next_due.isoformat(),
                })
            session.commit()


@asynccontextmanager
async def scheduler(db, settings):
    if settings.scheduler_seconds <= 0:
        yield
        return

    async def worker():
        while True:
            try:
                await asyncio.to_thread(sweep_scheduler, db, settings)
            except Exception as error:
                logger.error("抽取调度失败 type=%s", type(error).__name__)
            await asyncio.sleep(settings.scheduler_seconds)

    task = asyncio.create_task(worker())
    try:
        yield
    finally:
        task.cancel()
        with suppress(asyncio.CancelledError):
            await task

