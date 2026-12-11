import json
from datetime import date
from statistics import mean

from app.core.errors import require
from app.core.masking import redact_text
from app.core.security import identifier, now
from app.models.database import as_dict
from . import companies as company_service, finance, statements

VALUATION_MAX_AGE_DAYS = 30
REPORT_NAMES = {
    "monthly": "法定报告期分析报告",
    "special": "专项分析报告",
    "ir": "投资者关系材料",
    "benchmark": "同业对标报告",
    "overview": "多公司财务总览对比报告",
}


def save_peer(ctx, body):
    ctx.lock("peer-directory")
    require(ctx.one("sys_dict_item", dict_type="industry", item_code=body.industry_code, status=1) or
            ctx.one("fin_company", industry_code=body.industry_code, status=1), "行业编码不存在")
    values = body.model_dump() | {"audit_status": 0, "operator_id": ctx.uid, "updated_at": now(),
                                 "auditor_id": None, "valuation_date": now().date() if
                                 body.valuation_pe is not None or body.valuation_pb is not None else None}
    row = ctx.one("peer_company", company_code=body.company_code)
    if row:
        return as_dict(ctx.change(row, **values))
    return as_dict(ctx.add("peer_company", **values, created_at=now()))


def approve_peer(ctx, identity, approved):
    ctx.lock("peer-directory")
    row = ctx.need("peer_company", identity)
    before = row.audit_status
    ctx.change(row, audit_status=int(approved), auditor_id=ctx.uid, updated_at=now())
    ctx.audit(action_type="peer_approval", target_id=identity, before_val={"audit_status": before},
              after_val={"audit_status": row.audit_status})
    return as_dict(row)


def benchmarks(ctx, company, period, industry_code=None):
    industry = industry_code or company.industry_code
    approved_peers = ctx.all("peer_company", industry_code=industry, audit_status=1, is_active=1)
    selected_peers = sorted([peer for peer in approved_peers if peer.company_code != company.company_code],
                            key=lambda row: row.peer_id)

    metrics = finance.indicators(ctx, company.company_id, period, external=True)["items"]
    averages = {}
    company_metrics = []
    today = now().date()

    if selected_peers:
        benchmark_source = "approved_peers"
        peer_metrics_map = {row.peer_id: finance.peer_metrics(row, period) for row in selected_peers}
        peers_used = [
            {"peer_id": row.peer_id, "company_code": row.company_code, "company_name": row.company_name,
             "source": row.source}
            for row in selected_peers
        ]
        valued = []
        for row in selected_peers:
            if row.valuation_pe is None and row.valuation_pb is None:
                continue
            observed = date.fromisoformat(row.valuation_date) if isinstance(row.valuation_date, str) else row.valuation_date
            age = (today - observed).days if observed else None
            valued.append({"peer_id": row.peer_id, "valuation_date": observed, "age_days": age,
                           "is_stale": age is None or age < 0 or age > VALUATION_MAX_AGE_DAYS,
                           "valuation_pe": row.valuation_pe, "valuation_pb": row.valuation_pb})
    else:
        # Default V2.0 mode: benchmark directly against real listed companies in the watchlist pool
        benchmark_source = "real_watchlist_pool"
        pool = [
            row for row in ctx.all("fin_company", status=1)
            if row.company_id != company.company_id and getattr(row, "is_watchlist", 0)
        ]
        pool.sort(key=lambda row: row.company_id)
        peer_metrics_map = {}
        peers_used = []
        for row in pool:
            ind_out = finance.indicators(ctx, row.company_id, period, external=True)
            if ind_out.get("blocked_reason"):
                continue
            peer_metrics_map[row.company_id] = {
                item["ind_code"].upper(): item["value"]
                for item in ind_out["items"] if item["value"] is not None
            }
            peers_used.append({
                "company_id": row.company_id,
                "company_code": row.company_code,
                "short_name": company_service.short_name_of(row),
                "company_name": row.company_name,
                "stock_code": row.stock_code,
                "industry_name": getattr(row, "industry_name", None) or row.industry_code,
                "source": "东方财富公开财报",
            })
        valued = []

    for item in metrics:
        code = item["ind_code"].upper()
        sample = [values[code] for values in peer_metrics_map.values() if values.get(code) is not None]
        amount = item["value"]
        average = mean(sample) if sample else None
        averages[code] = average
        rank = None
        if amount is not None and sample:
            all_vals = sorted([amount, *sample], reverse=True)
            rank = all_vals.index(amount) + 1
        company_metrics.append({
            "ind_code": code,
            "ind_name": item["ind_name"],
            "value": amount,
            "unit": item["unit"],
            "peer_avg": average,
            "gap": amount - average if amount is not None and sample else None,
            "percentile": round(sum(value <= amount for value in sample) / len(sample) * 100, 2)
                          if amount is not None and sample else None,
            "rank": rank,
            "pool_size": len(sample) + (1 if amount is not None else 0),
            "sample_size": len(sample),
        })

    valid = [item for item in valued if not item["is_stale"]]
    valuation = {key: mean(data) if (data := [item[key] for item in valid if item[key] is not None]) else None
                 for key in ("valuation_pe", "valuation_pb")}
    return {
        "benchmark_source": benchmark_source,
        "company_metrics": company_metrics,
        "peer_avg": averages,
        "peers_used": peers_used,
        "valuation_summary": valuation,
        "valuation_timeliness": {
            "as_of": today,
            "max_age_days": VALUATION_MAX_AGE_DAYS,
            "items": valued,
            "is_realtime": False,
        },
    }


