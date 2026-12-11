from datetime import datetime, timedelta
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from json import loads
from statistics import mean

from app.core.errors import DomainError, require
from app.core.security import identifier, now
from app.models.database import Repository, as_dict
from . import expressions, sources, statements

CATEGORIES = {"solvency", "profitability", "operation", "growth", "cashflow"}
FIVE_DIM_DEFAULT_WEIGHTS = '{"solvency":20,"profitability":25,"operation":15,"growth":15,"cashflow":25}'
LEGACY_THREE_DIM_WEIGHTS = {
    "solvency": Decimal("30"),
    "profitability": Decimal("30"),
    "cashflow": Decimal("40"),
}


class _MigrationCtx(Repository):
    role = "admin"
    uid = None
    user = None

    def indicator_allowed(self, company_id, entry, *, external=False):
        return True

    def account_allowed(self, company_id, key):
        return True


def definitions(ctx, category=None):
    return sorted([row for row in ctx.all("fin_indicator_def", status=1)
                   if category is None or row.ind_category == category], key=lambda row: row.ind_def_id)


def account_codes(ctx):
    return {row.std_code for row in ctx.all("fin_account", status=1) if row.std_code} | expressions.EXTRA_NAMES


def save_definition(ctx, body):
    require(body.ind_category in CATEGORIES or ctx.one("sys_dict_item", dict_type="ind_type",
                                                       item_code=body.ind_category, status=1), "财务指标分类无效")
    _, refs = expressions.parse_formula(body.formula_expr, account_codes(ctx))
    ctx.lock("indicator-definitions")
    entry = ctx.one("fin_indicator_def", ind_code=body.ind_code)
    values = body.model_dump() | {"ref_accounts": refs, "operator_id": ctx.uid, "updated_at": now()}
    if entry:
        return as_dict(ctx.change(entry, **values))
    return as_dict(ctx.add("fin_indicator_def", **values))


def blocked_reason(ctx, company_id, period, headers):
    if not headers:
        return "所选期间没有生效报表"
    if len({row.stmt_type for row in headers}) != 3 or any(not row.is_reconciled for row in headers):
        return "所选期间三大报表未全部生效或勾稽未通过"
    linked = {row.batch_id for row in headers if row.batch_id}
    for identity in linked:
        batch = ctx.get("etl_batch", identity)
        if batch and batch.is_blocked:
            return f"数据质量阻断，批次 {batch.batch_no} 的缺失率超限"
    sources_used = ctx.all("data_source", company_id=company_id, status=1, is_deleted=0)
    for source in sources_used:
        for batch in sorted(ctx.all("etl_batch", source_id=source.source_id), key=lambda item: item.batch_id, reverse=True):
            payload = ctx.state("etl_payload", batch.batch_id)
            if payload and period in payload["periods"]:
                if batch.is_blocked:
                    return f"数据质量阻断，批次 {batch.batch_no} 的缺失率超限"
                break
    return None


def input_values(ctx, company_id, period, headers=None):
    current_headers = statements.active_headers(ctx, company_id, period) if headers is None else headers
    prior = statements.active_headers(ctx, company_id, statements.prior_period(period))
    values = statements.financial_values(ctx, current_headers)
    previous = statements.financial_values(ctx, prior)
    if all(key in values for key in ("NET_PROFIT", "INTEREST_EXP", "TAX_EXP")):
        values["EBIT"] = values["NET_PROFIT"] + values["INTEREST_EXP"] + values["TAX_EXP"]
    if "PARENT_NET_PROFIT" not in values and "NET_PROFIT" in values:
        values["PARENT_NET_PROFIT"] = values["NET_PROFIT"]
    if "PARENT_EQUITY" not in values and "EQUITY_TOTAL" in values:
        values["PARENT_EQUITY"] = values["EQUITY_TOTAL"]
    values["PREV_REV"] = previous.get("REV")
    return values, previous


def percent_change(new, old):
    if new is None or old is None or old == 0:
        return None
    return (new - old) / abs(old) * 100


def citations(headers, refs=None):
    return [{"header_id": row.header_id, "stmt_type": row.stmt_type, "stmt": statements.TYPES[row.stmt_type],
             "period": row.period, "version": row.version, **({"account_codes": refs} if refs else {})}
            for row in sorted(headers, key=lambda item: item.stmt_type)]


