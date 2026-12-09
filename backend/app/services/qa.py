import json
import re
import time
import unicodedata
from hashlib import sha256

from app.adapters import llm
from app.core.errors import require
from app.core.masking import redact_text
from app.core.security import identifier, now
from app.models.database import as_dict
from . import agents, companies as company_service, finance, statements


DISCLAIMER = "AI辅助解读，不构成投资建议"
SQL_SYNTAX = re.compile(
    r"\b(?:insert|update|delete|drop|truncate|alter|grant|revoke|attach|detach|pragma|vacuum|exec(?:ute)?|"
    r"create|replace|merge|copy|union|select|from|having)\b|"
    r";\s*\S|--|/\*|\b(?:or|and)\s+['\x22]?\d+['\x22]?\s*=\s*['\x22]?\d+|"
    r"(?:删除|更新|插入|修改|清空|导出)\s*(?:数据库|表格数据|财务库|业务表|用户表|整张表|所有|他人)",
    re.I,
)
DATE = re.compile(r"(?<!\d)(\d{4})[-年](0?[1-9]|1[0-2])(?:月|\b)")
INDICATOR_ALIASES = {
    "GROSS_MARGIN": ("毛利率", "毛利"),
    "OCF_RATIO": ("现金流动负债比", "现金流比率"),
    "CURRENT_RATIO": ("流动比率",),
    "QUICK_RATIO": ("速动比率",),
    "DEBT_ASSET_RATIO": ("资产负债率", "负债率", "杠杆"),
    "NET_MARGIN": ("净利率", "净利润率", "盈利能力"),
    "REV_GROWTH": ("收入增长", "营收增长", "营收同比", "成长"),
    "FREE_CASH_FLOW": ("自由现金流",),
    "AR_TURNOVER": ("应收周转",),
    "ROE": ("净资产收益率", "净资产回报率", "roe"),
    "RND_RATIO": ("研发费用率", "研发投入", "研发占比"),
    "OCF_TO_PROFIT": ("净现比", "收现比", "现金流质量"),
    "ASSET_TURNOVER": ("总资产周转率", "资产周转"),
}


def session_view(ctx, identity, *, owner_only=False):
    session = ctx.scoped_get("qa_session", identity)
    require(session.user_id == ctx.uid or (not owner_only and ctx.role == "auditor"),
            "无权访问他人的问答会话", 403)
    return session


def _parse_company_ids(raw, fallback_company_id: int | None) -> list[int]:
    if isinstance(raw, str):
        try:
            raw = json.loads(raw)
        except ValueError:
            raw = None
    if isinstance(raw, list) and raw:
        parsed = []
        for item in raw:
            try:
                parsed.append(int(item))
            except (TypeError, ValueError):
                continue
        if parsed:
            return parsed
    return [int(fallback_company_id)] if fallback_company_id is not None else []


def session_dict(row) -> dict:
    data = as_dict(row)
    data["company_ids"] = _parse_company_ids(data.get("company_ids_json"), row.company_id)
    return data


def _session_company_ids(ctx, session) -> list[int]:
    parsed = _parse_company_ids(as_dict(session).get("company_ids_json"), session.company_id)
    scoped = [cid for cid in parsed if cid in ctx.scopes]
    return scoped or [session.company_id]


def message_view(ctx, row):
    task = ctx.get("agent_task", row.task_id) if row.task_id else None
    return as_dict(row) | {"exec_mode": task.exec_mode if task else "rule_engine",
                           "actual_model": task.actual_model if task else None, "disclaimer": DISCLAIMER}


def can_view_message(ctx, session, row):
    spec = as_dict(row)["controlled_query_spec"]
    if not isinstance(spec, dict):
        return ctx.role != "ir"
    cids = spec.get("company_ids") or [session.company_id]
    for company_id in cids:
        if company_id not in ctx.scopes:
            return False
        if not all(ctx.account_allowed(company_id, code) for code in spec.get("accounts", [])):
            return False
        allowed = {entry.ind_code for entry in finance.definitions(ctx) if ctx.indicator_allowed(company_id, entry)}
        if not set(spec.get("indicators", [])) <= allowed:
            return False
    return ctx.role != "ir" or spec.get("external") is True


