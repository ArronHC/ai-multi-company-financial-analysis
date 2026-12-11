import json
import re
from decimal import Decimal, InvalidOperation

from app.core.errors import DomainError, require
from app.core.security import now
from app.models.database import as_dict, encode
from . import finance, sources, statements


def announcements(ctx):
    today = now().date()
    active = []
    for row in ctx.all("sys_announcement", status=1):
        column = row.__table__.c
        if row.valid_from and row.valid_from > encode(column.valid_from, today):
            continue
        if row.valid_to and row.valid_to < encode(column.valid_to, today):
            continue
        if row.target_scope == "all" or ctx.user and (
            row.target_scope in ("dept", "department") and row.target_dept_id == ctx.user.dept_id or
            row.target_scope == "user" and row.target_user_id == ctx.uid
        ):
            active.append(row)
    read = {row.notice_id for row in ctx.all("sys_announcement_read", user_id=ctx.uid)} if ctx.uid else set()
    return [as_dict(row) | {"is_read": int(row.notice_id in read)} for row in sorted(active,
            key=lambda item: item.notice_id, reverse=True)]


def publish(ctx, body):
    if body.valid_from and body.valid_to:
        require(body.valid_from <= body.valid_to, "公告有效期开始日期不得晚于结束日期")
    scope = "dept" if body.target_scope == "department" else body.target_scope
    if scope == "dept":
        require(body.target_dept_id and not body.target_user_id, "部门公告须指定目标部门")
        target = ctx.need("org_department", body.target_dept_id)
        require(target.status == 1, "目标部门已停用")
    elif scope == "user":
        require(body.target_user_id and not body.target_dept_id, "个人公告须指定目标用户")
        target = ctx.need("sys_user", body.target_user_id)
        require(target.status == 1, "目标用户已停用")
    else:
        require(not body.target_user_id and not body.target_dept_id, "全员公告不得指定用户或部门")
    moment = now()
    row = ctx.add("sys_announcement", **(body.model_dump() | {"target_scope": scope}),
                  publisher_id=ctx.uid, published_at=moment, created_at=moment)
    return as_dict(row)


def read_all(ctx):
    ctx.lock(f"announcements:{ctx.uid}")
    unread = [row for row in announcements(ctx) if not row["is_read"]]
    for row in unread:
        ctx.add("sys_announcement_read", notice_id=row["notice_id"], user_id=ctx.uid, read_at=now())
    return {"marked_count": len(unread)}


def dashboard(ctx, company, period):
    from . import companies as company_service

    company_id = company.company_id
    all_headers = ctx.all("fin_statement_header", company_id=company_id, is_active=1)
    by_period = {}
    for h in all_headers:
        by_period.setdefault(h.period, set()).add(h.stmt_type)
    available = sorted(p for p, stypes in by_period.items() if len(stypes) == 3)
    if not available:
        available = sorted({row.period for row in all_headers})
    if period is None:
        # Prefer latest annual report if present, else latest available period
        fy_periods = [p for p in available if p.endswith("-12")]
        period = fy_periods[-1] if fy_periods else (available[-1] if available else now().strftime("%Y-%m"))
    external = not ctx.user or ctx.role == "ir"
    computed = finance.indicators(ctx, company_id, period, external=external)
    notices = announcements(ctx)
    active_alerts = []
    if ctx.role in ("analyst", "cfo", "auditor", "admin"):
        active_alerts = [finance.alert_view(ctx, row) for row in ctx.all("risk_alert", company_id=company_id, period=period)
                         if row.status != 2]
    can_show = ctx.user is not None or ctx.is_public_company(company)
    current_headers = statements.active_headers(ctx, company_id, period) if can_show else []
    pmeta = company_service._period_source_meta(current_headers, period)
    raw_vals = (
        statements.financial_values(ctx, current_headers)
        if can_show and len({h.stmt_type for h in current_headers}) == 3
        else {}
    )
    statement_totals = {
        key: company_service._to_float(raw_vals.get(key))
        for key in ("REV", "PARENT_NET_PROFIT", "NET_PROFIT", "ASSET_TOTAL", "LIAB_TOTAL", "EQUITY_TOTAL", "OCF")
    }
    metrics = []
    if can_show:
        metrics = [{"ind_code": row["ind_code"], "ind_name": row["ind_name"], "ind_category": row["ind_category"],
                    "value": row["value"], "unit": row["unit"], "compare_yoy": row["compare_yoy"]}
                   for row in computed["items"]]
    trends = []
    if can_show and metrics:
        trend_periods = [p for p in available if p <= period][-6:]
        for item_period in trend_periods:
            period_data = finance.indicators(ctx, company_id, item_period, external=external)
            trends.append({"period": item_period, "metrics": {item["ind_code"]: item["value"] for item in period_data["items"]}})
    company_dict = as_dict(company) | {"short_name": company_service.short_name_of(company)}
    switcher = [
        {
            "company_id": row.company_id,
            "company_code": row.company_code,
            "short_name": company_service.short_name_of(row),
            "company_name": row.company_name,
            "stock_code": row.stock_code,
            "industry_code": row.industry_code,
            "industry_name": getattr(row, "industry_name", None) or row.industry_code,
            "market_segment": getattr(row, "market_segment", None),
        }
        for row in ctx.accessible_companies()
    ]
    return {"has_data": bool(metrics and any(row["value"] is not None for row in metrics)),
            "company": company_dict if ctx.user else {key: company_dict.get(key)
                            for key in ("company_id", "company_code", "short_name", "company_name",
                                        "stock_code", "exchange", "industry_code", "industry_name",
                                        "market_segment", "is_demo", "is_watchlist", "data_provider")},
            "period": period, "available_periods": available, "companies": switcher,
            "report_type": pmeta["report_type"],
            "report_date": pmeta["report_date"],
            "disclosure_date": pmeta["disclosure_date"],
            "source_name": pmeta["source_name"],
            "source_url": pmeta["source_url"],
            "statement_totals": statement_totals,
            "metrics": metrics, "trends": trends,
            "unread_count": sum(not item["is_read"] for item in notices) if ctx.user else 0,
            "announcements": notices, "active_alerts": active_alerts}