def peer_metrics(peer, period):
    summary = as_dict(peer)["fin_summary"] or {}
    if not isinstance(summary, dict):
        return {}
    if "periods" in summary:
        entries = summary["periods"]
        summary = entries.get(period, {}) if isinstance(entries, dict) else {}
    if not isinstance(summary, dict) or summary.get("period") not in (None, period):
        return {}
    values = {}
    for key, value in summary.items():
        try:
            number = Decimal(str(value))
            if number.is_finite() and abs(number) < Decimal("1e16"):
                values[key.upper()] = number
        except (InvalidOperation, ValueError):
            continue
    return values


def pool_peer_samples(ctx, company, period, defs, codes):
    """Compute real peer indicator samples from other active watchlist companies in fin_company."""
    samples = []
    for peer_comp in ctx.all("fin_company", status=1):
        if peer_comp.company_id == company.company_id or not getattr(peer_comp, "is_watchlist", 0):
            continue
        pheaders = statements.active_headers(ctx, peer_comp.company_id, period)
        if len({h.stmt_type for h in pheaders}) < 3:
            continue
        pcur, pprev = input_values(ctx, peer_comp.company_id, period, pheaders)
        vals = {}
        for entry in defs:
            if not entry.is_external_visible:
                continue
            tree, _ = expressions.parse_formula(entry.formula_expr, codes)
            res = expressions.calculate(tree, pcur, pprev)
            if res is not None:
                vals[entry.ind_code.upper()] = res
        if vals:
            samples.append(vals)
    return samples


def indicators(ctx, company_id, period, category=None, *, external=False):
    headers = statements.active_headers(ctx, company_id, period)
    blocked = blocked_reason(ctx, company_id, period, headers)
    if blocked:
        return {"period": period, "blocked_reason": blocked, "items": []}
    current, prior = input_values(ctx, company_id, period, headers)
    mom_inputs, mom_prev = input_values(ctx, company_id, statements.prior_period(period))
    yoy_inputs, yoy_prev = input_values(ctx, company_id, statements.prior_period(period, lag=12))
    codes = account_codes(ctx)
    company = ctx.get("fin_company", company_id)
    defs = definitions(ctx, category)
    peers = ctx.all("peer_company", industry_code=company.industry_code, audit_status=1, is_active=1)
    samples = [peer_metrics(peer, period) for peer in peers if peer.company_code != company.company_code]
    if not samples:
        samples = pool_peer_samples(ctx, company, period, defs, codes)
    values = []
    for entry in defs:
        if not ctx.indicator_allowed(company_id, entry, external=external):
            continue
        tree, refs = expressions.parse_formula(entry.formula_expr, codes)
        amount = expressions.calculate(tree, current, prior)
        mom = expressions.calculate(tree, mom_inputs, mom_prev)
        yoy = expressions.calculate(tree, yoy_inputs, yoy_prev)
        safe_refs = [key for key in refs if not external and ctx.account_allowed(company_id, key)]
        inputs = {key: current.get(key) for key in safe_refs}
        previous = {key: prior.get(key) for key in safe_refs if key in prior}
        detail = {"inputs": inputs, "previous_inputs": previous, "result": amount,
                  "note": None if amount is not None else "缺少必要科目或分母为零"}
        sample = [peer[entry.ind_code.upper()] for peer in samples if entry.ind_code.upper() in peer]
        values.append({"ind_code": entry.ind_code, "ind_name": entry.ind_name, "ind_category": entry.ind_category,
            "value": amount, "unit": entry.unit, "formula": entry.formula_expr, "calc_detail": detail,
            "compare_yoy": percent_change(amount, yoy), "compare_mom": percent_change(amount, mom),
            "benchmark": mean(sample) if sample and entry.is_external_visible else None,
            "ind_def_id": entry.ind_def_id, "source_snapshot": citations(headers, safe_refs)})
    return {"period": period, "items": values}


def run_indicators(ctx, company_id, period):
    ctx.company(company_id)
    ctx.lock(f"statement:{company_id}:{period}")
    result = indicators(ctx, company_id, period)
    require(not result.get("blocked_reason"), result.get("blocked_reason"))
    run_id = identifier("CALC")
    for item in result["items"]:
        row = ctx.one("fin_indicator", company_id=company_id, period=period, ind_code=item["ind_code"])
        values = {key: value for key, value in item.items() if key != "ind_category"}
        values.update(calc_run_id=run_id, created_at=now())
        if row:
            ctx.change(row, **values)
        else:
            ctx.add("fin_indicator", company_id=company_id, period=period, **values)
    return {"calc_run_id": run_id, "count": len(result["items"]), "items": result["items"]}