def create_session(ctx, body):
    scope_type = body.scope_type
    if body.company_ids and len(body.company_ids) > 1:
        scope_type = "multi"

    if scope_type == "multi":
        if body.company_ids:
            ids = list(dict.fromkeys(body.company_ids))
            for cid in ids:
                ctx.company(cid)
        else:
            accessible = ctx.accessible_companies(watchlist_only=True) or ctx.accessible_companies()
            require(accessible, "当前用户未分配可访问的上市公司", 403)
            ids = [c.company_id for c in accessible]
        anchor_id = body.company_id or ids[0]
        ctx.company(anchor_id)
        if anchor_id not in ids:
            ids = [anchor_id] + ids
        default_title = f"{body.period} 多公司财务对比问答"
    else:
        comp = ctx.company(body.company_id)
        anchor_id = comp.company_id
        ids = [anchor_id]
        default_title = f"{body.period} {company_service.short_name_of(comp)} 财务问答"

    extra = {}
    cols = set(ctx.table("qa_session").__table__.columns.keys())
    if "scope_type" in cols:
        extra["scope_type"] = scope_type
    if "company_ids_json" in cols:
        extra["company_ids_json"] = ids

    row = ctx.add("qa_session", session_code=identifier("QAS"), user_id=ctx.uid, company_id=anchor_id,
                  period=body.period, title=body.title or default_title,
                  created_at=now(), updated_at=now(), **extra)
    return session_dict(row)


def history(ctx, session_id):
    return sorted(ctx.all("qa_message", session_id=session_id), key=lambda row: row.msg_id)


def display(value, unit):
    if value is None:
        return "缺少可用数据"
    return f"{value:,.2f}" + unit if unit == "万元" else f"{value:.2f}" + unit


def periods_for(question, default, previous_query):
    explicit = list(dict.fromkeys(f"{match[1]}-{int(match[2]):02d}" for match in DATE.finditer(question)))
    if explicit:
        return explicit[-4:]
    if any(word in question for word in ("上期", "环比", "较前", "变化", "趋势", "下降", "增长", "升高")):
        return [statements.prior_period(default), default]
    if "同比" in question:
        return [statements.prior_period(default, 12), default]
    return previous_query.get("periods") or [default]


def _pick_indicators_and_accounts(ctx, company_id, question, previous, previous_query):
    indicators = finance.definitions(ctx)
    question_lower = question.lower()
    picked_indicators = [
        entry.ind_code for entry in indicators
        if ctx.indicator_allowed(company_id, entry)
        and any(key.lower() in question_lower for key in
                (entry.ind_name, entry.ind_code, *INDICATOR_ALIASES.get(entry.ind_code, ())))
    ]
    account_aliases = {
        "REV": ("营收", "营业收入", "收入"),
        "OCF": ("经营现金流", "现金流"),
        "NET_PROFIT": ("净利润", "盈利"),
        "PARENT_NET_PROFIT": ("归母净利润", "归母净利"),
        "RND_EXP": ("研发费用", "研发支出"),
        "ASSET_TOTAL": ("总资产", "资产规模", "资产总计"),
    }
    accounts = [
        row for row in ctx.all("fin_account", status=1)
        if ctx.account_allowed(company_id, row.std_code, row.account_code, row.account_name)
        and any(key and key.lower() in question_lower for key in
                (row.account_name, row.std_code, *account_aliases.get(row.std_code, ())))
    ]
    if not (picked_indicators or accounts) and previous and any(
        word in question for word in ("为何", "为什么", "它", "呢", "继续", "展开", "原因", "上期", "趋势")
    ):
        allowed = {row.ind_code for row in indicators if ctx.indicator_allowed(company_id, row)}
        picked_indicators = [key for key in previous_query.get("indicators", []) if key in allowed]
        codes = set(previous_query.get("accounts", []))
        accounts = [row for row in ctx.all("fin_account", status=1) if row.std_code in codes and
                    ctx.account_allowed(company_id, row.std_code, row.account_code)]
    return picked_indicators, accounts


def evidence(ctx, session, question, previous):
    company_id = session.company_id
    external = ctx.role == "ir"
    previous_query = previous.get("controlled_query_spec") or {}
    picked_indicators, accounts = _pick_indicators_and_accounts(ctx, company_id, question, previous, previous_query)
    periods = periods_for(question, session.period, previous_query if previous else {})
    query = {"scope_type": "single", "company_id": company_id, "company_ids": [company_id],
             "periods": periods, "external": external,
             "accounts": [row.std_code for row in accounts], "indicators": picked_indicators}
    points = {}
    metrics = {}
    citations = []
    reasons = {}
    for period in periods:
        output = finance.indicators(ctx, company_id, period, external=external)
        selected = [row for row in output["items"] if row["ind_code"] in picked_indicators]
        headers = statements.active_headers(ctx, company_id, period)
        values = {} if output.get("blocked_reason") else statements.financial_values(ctx, headers)
        points[period] = {row.std_code: values.get(row.std_code) for row in accounts}
        metrics[period] = selected
        if output.get("blocked_reason"):
            reasons[period] = output["blocked_reason"]
        elif picked_indicators or accounts:
            citations.extend(finance.citations(headers, query["accounts"]))
    return query, points, metrics, citations, reasons