def disclosure_checks(ctx, company_id, period):
    rows = sorted(ctx.all("peer_disclosure_check", company_id=company_id, period=period), key=lambda row: row.check_id)
    return {"items": [as_dict(row) for row in rows], "gap_count": sum(not row.is_available for row in rows)}


def run_disclosure(ctx, company, period):
    company_id = company.company_id
    ctx.lock(f"statement:{company_id}:{period}")
    headers = statements.active_headers(ctx, company_id, period)
    blocked = finance.blocked_reason(ctx, company_id, period, headers)
    accounts = {} if blocked else statements.financial_values(ctx, headers)
    comparison = benchmarks(ctx, company, period)
    company_metrics = {row["ind_code"]: row for row in comparison["company_metrics"]}
    gross = company_metrics.get("GROSS_MARGIN", {})
    roe = company_metrics.get("ROE", {})
    streak = finance.negative_cash_periods(ctx, company_id, period) if not blocked else 0
    proved = ctx.all("report_doc", company_id=company_id, period=period, status=3, is_external_caliber=1, is_deleted=0)
    rules = [
        ("DISC-REV", "营业收入及变动说明", accounts.get("REV") is not None, "major",
         f"生效利润表营业收入 {accounts.get('REV')} 万元" if accounts.get("REV") is not None else "缺少生效利润表营业收入"),
        ("DISC-GM", "毛利率及同业对比口径", gross.get("value") is not None and gross.get("peer_avg") is not None,
         "warning", f"本公司毛利率 {gross.get('value')}，可比样本 {gross.get('sample_size', 0)} 家"),
        ("DISC-ROE", "净资产收益率同业对标", roe.get("value") is not None and roe.get("peer_avg") is not None,
         "warning", f"本公司净资产收益率 {roe.get('value')}，可比样本 {roe.get('sample_size', 0)} 家"),
        ("DISC-OCF", "经营现金流连续异常说明", accounts.get("OCF") is not None and (streak < 2 or any(
            "现金流" in (row.content or "") and "应收" in (row.content or "") for row in proved)),
         "major", f"连续 {streak} 期经营现金流为负" + ("，检查已发布的公开材料是否包含回款说明" if streak >= 2 else "")),
    ]
    for code, name, available, gap, evidence in rules:
        values = {"item_name": name, "is_available": int(available), "gap_level": "none" if available else gap,
                  "evidence": blocked or evidence, "rule_version": "D-01-V2.0", "checked_at": now()}
        row = ctx.one("peer_disclosure_check", company_id=company_id, period=period, item_code=code)
        if row:
            ctx.change(row, **values)
        else:
            ctx.add("peer_disclosure_check", company_id=company_id, period=period, item_code=code, **values)
    return disclosure_checks(ctx, company_id, period)


def template_sections(config):
    if isinstance(config, list):
        return [str(row.get("sec") or row.get("title") or row.get("name") or "").strip()
                for row in config if row.get("on", row.get("enabled", True))]
    if isinstance(config.get("sections"), list):
        return template_sections([row if isinstance(row, dict) else {"name": row} for row in config["sections"]])
    return [str(key).strip() for key, enabled in config.items() if enabled]


def save_template(ctx, body):
    ctx.lock("report-templates")
    require(any(template_sections(body.sections_config)), "报告模板至少需要一个启用章节")
    templates = ctx.all("report_template")
    require(not any(row.template_code.casefold() == body.template_code.casefold() or
                    row.template_name.casefold() == body.template_name.casefold() for row in templates),
            "报告模板名称或编码已存在", 409)
    require(ctx.role != "ir" or body.template_type in ("ir", "benchmark", "overview"), "IR 只能维护对外模板", 403)
    return as_dict(ctx.add("report_template", **body.model_dump(), operator_id=ctx.uid, created_at=now(), updated_at=now()))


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