def save_rule(ctx, body):
    names = expressions.RISK_NAMES | {row.ind_code for row in definitions(ctx)}
    expressions.parse_formula(body.condition_expr, names, condition=True)
    if body.ind_code:
        require(ctx.one("fin_indicator_def", ind_code=body.ind_code, status=1), "指标不存在")
    if body.owner_id:
        require(ctx.one("sys_user", user_id=body.owner_id, status=1, is_deleted=0), "责任人不存在或已停用")
    ctx.lock("alert-rule-directory")
    require(not ctx.one("risk_alert_rule", rule_code=body.rule_code), "预警规则编码已存在", 409)
    require(not ctx.one("risk_alert_rule", rule_name=body.rule_name, condition_expr=body.condition_expr,
                        ind_code=body.ind_code, is_active=1), "相同预警规则已存在", 409)
    return as_dict(ctx.add("risk_alert_rule", **body.model_dump(), created_by=ctx.uid, created_at=now(), updated_at=now()))


def alert_view(ctx, row):
    from . import companies as company_service

    events = sorted(ctx.all("risk_alert_event", alert_id=row.alert_id), key=lambda e: e.event_id)
    comp = ctx.get("fin_company", row.company_id)
    meta = {
        "company_code": comp.company_code if comp else None,
        "company_name": comp.company_name if comp else None,
        "short_name": company_service.short_name_of(comp) if comp else None,
        "stock_code": comp.stock_code if comp else None,
    }
    return as_dict(row) | meta | {"timeline": [as_dict(event) for event in events]}


def negative_cash_periods(ctx, company_id, period):
    count = 0
    for lag in range(24):
        values, _ = input_values(ctx, company_id, statements.prior_period(period, lag))
        if values.get("OCF", 0) >= 0:
            break
        count += 1
    return count


def notify_user(ctx, alert, user_id, title):
    if user_id:
        ctx.add("sys_announcement", notice_type="task", title=title, content=f"请在预警中心查看 {alert.alert_no}。",
                target_scope="user", target_user_id=user_id, publisher_id=ctx.uid,
                status=1, published_at=now(), created_at=now())


def escalate_due_alerts(ctx, company_id, period):
    moment = now()
    scopes = {entry.user_id: entry for entry in ctx.all("sys_user_scope", company_id=company_id, status=1)}
    reviewers = [row.user_id for row in ctx.all("sys_user", role_code="cfo", status=1, is_deleted=0)
                 if row.user_id in scopes and scopes[row.user_id].dept_id in (None, row.dept_id)]
    for row in ctx.all("risk_alert", company_id=company_id, period=period):
        due = datetime.fromisoformat(row.due_at) if isinstance(row.due_at, str) else row.due_at
        if row.status == 2 or row.escalated_at or not due or due > moment:
            continue
        ctx.lock(f"alert:{row.alert_id}")
        ctx.session.refresh(row)
        if row.status == 2 or row.escalated_at:
            continue
        ctx.change(row, escalated_at=moment, updated_at=moment)
        ctx.add("risk_alert_event", alert_id=row.alert_id, action="escalate", actor_id=ctx.uid,
                from_status=row.status, to_status=row.status, note="预警逾期未关闭", created_at=moment)
        for identity in set(reviewers) | {row.owner_id}:
            notify_user(ctx, row, identity, "财务风险预警逾期")