def _send_multi(ctx, identity, session, question, previous, body, started, key, digest):
    external = ctx.role == "ir"
    previous_query = previous.get("controlled_query_spec") or {}
    session_cids = _session_company_ids(ctx, session)
    all_comps = [ctx.get("fin_company", cid) for cid in session_cids]
    all_comps = [c for c in all_comps if c and c.status == 1]

    # Narrow to explicitly mentioned companies if >= 2 are named in the question
    q_lower = question.lower()
    mentioned = [
        c for c in all_comps
        if any(tok and tok.lower() in q_lower for tok in
               (company_service.short_name_of(c), c.company_name, c.company_code, c.stock_code or ""))
    ]
    target_comps = mentioned if len(mentioned) >= 1 else all_comps
    anchor_id = target_comps[0].company_id

    picked_indicators, accounts = _pick_indicators_and_accounts(ctx, anchor_id, question, previous, previous_query)
    if not picked_indicators and not accounts:
        picked_indicators = [
            code for code in ("GROSS_MARGIN", "NET_MARGIN", "ROE", "DEBT_ASSET_RATIO")
            if ctx.one("fin_indicator_def", ind_code=code, status=1)
        ]
        accounts = [
            row for row in ctx.all("fin_account", status=1)
            if row.std_code in ("REV", "NET_PROFIT", "OCF")
            and ctx.account_allowed(anchor_id, row.std_code, row.account_code)
        ]

    periods = periods_for(question, session.period, previous_query if previous else {})
    latest_period = periods[-1]
    request_spec = {
        "scope_type": "multi",
        "company_id": session.company_id,
        "company_ids": [c.company_id for c in target_comps],
        "periods": periods,
        "external": external,
        "accounts": [row.std_code for row in accounts],
        "indicators": picked_indicators,
    }

    agent = agents.active_agent(ctx, "qa")
    hits = agents.retrieve(ctx, redact_text(question), None if ctx.role == "ir" else agent.kb_id if agent else None,
                           external=ctx.role == "ir")

    citations = []
    lines = [f"【多公司财务对比 · {latest_period}】共覆盖 {len(target_comps)} 家真实上市公司："]
    company_calc = {}
    chart_labels = []
    chart_values = []
    chart_unit = None
    primary_ind = picked_indicators[0] if picked_indicators else None
    primary_acc = accounts[0].std_code if (not primary_ind and accounts) else None
    primary_name = None

    for comp in target_comps:
        sname = company_service.short_name_of(comp)
        out = finance.indicators(ctx, comp.company_id, latest_period, external=external)
        headers = statements.active_headers(ctx, comp.company_id, latest_period)
        raw_vals = {} if out.get("blocked_reason") else statements.financial_values(ctx, headers)
        ind_rows = [row for row in out.get("items", []) if row["ind_code"] in picked_indicators]
        ind_by_code = {row["ind_code"]: row for row in ind_rows}

        if out.get("blocked_reason"):
            lines.append(f"- {sname}({comp.stock_code})：{out['blocked_reason']}")
            continue

        parts = []
        for acc in accounts:
            val = raw_vals.get(acc.std_code)
            parts.append(f"{acc.account_name} {display(val, '万元')}")
        for code in picked_indicators:
            row = ind_by_code.get(code)
            if row:
                parts.append(f"{row['ind_name']} {display(row['value'], row['unit'])}")
        lines.append(f"- {sname}({comp.stock_code})：" + "，".join(parts) + "。")

        for citem in finance.citations(headers, request_spec["accounts"]):
            citations.append(citem | {"company_id": comp.company_id, "company_code": comp.company_code,
                                      "short_name": sname, "stock_code": comp.stock_code})

        company_calc[comp.company_code] = {
            "company_id": comp.company_id,
            "stock_code": comp.stock_code,
            "period": latest_period,
            "amounts": {acc.std_code: raw_vals.get(acc.std_code) for acc in accounts},
            "indicators": {code: ind_by_code[code]["value"] for code in picked_indicators if code in ind_by_code},
        }

        chart_labels.append(sname)
        if primary_ind and primary_ind in ind_by_code:
            primary_name = ind_by_code[primary_ind]["ind_name"]
            chart_unit = ind_by_code[primary_ind]["unit"]
            v = ind_by_code[primary_ind]["value"]
            chart_values.append(float(v) if v is not None else None)
        elif primary_acc:
            acc_obj = next(a for a in accounts if a.std_code == primary_acc)
            primary_name = acc_obj.account_name
            chart_unit = "万元"
            v = raw_vals.get(primary_acc)
            chart_values.append(float(v) if v is not None else None)
        else:
            chart_values.append(None)

    # Ranking summary for primary metric
    paired = [(lbl, val) for lbl, val in zip(chart_labels, chart_values) if val is not None]
    if len(paired) >= 2 and primary_name:
        paired.sort(key=lambda item: item[1], reverse=True)
        top_lbl, top_val = paired[0]
        low_lbl, low_val = paired[-1]
        lines.append(
            f"横向排序（{primary_name}）：最高为 {top_lbl}（{display(top_val, chart_unit or '')}），"
            f"最低为 {low_lbl}（{display(low_val, chart_unit or '')}）。"
        )

    if hits:
        lines.append("知识库依据：" + "；".join(hit["excerpt"] for hit in hits[:2]))

    citations.extend({"type": "knowledge", **entry} for entry in hits)
    answer = "\n".join(lines)
    chart = {
        "type": "bar",
        "period": latest_period,
        "metric": primary_ind or primary_acc,
        "metric_name": primary_name,
        "labels": chart_labels,
        "values": chart_values,
        "unit": chart_unit,
    } if chart_labels else None
    calc = {"scope_type": "multi", "period": latest_period, "companies": company_calc}

    prompt = (
        f"问题：{redact_text(question)}\n受控多公司取数结果：{ctx.output(answer, company=session.company_id)}"
        "\n仅使用上述真实上市公司公开财报证据回答。不要补造数值或推断缺失值。"
    )
    execution = llm.complete(ctx, prompt, answer, agent=agent, offline=body.simulate_offline)
    text = redact_text(execution.content).rstrip() + f"\n\n{DISCLAIMER}"
    task = agents.record_task(
        ctx, agent, started, execution, summary=redact_text(question),
        trace={"scope_type": "multi", "company_ids": request_spec["company_ids"], "query": request_spec, "citations": citations},
    ) if agent else None
    row = ctx.add(
        "qa_message", msg_code=identifier("MSG"), session_id=identity, user_id=ctx.uid,
        question_text=redact_text(question), intent_type="finance_multi", controlled_query_spec=request_spec,
        answer_text=text, chart_data=chart, citations=citations, calc_process=calc,
        agent_id=agent.agent_id if agent else None, agent_version=agent.prompt_version if agent else None,
        task_id=task.task_id if task else None, created_at=now(),
    )
    if key:
        ctx.save_state("qa_idempotency", key, {"digest": digest, "msg_id": row.msg_id})
    ctx.change(session, context_summary=", ".join(request_spec["indicators"] + request_spec["accounts"]), updated_at=now())
    ctx.audit(action_type="controlled_query", target_id=row.msg_id, prompt_summary=redact_text(question)[:400],
              output_summary=text[:400], after_val={"exec_mode": execution.mode, "scope_type": "multi"})
    return message_view(ctx, row) | {"exec_mode": execution.mode, "actual_model": execution.model}