def parse_parameter(row, value):
    if row.param_code == "risk.score_weights":
        # 允许用户在五维全集范围内配置任意子集或完整五维权重，要求总和严格等于 100
        try:
            weights = json.loads(value) if isinstance(value, str) else value
            allowed = {"solvency", "profitability", "cashflow", "operation", "growth"}
            require(isinstance(weights, dict) and weights and set(weights) <= allowed, "风险维度无效")
            values = [Decimal(str(item)) for item in weights.values()]
            require(all(item.is_finite() and 0 <= item <= 100 for item in values) and sum(values) == 100,
                    "风险权重须在 0–100 之间且合计为 100")
            return json.dumps({key: float(item) for key, item in zip(weights, values)}, ensure_ascii=False)
        except (ValueError, InvalidOperation):
            raise DomainError(400, "风险权重应为合法 JSON 数值") from None
    if row.param_code == "etl.extract_cron":
        require(isinstance(value, str) and value.strip(), "抽取频率不能为空")
        sources.next_run(value)
        return value
    bounds = re.fullmatch(r"\s*(-?\d+(?:\.\d+)?)\s*[~～]\s*(-?\d+(?:\.\d+)?)\s*", row.value_range or "")
    if bounds:
        try:
            number = Decimal(str(value))
            require(number.is_finite() and Decimal(bounds[1]) <= number <= Decimal(bounds[2]),
                    f"参数值必须在 {row.value_range} 范围内")
            if row.param_code == "archive.retain_days":
                require(number == number.to_integral_value(), "归档保留天数必须为整数")
                return str(int(number))
            return str(number)
        except InvalidOperation:
            raise DomainError(400, "参数值必须为数字") from None
    require(isinstance(value, str) and value.strip() and len(value) <= 1000, "参数值格式不正确")
    return value


def update_parameter(ctx, code, body):
    ctx.lock(f"parameter:{code}")
    row = ctx.one("sys_param", param_code=code)
    require(row, "系统参数不存在", 404)
    require(body.change_reason.strip(), "请填写参数修改原因")
    value = parse_parameter(row, body.param_value)
    old = row.param_value
    ctx.change(row, param_value=value, updated_by=ctx.uid, updated_at=now())
    if code == "risk.score_weights":
        ctx.save_state("migration", "risk_weights_v2", {"done": True, "migrated": False, "source": "user_update"})
    ctx.audit(action_type="parameter_change", target_id=row.param_id, before_val={"param_value": old},
              after_val={"param_value": value}, change_reason=body.change_reason.strip())
    return as_dict(row)


DICTIONARY_REFERENCES = {
    "account_cat": [("fin_account", "category")],
    "ind_type": [("fin_indicator_def", "ind_category")],
    "industry": [("fin_company", "industry_code"), ("peer_company", "industry_code")],
    "source_type": [("data_source", "source_type")],
    "agent_type": [("ai_agent", "agent_type")],
    "notice_type": [("sys_announcement", "notice_type")],
    "report_type": [("report_template", "template_type"), ("report_doc", "report_type")],
}


def ensure_unreferenced(ctx, row):
    for table, column in DICTIONARY_REFERENCES.get(row.dict_type, []):
        if ctx.one(table, **{column: row.item_code}):
            raise DomainError(400, "字典项仍被业务记录引用，无法停用或修改编码")


def save_dictionary(ctx, body):
    ctx.lock("dictionary")
    old = ctx.need("sys_dict_item", body.dict_id) if body.dict_id else None
    for row in ctx.all("sys_dict_item", dict_type=body.dict_type):
        if old and row.dict_id == old.dict_id:
            continue
        require(row.item_code.casefold() != body.item_code.casefold() and row.item_name.casefold() != body.item_name.casefold(),
                "同类型字典编码或名称已存在", 409)
    values = body.model_dump(exclude={"dict_id"}) | {"updated_at": now()}
    if old:
        if (old.status and not body.status) or (old.dict_type, old.item_code) != (body.dict_type, body.item_code):
            ensure_unreferenced(ctx, old)
        return as_dict(ctx.change(old, **values))
    return as_dict(ctx.add("sys_dict_item", **values, created_at=now()))


def dictionary_status(ctx, identity, status):
    ctx.lock("dictionary")
    row = ctx.need("sys_dict_item", identity)
    if row.status and not status:
        ensure_unreferenced(ctx, row)
    return as_dict(ctx.change(row, status=status, updated_at=now()))