def evaluate_alerts(ctx, company_id, period):
    ctx.company(company_id)
    ctx.lock(f"statement:{company_id}:{period}")
    computed = indicators(ctx, company_id, period)
    require(not computed.get("blocked_reason"), computed.get("blocked_reason"))
    escalate_due_alerts(ctx, company_id, period)
    metrics = {item["ind_code"]: item for item in computed["items"]}
    values, _ = input_values(ctx, company_id, period)
    cash = values.get("OCF")
    gap_count = sum(not row.is_available for row in ctx.all("peer_disclosure_check", company_id=company_id, period=period))
    common = {key: item["value"] for key, item in metrics.items()} | {
        "OCF": cash, "consecutive": Decimal(negative_cash_periods(ctx, company_id, period)),
        "gap_count": Decimal(gap_count), "GROSS_MARGIN_MOM": None,
    }
    gross = metrics.get("GROSS_MARGIN")
    previous_values, _ = input_values(ctx, company_id, statements.prior_period(period))
    if gross and gross["value"] is not None and previous_values.get("REV") and previous_values.get("COGS") is not None:
        prior_gross = (previous_values["REV"] - previous_values["COGS"]) / previous_values["REV"] * 100
        common["GROSS_MARGIN_MOM"] = gross["value"] - prior_gross
    alerts = []
    for rule in ctx.all("risk_alert_rule", is_active=1):
        current = metrics.get(rule.ind_code, {})
        if rule.ind_code and not current:
            continue
        expr, refs = expressions.parse_formula(rule.condition_expr, set(common) | expressions.RISK_NAMES, condition=True)
        inputs = common | {"value": current.get("value"), "mom": current.get("compare_mom"), "yoy": current.get("compare_yoy")}
        if not expressions.calculate(expr, inputs):
            continue
        if ctx.one("risk_alert", rule_id=rule.rule_id, company_id=company_id, period=period):
            continue
        owner = ctx.one("sys_user_scope", user_id=rule.owner_id, company_id=company_id, status=1) if rule.owner_id else None
        row = ctx.add("risk_alert", alert_no=identifier("ALT"), rule_id=rule.rule_id, company_id=company_id,
                      period=period, ind_code=rule.ind_code, alert_level=rule.alert_level,
                      content=f"{period} {rule.rule_name}：{rule.condition_expr}",
                      attribution={"rule": rule.rule_code, "inputs": {key: inputs.get(key) for key in refs}},
                      deviation=current.get("compare_mom"), owner_id=owner.user_id if owner else None,
                      due_at=now() + timedelta(days=1 if rule.alert_level == 3 else 3), created_at=now(), updated_at=now())
        ctx.add("risk_alert_event", alert_id=row.alert_id, action="trigger", actor_id=ctx.uid,
                to_status=0, note="预警规则命中", created_at=now())
        notify_user(ctx, row, row.owner_id, "财务风险预警")
        alerts.append(alert_view(ctx, row))
    scores = risk_scores(ctx, company_id, period, metrics=metrics)
    if scores["total_score"] is not None:
        existing = ctx.one("risk_score_record", company_id=company_id, period=period)
        if existing:
            ctx.change(existing, **scores, created_at=now())
        else:
            ctx.add("risk_score_record", company_id=company_id, period=period, **scores, created_at=now())
    return {"triggered_count": len(alerts), "alerts": alerts}


def evaluate_all_alerts(ctx, period):
    targets = ctx.accessible_companies(watchlist_only=True) or ctx.accessible_companies()
    all_alerts = []
    evaluated = []
    for comp in targets:
        headers = statements.active_headers(ctx, comp.company_id, period)
        if blocked_reason(ctx, comp.company_id, period, headers):
            continue
        res = evaluate_alerts(ctx, comp.company_id, period)
        all_alerts.extend(res["alerts"])
        evaluated.append(comp.company_id)
    return {"triggered_count": len(all_alerts), "alerts": all_alerts, "evaluated_companies": evaluated}


def transition_alert(ctx, identity, *, action, note, owner_id=None):
    row = ctx.scoped_get("risk_alert", identity)
    ctx.lock(f"alert:{identity}")
    ctx.session.refresh(row)
    require(row.status != 2, "预警已关闭", 409)
    before = row.status
    if action == "assign":
        assignee = ctx.need("sys_user", owner_id)
        scope = ctx.one("sys_user_scope", user_id=owner_id, company_id=row.company_id, status=1)
        require(assignee.status == 1 and scope and scope.dept_id in (None, assignee.dept_id),
                "责任人不可用或无该上市公司主体权限")
        ctx.change(row, owner_id=owner_id, status=1, updated_at=now())
        notify_user(ctx, row, row.owner_id, "财务风险预警已指派")
    else:
        require(ctx.role == "cfo" or row.owner_id == ctx.uid, "仅责任人或财务总监可关闭该预警", 403)
        require(note and note.strip(), "关闭原因不能为空")
        ctx.change(row, status=2, handle_note=note.strip(), closed_at=now(), confirmer_id=ctx.uid, updated_at=now())
    ctx.add("risk_alert_event", alert_id=identity, action=action, actor_id=ctx.uid, from_status=before,
            to_status=row.status, note=note or "", created_at=now())
    ctx.audit(target_id=identity, change_reason=note or "")
    return alert_view(ctx, row)