def report_view(ctx, report):
    entries = sorted(ctx.all("report_review_log", report_id=report.report_id), key=lambda row: row.review_id)
    result = as_dict(report) | {"review_chain": [as_dict(row) for row in entries]}
    result["company_ids"] = _parse_company_ids(result.get("company_ids_json"), report.company_id)
    if report.is_external_caliber:
        result["labels"] = ["非最终稿", "非实时", "已脱敏"]
    return result


def visible_report(ctx, row):
    require(ctx.role != "ir" or row.is_external_caliber, "IR 无权访问内部报告", 403)
    return row


def evidence_lines(metrics):
    return [f'- {row["ind_name"]}：{row["value"]:.2f}{row["unit"]}' if row["value"] is not None
            else f'- {row["ind_name"]}：缺少可用数据' for row in metrics]


def _generate_multi_report(ctx, body, template, external):
    if body.company_ids:
        target_ids = list(dict.fromkeys(body.company_ids))
        target_comps = [ctx.company(cid) for cid in target_ids]
    else:
        target_comps = ctx.accessible_companies(watchlist_only=True) or ctx.accessible_companies()
        require(target_comps, "没有可用于生成对比报告的上市公司", 404)
        target_ids = [c.company_id for c in target_comps]

    anchor = ctx.company(body.company_id or target_ids[0])
    if anchor.company_id not in target_ids:
        target_ids = [anchor.company_id] + target_ids
        target_comps = [anchor] + target_comps

    ctx.lock(f"multi-report:{body.period}")
    title = redact_text(body.title or f"{body.period} 多公司财务总览对比报告")
    scope = redact_text(body.scope_desc or "、".join(
        f"{company_service.short_name_of(c)}({c.stock_code})" for c in target_comps
    ))

    cite = []
    comp_summaries = []
    all_risks = []
    for comp in target_comps:
        res = finance.indicators(ctx, comp.company_id, body.period, external=external)
        require(not res.get("blocked_reason"), f"{company_service.short_name_of(comp)}：{res.get('blocked_reason')}")
        headers = statements.active_headers(ctx, comp.company_id, body.period)
        raw_vals = statements.financial_values(ctx, headers)
        ind_map = {item["ind_code"]: item["value"] for item in res["items"]}
        sname = company_service.short_name_of(comp)
        comp_summaries.append({
            "company": comp, "short_name": sname, "raw": raw_vals, "ind": ind_map,
        })
        for citem in finance.citations(headers):
            cite.append(citem | {"company_id": comp.company_id, "company_code": comp.company_code,
                                 "short_name": sname, "stock_code": comp.stock_code})
        for alert in ctx.all("risk_alert", company_id=comp.company_id, period=body.period):
            if alert.status != 2:
                all_risks.append((sname, alert))

    def fnum(val, suffix=""):
        if val is None:
            return "-"
        return f"{val:,.2f}{suffix}" if suffix == "" else f"{val:.2f}{suffix}"

    lines = [
        f"# {title}",
        "",
        f"分析主体：{scope} · 报告期：{body.period} · 金额单位：万元",
    ]
    if external:
        lines.extend(["", "> 非最终稿 / 非实时 / 已脱敏", "> AI辅助解读，不构成投资建议"])
    elif scope:
        lines.extend(["", f"分析范围：{scope}"])

    table_lines = [
        "| 公司 | 股票代码 | 营业收入(万元) | 净利润(万元) | 经营现金流(万元) | 毛利率(%) | 净利率(%) | ROE(%) | 资产负债率(%) |",
        "| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: |",
    ]
    for item in comp_summaries:
        c = item["company"]
        r = item["raw"]
        m = item["ind"]
        table_lines.append(
            f"| {item['short_name']} | {c.stock_code or '-'} | {fnum(r.get('REV'))} | {fnum(r.get('NET_PROFIT'))} | "
            f"{fnum(r.get('OCF'))} | {fnum(m.get('GROSS_MARGIN'), '%')} | {fnum(m.get('NET_MARGIN'), '%')} | "
            f"{fnum(m.get('ROE'), '%')} | {fnum(m.get('DEBT_ASSET_RATIO'), '%')} |"
        )

    for section in template_sections(as_dict(template)["sections_config"]):
        if not section:
            continue
        lines.extend(["", f"## {redact_text(section)}"])
        if "总览" in section or "概况" in section or "核心" in section:
            lines.extend(table_lines)
        elif "盈利" in section or "成长" in section or "对比" in section:
            for item in comp_summaries:
                m = item["ind"]
                lines.append(
                    f"- {item['short_name']}({item['company'].stock_code})：毛利率 {fnum(m.get('GROSS_MARGIN'), '%')}，"
                    f"净利率 {fnum(m.get('NET_MARGIN'), '%')}，ROE {fnum(m.get('ROE'), '%')}，"
                    f"营收同比 {fnum(m.get('REV_GROWTH'), '%')}，研发费用率 {fnum(m.get('RND_RATIO'), '%')}。"
                )
        elif "偿债" in section or "现金流" in section:
            for item in comp_summaries:
                m = item["ind"]
                r = item["raw"]
                lines.append(
                    f"- {item['short_name']}({item['company'].stock_code})：资产负债率 {fnum(m.get('DEBT_ASSET_RATIO'), '%')}，"
                    f"流动比率 {fnum(m.get('CURRENT_RATIO'), '倍')}，经营现金流 {fnum(r.get('OCF'))} 万元，"
                    f"净现比 {fnum(m.get('OCF_TO_PROFIT'), '倍')}。"
                )
        elif "风险" in section or "预警" in section or "合规" in section:
            lines.append(f"本期跨公司未关闭风险预警共 {len(all_risks)} 项。")
            if not external:
                for sname, alert in all_risks:
                    lines.append(f"- [{sname}] {redact_text(alert.content)}")
            else:
                lines.append("- 对外口径已隐藏内部处置明细，请结合法定财报附注审慎参考。")
        else:
            lines.extend(table_lines)

    lines.extend([
        "", "## 数据引用",
        *[f'- {item["short_name"]}({item["stock_code"]}) {item["stmt"]} {item["period"]} {item["version"]}' for item in cite],
    ])

    series = sorted(ctx.all("report_doc", company_id=anchor.company_id, report_type=body.report_type,
                            period=body.period, template_id=body.template_id, author_id=ctx.uid, is_deleted=0),
                    key=lambda row: (row.version, row.report_id))
    parent = series[-1] if series else None
    extra = {}
    cols = set(ctx.table("report_doc").__table__.columns.keys())
    if "scope_type" in cols:
        extra["scope_type"] = "multi"
    if "company_ids_json" in cols:
        extra["company_ids_json"] = target_ids

    report = ctx.add(
        "report_doc", company_id=anchor.company_id, report_type=body.report_type, title=title,
        period=body.period, scope_desc=scope if not external else "", template_id=body.template_id,
        content=redact_text("\n".join(lines)), citations=cite, is_external_caliber=int(external),
        series_id=(parent.series_id if parent else None) or identifier("REPORT"),
        parent_report_id=parent.report_id if parent else None,
        version=parent.version + 1 if parent else 1,
        snapshot_meta={"headers": cite, "template_id": template.template_id, "scope_type": "multi", "company_ids": target_ids},
        author_id=ctx.uid, created_at=now(), updated_at=now(), **extra,
    )
    ctx.audit(action_type="report_generate", target_id=report.report_id, after_val={"scope_type": "multi", "company_ids": target_ids})
    return report_view(ctx, report)