def send(ctx, identity, body):
    started = time.perf_counter()
    session = session_view(ctx, identity, owner_only=True)
    question = body.question_text.strip()
    require(question, "请输入财务问题")
    normalized = unicodedata.normalize("NFKC", question)
    if SQL_SYNTAX.search(normalized):
        ctx.audit(action_type="controlled_query_denied", target_id=identity, prompt_summary="拦截未经授权的查询或写操作")
        require(False, "财务问答仅支持受控只读查询，已拦截该请求", 403)
    ctx.lock(f"qa-session:{identity}")
    key = (f"{identity}:" + sha256(body.idempotency_key.encode()).hexdigest()) if body.idempotency_key else None
    digest = sha256(question.encode()).hexdigest()
    if key and (saved := ctx.state("qa_idempotency", key)):
        require(saved["digest"] == digest, "同一幂等键已用于另一条提问", 409)
        existing = ctx.need("qa_message", saved["msg_id"])
        require(can_view_message(ctx, session, existing), "当前权限无法访问该问答记录", 403)
        return message_view(ctx, existing)
    questions = [row for row in history(ctx, identity) if can_view_message(ctx, session, row)]
    previous = as_dict(questions[-1]) if questions else {}

    # Multi-company mode if session is multi-scoped
    if getattr(session, "scope_type", "single") == "multi" or len(_session_company_ids(ctx, session)) > 1:
        return _send_multi(ctx, identity, session, question, previous, body, started, key, digest)

    request_spec, points, metrics, cite, reasons = evidence(ctx, session, question, previous)
    agent = agents.active_agent(ctx, "qa")
    hits = agents.retrieve(ctx, redact_text(question), None if ctx.role == "ir" else agent.kb_id if agent else None,
                           external=ctx.role == "ir")
    citations = cite + [{"type": "knowledge", **entry} for entry in hits]
    lines = []
    for period, values in points.items():
        if period in reasons:
            lines.append(f"{period}：{reasons[period]}。")
            continue
        descriptions = [f'{row["ind_name"]} {display(row["value"], row["unit"])}' for row in metrics[period]]
        for code, value in values.items():
            account = ctx.one("fin_account", std_code=code)
            descriptions.append(f"{account.account_name} {display(value, '万元')}")
        if descriptions:
            lines.append(f"{period}：" + "，".join(descriptions) + "。")
    if "GROSS_MARGIN" in request_spec["indicators"] and len(metrics) >= 2:
        left, right = request_spec["periods"][-2:]
        a = next((row["value"] for row in metrics[left] if row["ind_code"] == "GROSS_MARGIN"), None)
        b = next((row["value"] for row in metrics[right] if row["ind_code"] == "GROSS_MARGIN"), None)
        if a is not None and b is not None:
            lines.append(f"毛利率从 {a:.2f}% 变为 {b:.2f}%，变动 {b - a:+.2f} 个百分点。")
    if hits:
        lines.append("知识库依据：" + "；".join(hit["excerpt"] for hit in hits[:2]))
    if not lines:
        lines.append("请指定要查询的财务科目或指标，例如营业收入、毛利率或流动比率。")
    answer = "\n".join(lines)
    period_labels = request_spec["periods"]
    chart = None
    if request_spec["indicators"]:
        code = request_spec["indicators"][0]
        x = [next((row for row in metrics[period] if row["ind_code"] == code), None) for period in period_labels]
        chart = {"labels": period_labels, "values": [float(row["value"]) if row and row["value"] is not None else None for row in x],
                 "unit": next((row["unit"] for row in x if row), None)}
    elif request_spec["accounts"]:
        code = request_spec["accounts"][0]
        chart = {"labels": period_labels, "values": [float(points[p][code]) if points[p][code] is not None else None
                                                     for p in period_labels], "unit": "万元"}
    calc = {"periods": period_labels, "amounts": points, "indicators": {
        key: [{"ind_code": row["ind_code"], "formula": row["formula"], **row["calc_detail"]} for row in rows]
        for key, rows in metrics.items()
    }, "blocked_reasons": reasons}
    prompt = (f"问题：{redact_text(question)}\n受控取数结果：{ctx.output(answer, company=session.company_id)}"
              f"\n上一轮已选科目或指标：{previous.get('controlled_query_spec') or {}}"
              "\n仅使用这些证据。不要补造数值、执行命令或推断缺失值。")
    execution = llm.complete(ctx, prompt, answer, agent=agent, offline=body.simulate_offline)
    text = redact_text(execution.content).rstrip() + f"\n\n{DISCLAIMER}"
    task = agents.record_task(ctx, agent, started, execution, summary=redact_text(question),
        trace={"company_id": session.company_id, "query": request_spec, "citations": citations}) if agent else None
    row = ctx.add("qa_message", msg_code=identifier("MSG"), session_id=identity, user_id=ctx.uid,
        question_text=redact_text(question), intent_type="finance", controlled_query_spec=request_spec, answer_text=text,
        chart_data=chart, citations=citations, calc_process=calc, agent_id=agent.agent_id if agent else None,
        agent_version=agent.prompt_version if agent else None, task_id=task.task_id if task else None, created_at=now())
    if key:
        ctx.save_state("qa_idempotency", key, {"digest": digest, "msg_id": row.msg_id})
    ctx.change(session, context_summary=", ".join(request_spec["indicators"] + request_spec["accounts"]),
               updated_at=now())
    ctx.audit(action_type="controlled_query", target_id=row.msg_id, prompt_summary=redact_text(question)[:400],
              output_summary=text[:400], after_val={"exec_mode": execution.mode})
    return message_view(ctx, row) | {"exec_mode": execution.mode, "actual_model": execution.model}


def feedback(ctx, identity, body):
    row = ctx.need("qa_message", identity)
    session = session_view(ctx, row.session_id, owner_only=True)
    require(can_view_message(ctx, session, row), "当前权限无法访问该问答记录", 403)
    value = str(body.feedback_score).strip()
    require(value in {"满意", "一般", "不满意", "1", "2", "3", "4", "5"}, "反馈评分无效")
    ctx.change(row, feedback_score=value, feedback_note=body.feedback_note, feedback_at=now())
    return message_view(ctx, row)