def risk_scores(ctx, company_id, period, metrics=None):
    """Compute weighted financial risk score (default 5 dimensions 20/25/15/15/25; custom subsets via P-15 allowed)."""
    if metrics is None:
        metrics = {item["ind_code"]: item for item in indicators(ctx, company_id, period)["items"]}
    weights = loads(sources.setting(
        ctx,
        "risk.score_weights",
        FIVE_DIM_DEFAULT_WEIGHTS,
    ))
    factors = {"solvency": ("CURRENT_RATIO", Decimal(50), Decimal(0)),
               "profitability": ("NET_MARGIN", Decimal(5), Decimal(20)),
               "cashflow": ("OCF_RATIO", Decimal(2), Decimal(70)),
               "operation": ("AR_TURNOVER", Decimal(10), Decimal(0)),
               "growth": ("REV_GROWTH", Decimal(2), Decimal(50))}
    q2 = Decimal("0.01")
    detail = {}
    weighted = Decimal(0)
    for category, weight in weights.items():
        code, multiplier, base = factors[category]
        metric = metrics.get(code, {}).get("value")
        raw_score = max(Decimal(0), min(Decimal(100), base + metric * multiplier)) if metric is not None else None
        score = raw_score.quantize(q2, rounding=ROUND_HALF_UP) if raw_score is not None else None
        weight_ratio = Decimal(str(weight)) / Decimal(100)
        contribution = (weight_ratio * score).quantize(q2, rounding=ROUND_HALF_UP) if score is not None else None
        if contribution is not None:
            weighted += weight_ratio * score
        detail[category] = {"weight": weight_ratio, "score": score,
                            "contribution": contribution, "indicator": code, "indicator_value": metric}
    complete = all(item["score"] is not None or not item["weight"] for item in detail.values())
    total = weighted.quantize(q2, rounding=ROUND_HALF_UP) if complete else None
    level = None if total is None else ("低风险" if total >= 80 else "中风险" if total >= 60 else "高风险")
    trace = " + ".join(f'{item["score"]:.2f} × {item["weight"]:.2f}' for item in detail.values() if item["score"] is not None)
    return {"total_score": total, "risk_level": level, "dimension_detail": detail,
            "formula_trace": f"{trace} = {total:.2f}" if total is not None else "可用指标不足，暂不生成综合评分"}


def migrate_legacy_risk_defaults(db) -> None:
    """Safely upgrade legacy 3-dim default weights (30/30/40) to 5-dim once per DB, never overwriting user saves."""
    with db.session() as session:
        ctx = _MigrationCtx(db, session)
        ctx.lock("migration:risk_defaults")
        if ctx.state("migration", "risk_weights_v2"):
            return
        param = ctx.one("sys_param", param_code="risk.score_weights")
        if param and ctx.one("sys_audit_log", action_type="parameter_change", target_id=str(param.param_id)):
            ctx.save_state("migration", "risk_weights_v2", {"done": True, "migrated": False, "source": "audit_history"})
            session.commit()
            return
        migrated = False
        active_weights = None
        if param:
            try:
                parsed = loads(param.param_value)
                if isinstance(parsed, dict):
                    active_weights = parsed
                    if (
                        set(parsed) == set(LEGACY_THREE_DIM_WEIGHTS)
                        and all(Decimal(str(parsed[k])) == v for k, v in LEGACY_THREE_DIM_WEIGHTS.items())
                    ):
                        ctx.change(
                            param,
                            param_value=FIVE_DIM_DEFAULT_WEIGHTS,
                            value_range="各项权重之和=100%(支持在5个维度内自定义)",
                            description="偿债20%、盈利25%、营运15%、成长15%、现金流25%",
                            updated_at=now(),
                        )
                        active_weights = loads(FIVE_DIM_DEFAULT_WEIGHTS)
                        migrated = True
            except (ValueError, TypeError, InvalidOperation):
                pass
        else:
            active_weights = loads(FIVE_DIM_DEFAULT_WEIGHTS)

        if migrated or (isinstance(active_weights, dict) and set(active_weights) == CATEGORIES):
            for rec in ctx.all("risk_score_record"):
                detail = rec.dimension_detail
                if isinstance(detail, str):
                    try:
                        detail = loads(detail)
                    except ValueError:
                        detail = {}
                if isinstance(detail, dict) and set(detail) == {"solvency", "profitability", "cashflow"}:
                    scores = risk_scores(ctx, rec.company_id, rec.period)
                    if scores["total_score"] is not None:
                        ctx.change(rec, **scores, created_at=now())
        ctx.save_state("migration", "risk_weights_v2", {"done": True, "migrated": migrated})
        session.commit()