def generate_report(ctx, body):
    template = ctx.need("report_template", body.template_id)
    require(template.status == 1, "报告模板已停用")
    compatible_types = {
        "overview": {"overview", "benchmark"},
        "special": {"special", "monthly", "benchmark"},
    }.get(body.report_type, {body.report_type})
    require(template.template_type in compatible_types, "报告类型与模板不一致")
    external = bool(body.report_type == "ir" or template.is_external_caliber or ctx.role == "ir")
    require(ctx.role != "ir" or body.report_type in ("ir", "benchmark", "overview"), "IR 仅可生成对外报告", 403)

    if body.scope_type == "multi" or (body.company_ids and len(body.company_ids) > 1) or (
        body.report_type == "overview" and body.company_id is None
    ):
        return _generate_multi_report(ctx, body, template, external)

    company = ctx.company(body.company_id)
    company_id = company.company_id
    ctx.lock(f"statement:{company_id}:{body.period}")
    metrics = finance.indicators(ctx, company_id, body.period, external=external)
    require(not metrics.get("blocked_reason"), metrics.get("blocked_reason"))
    headers = statements.active_headers(ctx, company_id, body.period)
    cite = finance.citations(headers)
    title = redact_text(body.title or f"{body.period} {company_service.short_name_of(company)} {REPORT_NAMES[body.report_type]}")
    scope = redact_text(body.scope_desc or "")
    lines = [f"# {title}", "", f"{company.company_name} · {body.period} · 金额单位万元"]
    if external:
        lines.extend(["", "> 非最终稿 / 非实时 / 已脱敏", "> AI辅助解读，不构成投资建议"])
    elif scope:
        lines.extend(["", f"分析范围：{scope}"])
    risk = [row for row in ctx.all("risk_alert", company_id=company_id, period=body.period) if row.status != 2]
    comparison = benchmarks(ctx, company, body.period) if body.report_type in ("ir", "benchmark", "overview") else None
    for section in template_sections(as_dict(template)["sections_config"]):
        if not section:
            continue
        lines.extend(["", f"## {redact_text(section)}"])
        if ("同业" in section or "对标" in section or "行业" in section) and comparison:
            lines.append(f"可比真实上市公司/已审核样本 {len(comparison['peers_used'])} 家。")
            lines.extend(f'- {row["ind_name"]}：同池均值 {row["peer_avg"]:.2f}{row["unit"]}'
                         for row in comparison["company_metrics"] if row["peer_avg"] is not None)
        elif "披露" in section:
            result = disclosure_checks(ctx, company_id, body.period)
            lines.append(f"已核查 {len(result['items'])} 项，缺口 {result['gap_count']} 项。" if result["items"]
                         else "该期间尚无已执行的披露核查记录。")
            lines.extend(f'- {row["item_name"]}：{"已覆盖" if row["is_available"] else "待补充"}'
                         for row in result["items"])
        elif "风险" in section or "预警" in section:
            lines.append(f"本期未关闭预警 {len(risk)} 项。")
            if not external:
                lines.extend(f"- {redact_text(row.content)}" for row in risk)
        elif "建议" in section or "合规" in section:
            lines.append("复核异常指标及其底层报表口径，并记录下一步处置与责任分工。")
        else:
            lines.extend(evidence_lines(metrics["items"]))
    lines.extend(["", "## 数据引用", *[f'- {item["stmt"]} {item["period"]} {item["version"]}' for item in cite]])
    series = sorted(ctx.all("report_doc", company_id=company_id, report_type=body.report_type,
                            period=body.period, template_id=body.template_id, author_id=ctx.uid, is_deleted=0),
                    key=lambda row: (row.version, row.report_id))
    parent = series[-1] if series else None
    extra = {}
    cols = set(ctx.table("report_doc").__table__.columns.keys())
    if "scope_type" in cols:
        extra["scope_type"] = "single"
    if "company_ids_json" in cols:
        extra["company_ids_json"] = [company_id]

    report = ctx.add("report_doc", company_id=company_id, report_type=body.report_type, title=title,
        period=body.period, scope_desc=scope if not external else "", template_id=body.template_id,
        content=redact_text("\n".join(lines)), citations=cite, is_external_caliber=int(external),
        series_id=(parent.series_id if parent else None) or identifier("REPORT"), parent_report_id=parent.report_id if parent else None,
        version=parent.version + 1 if parent else 1, snapshot_meta={"headers": cite, "template_id": template.template_id},
        author_id=ctx.uid, created_at=now(), updated_at=now(), **extra)
    ctx.audit(action_type="report_generate", target_id=report.report_id)
    return report_view(ctx, report)


def transition_report(ctx, identity, action, body):
    row = visible_report(ctx, ctx.scoped_get("report_doc", identity))
    ctx.lock(f"report:{identity}")
    ctx.session.refresh(row)
    require(row.revision == body.revision, "报告已变更，请刷新后重试", 409)
    transitions = {"submit": ((0, 4), 1), "approve": ((1,), 2), "reject": ((1,), 4), "publish": ((2,), 3)}
    allowed, target = transitions[action]
    require(row.status in allowed, "当前状态不允许执行该报告操作")
    note = (getattr(body, "review_note", None) or "").strip()
    if action == "reject":
        require(note, "退回意见不能为空")
    moment = now()
    before = row.status
    values = {"status": target, "revision": row.revision + 1, "updated_at": moment}
    if action in {"approve", "reject"}:
        values.update(reviewer_id=ctx.uid, review_note=note, reviewed_at=moment)
    if action == "publish":
        values["published_at"] = moment
    ctx.change(row, **values)
    ctx.add("report_review_log", report_id=identity, action=action, actor_id=ctx.uid, from_status=before,
            to_status=target, review_note=note, created_at=moment)
    ctx.audit(action_type=action, target_id=identity, before_val={"status": before},
              after_val={"status": target, "revision": row.revision}, change_reason=note)
    return report_view(ctx, row)
