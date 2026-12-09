"""Multi-company overview, watchlist management, cross-company comparison,
and public disclosure synchronization services (V2.0).
"""
from __future__ import annotations

import json
import re
from datetime import timedelta
from decimal import Decimal
from hashlib import sha256
from statistics import mean

from app.core.errors import DomainError, require
from app.core.security import identifier, now
from app.models.database import as_dict
from . import eastmoney, finance, portal, sources, statements

SHORT_NAMES = {
    "CATL": "宁德时代",
    "BYD": "比亚迪",
    "MOUTAI": "贵州茅台",
    "MIDEA": "美的集团",
    "LONGI": "隆基绿能",
}

DEFAULT_COMPARISON_INDICATORS = [
    "GROSS_MARGIN",
    "NET_MARGIN",
    "ROE",
    "DEBT_ASSET_RATIO",
    "CURRENT_RATIO",
    "REV_GROWTH",
    "RND_RATIO",
    "OCF_TO_PROFIT",
    "ASSET_TURNOVER",
]

CORE_ACCOUNT_KEYS = [
    "REV", "NET_PROFIT", "PARENT_NET_PROFIT", "OCF",
    "ASSET_TOTAL", "LIAB_TOTAL", "EQUITY_TOTAL", "RND_EXP",
]

STATEMENT_TOTAL_KEYS = (
    "REV", "NET_PROFIT", "PARENT_NET_PROFIT",
    "ASSET_TOTAL", "LIAB_TOTAL", "EQUITY_TOTAL", "OCF",
)


def short_name_of(company) -> str:
    code = getattr(company, "company_code", None) or (company.get("company_code") if isinstance(company, dict) else "")
    if code in SHORT_NAMES:
        return SHORT_NAMES[code]
    name = getattr(company, "company_name", None) or (company.get("company_name") if isinstance(company, dict) else "")
    cleaned = re.sub(r"(?:新能源科技|科技|集团|酒)?股份有限公司.*$", "", name)
    cleaned = re.sub(r"有限公司.*$", "", cleaned).strip()
    return cleaned or name or code


def _to_float(val):
    if val is None:
        return None
    if isinstance(val, Decimal):
        return round(float(val), 4)
    return round(float(val), 4)


def _infer_report_type(period: str, header=None) -> str:
    if header is not None and getattr(header, "report_type", None):
        return header.report_type
    month = period.split("-")[1]
    return {"03": "Q1", "06": "H1", "09": "Q3", "12": "FY"}.get(month, "M")


def _period_source_meta(headers: list, period: str) -> dict:
    if not headers:
        return {
            "report_type": _infer_report_type(period),
            "report_date": None,
            "disclosure_date": None,
            "source_name": None,
            "source_url": None,
        }
    ordered = sorted(headers, key=lambda h: h.stmt_type)
    return {
        "report_type": _infer_report_type(period, ordered[0]),
        "report_date": next((getattr(h, "report_date", None) for h in ordered if getattr(h, "report_date", None)), None),
        "disclosure_date": next((getattr(h, "disclosure_date", None) for h in ordered if getattr(h, "disclosure_date", None)), None),
        "source_name": next((getattr(h, "source_name", None) for h in ordered if getattr(h, "source_name", None)), "东方财富公开财报"),
        "source_url": next((getattr(h, "source_url", None) for h in ordered if getattr(h, "source_url", None)), None),
    }


def _company_periods(ctx, company_id: int) -> list[dict]:
    headers = ctx.all("fin_statement_header", company_id=company_id, is_active=1)
    by_period: dict[str, dict] = {}
    for h in headers:
        p = h.period
        entry = by_period.setdefault(p, {
            "period": p,
            "report_type": _infer_report_type(p, h),
            "report_date": getattr(h, "report_date", None),
            "disclosure_date": getattr(h, "disclosure_date", None),
            "source_name": getattr(h, "source_name", None) or "东方财富公开财报",
            "stmt_types": set(),
        })
        entry["stmt_types"].add(h.stmt_type)
        if not entry["report_date"] and getattr(h, "report_date", None):
            entry["report_date"] = h.report_date
    return [
        {k: v for k, v in item.items() if k != "stmt_types"}
        for _, item in sorted(by_period.items())
        if len(item["stmt_types"]) == 3
    ]


def _company_metrics_snapshot(ctx, company_id: int, period: str, *, external: bool) -> dict:
    headers = statements.active_headers(ctx, company_id, period)
    if len({h.stmt_type for h in headers}) < 3:
        return {}
    raw_vals = statements.financial_values(ctx, headers)
    ind_res = finance.indicators(ctx, company_id, period, external=external)
    ind_map = {item["ind_code"]: item["value"] for item in ind_res.get("items", [])}
    ind_yoy = {item["ind_code"]: item["compare_yoy"] for item in ind_res.get("items", [])}
    snap = {"period": period, "report_type": _infer_report_type(period, headers[0])}
    for key in CORE_ACCOUNT_KEYS:
        if key in raw_vals:
            snap[key] = _to_float(raw_vals[key])
    for code, val in ind_map.items():
        snap[code] = _to_float(val)
    snap["_yoy"] = {code: _to_float(val) for code, val in ind_yoy.items()}
    return snap


def list_companies(ctx, *, industry_code: str | None = None, watchlist_only: bool = False, period: str | None = None):
    rows = ctx.accessible_companies(watchlist_only=watchlist_only)
    if industry_code:
        rows = [row for row in rows if row.industry_code == industry_code]
    external = not ctx.user or ctx.role == "ir"
    items = []
    for row in rows:
        pmeta = _company_periods(ctx, row.company_id)
        avail = [item["period"] for item in pmeta]
        latest_meta = pmeta[-1] if pmeta else None
        fy_metas = [item for item in pmeta if item["report_type"] == "FY"]
        latest_fy = fy_metas[-1] if fy_metas else latest_meta

        target_period = period or (latest_fy["period"] if latest_fy else None)
        summary = {}
        if target_period and target_period in avail:
            snap = _company_metrics_snapshot(ctx, row.company_id, target_period, external=external)
            snap.pop("_yoy", None)
            summary = snap

        entry = as_dict(row) | {
            "short_name": short_name_of(row),
            "latest_period": latest_meta["period"] if latest_meta else None,
            "latest_report_type": latest_meta["report_type"] if latest_meta else None,
            "latest_report_date": latest_meta["report_date"] if latest_meta else None,
            "latest_fy_period": latest_fy["period"] if latest_fy else None,
            "available_periods": avail,
            "source_name": latest_meta["source_name"] if latest_meta else "东方财富公开财报",
            "summary_metrics": summary,
        }
        items.append(entry)
    return {"items": items, "total": len(items)}


def create_company(ctx, body):
    ctx.lock("company-directory")
    code = body.company_code.strip().upper()
    require(not ctx.one("fin_company", company_code=code), "公司编码已存在", 409)
    stock = (body.stock_code or "").strip().upper()
    exchange = body.exchange
    if not exchange and stock:
        if stock.endswith(".SH"):
            exchange = "SH"
        elif stock.endswith(".SZ"):
            exchange = "SZ"
        elif stock.endswith(".BJ"):
            exchange = "BJ"
    industry_name = body.industry_name
    if not industry_name:
        dict_item = ctx.one("sys_dict_item", dict_type="industry", item_code=body.industry_code)
        industry_name = dict_item.item_name if dict_item else body.industry_code

    moment = now()
    row = ctx.add(
        "fin_company",
        company_code=code,
        company_name=body.company_name.strip(),
        stock_code=stock or None,
        exchange=exchange,
        industry_code=body.industry_code,
        industry_name=industry_name,
        market_segment=body.market_segment,
        base_currency=body.base_currency or "CNY",
        is_demo=0,
        is_watchlist=body.is_watchlist,
        data_provider=body.data_provider or "eastmoney",
        company_profile=body.company_profile,
        status=1,
        created_at=moment,
        updated_at=moment,
    )
    # Authorize current user + all active admin/cfo/analyst/auditor/ir users so watchlist stays coherent
    target_users = {ctx.uid}
    for u in ctx.all("sys_user", status=1, is_deleted=0):
        if u.role_code in ("admin", "cfo", "analyst", "auditor", "ir"):
            target_users.add(u.user_id)
    for uid in sorted(target_users):
        u = ctx.get("sys_user", uid)
        if not u or ctx.one("sys_user_scope", user_id=uid, company_id=row.company_id):
            continue
        scope_val = "EXTERNAL" if u.role_code == "ir" else "*"
        ctx.add(
            "sys_user_scope",
            user_id=uid,
            company_id=row.company_id,
            dept_id=u.dept_id,
            account_scope=scope_val,
            indicator_scope=scope_val,
            status=1,
            created_at=moment,
        )
    ctx.audit(action_type="create_company", target_id=row.company_id, after_val={"company_code": code, "stock_code": stock})
    return as_dict(row) | {"short_name": short_name_of(row)}


def update_company(ctx, company_id: int, body):
    row = ctx.company(company_id)
    ctx.lock(f"company:{company_id}")
    updates = {k: v for k, v in body.model_dump(exclude_unset=True).items()}
    require(updates, "未提供需要更新的字段")
    before = {k: getattr(row, k, None) for k in updates}
    updates["updated_at"] = now()
    ctx.change(row, **updates)
    ctx.audit(action_type="update_company", target_id=company_id, before_val=before, after_val=updates)
    return as_dict(row) | {"short_name": short_name_of(row)}


def _parse_id_list(raw: str | None) -> list[int] | None:
    if not raw:
        return None
    ids = []
    for part in raw.split(","):
        text = part.strip()
        if not text:
            continue
        require(text.isdigit() and int(text) > 0, "company_ids 须为逗号分隔的正整数")
        cid = int(text)
        if cid not in ids:
            ids.append(cid)
    return ids or None


def _select_companies(ctx, company_ids_str: str | None = None):
    accessible = ctx.accessible_companies()
    by_id = {row.company_id: row for row in accessible}
    ids = _parse_id_list(company_ids_str)
    if ids is None:
        return accessible
    selected = []
    for cid in ids:
        require(cid in by_id, f"公司 {cid} 不存在或无权访问", 403 if ctx.user else 404)
        selected.append(by_id[cid])
    return selected


def _build_ranking(company_entries: list[dict], metric_key: str, unit: str) -> list[dict]:
    ranked = [
        {
            "company_id": item["company_id"],
            "company_code": item["company_code"],
            "short_name": item["short_name"],
            "stock_code": item["stock_code"],
            "industry_name": item["industry_name"],
            "value": item["metrics"].get(metric_key),
            "unit": unit,
        }
        for item in company_entries
        if item["metrics"].get(metric_key) is not None
    ]
    ranked.sort(key=lambda x: x["value"], reverse=True)
    for idx, item in enumerate(ranked, 1):
        item["rank"] = idx
    return ranked


def overview(ctx, *, period: str | None = None, report_type: str | None = "FY", company_ids: str | None = None):
    selected = _select_companies(ctx, company_ids)
    external = not ctx.user or ctx.role == "ir"

    # Gather all periods across selected companies
    period_meta_map: dict[str, dict] = {}
    for comp in selected:
        for pitem in _company_periods(ctx, comp.company_id):
            period_meta_map.setdefault(pitem["period"], pitem)

    all_period_metas = [period_meta_map[p] for p in sorted(period_meta_map)]
    rt_upper = (report_type or "").strip().upper()
    if period:
        chosen_period = period
        chosen_rt = period_meta_map.get(period, {}).get("report_type") or _infer_report_type(period)
    else:
        filtered = [m for m in all_period_metas if not rt_upper or rt_upper == "ALL" or m["report_type"] == rt_upper]
        chosen_meta = filtered[-1] if filtered else (all_period_metas[-1] if all_period_metas else None)
        chosen_period = chosen_meta["period"] if chosen_meta else now().strftime("%Y-%m")
        chosen_rt = chosen_meta["report_type"] if chosen_meta else (rt_upper or "FY")

    available_periods = [
        m["period"] for m in all_period_metas
        if not rt_upper or rt_upper == "ALL" or m["report_type"] == rt_upper
    ]
    if chosen_period not in available_periods and chosen_period in period_meta_map:
        available_periods = sorted(set(available_periods) | {chosen_period})

    can_see_alerts = ctx.role in ("analyst", "cfo", "auditor", "admin")
    company_entries = []
    all_open_alerts = []
    total_open_alert_count = 0
    high_risk_alert_count = 0
    reconciled_statement_count = 0

    for comp in selected:
        reconciled_statement_count += len(
            ctx.all("fin_statement_header", company_id=comp.company_id, is_active=1, is_reconciled=1)
        )
        period_headers = statements.active_headers(ctx, comp.company_id, chosen_period)
        pmeta = _period_source_meta(period_headers, chosen_period)
        snap = _company_metrics_snapshot(ctx, comp.company_id, chosen_period, external=external)
        yoy_map = snap.pop("_yoy", {})
        statement_totals = {key: snap.get(key) for key in STATEMENT_TOTAL_KEYS}
        open_alerts = [row for row in ctx.all("risk_alert", company_id=comp.company_id) if row.status != 2]
        period_alerts = [row for row in open_alerts if row.period == chosen_period]
        shown_alerts = period_alerts or open_alerts
        total_open_alert_count += len(shown_alerts)
        high_risk_alert_count += sum(1 for row in shown_alerts if row.alert_level == 3)
        if can_see_alerts:
            all_open_alerts.extend(finance.alert_view(ctx, row) for row in shown_alerts)

        score_row = ctx.one("risk_score_record", company_id=comp.company_id, period=chosen_period)
        risk_score = {
            "total_score": _to_float(score_row.total_score),
            "risk_level": score_row.risk_level,
        } if score_row else None

        company_entries.append({
            "company_id": comp.company_id,
            "company_code": comp.company_code,
            "short_name": short_name_of(comp),
            "company_name": comp.company_name,
            "stock_code": comp.stock_code,
            "exchange": getattr(comp, "exchange", None),
            "industry_code": comp.industry_code,
            "industry_name": getattr(comp, "industry_name", None) or comp.industry_code,
            "market_segment": getattr(comp, "market_segment", None),
            "is_watchlist": getattr(comp, "is_watchlist", 1),
            "data_provider": getattr(comp, "data_provider", "eastmoney"),
            "period": chosen_period,
            "report_type": pmeta["report_type"],
            "report_date": pmeta["report_date"],
            "disclosure_date": pmeta["disclosure_date"],
            "source_name": pmeta["source_name"],
            "source_url": pmeta["source_url"],
            "statement_totals": statement_totals,
            "metrics": snap,
            "yoy": yoy_map,
            "risk_score": risk_score,
            "risk_level": risk_score["risk_level"] if risk_score else None,
            "risk_score_value": risk_score["total_score"] if risk_score else None,
            "alert_count": len(shown_alerts),
            "active_alert_count": len(shown_alerts),
        })

    all_open_alerts.sort(key=lambda row: (row["alert_level"], row["alert_id"]), reverse=True)

    def _sum(key):
        vals = [c["metrics"][key] for c in company_entries if c["metrics"].get(key) is not None]
        return round(sum(vals), 2) if vals else None

    def _avg(key):
        vals = [c["metrics"][key] for c in company_entries if c["metrics"].get(key) is not None]
        return round(mean(vals), 2) if vals else None

    rankings = {
        "by_rev": _build_ranking(company_entries, "REV", "万元"),
        "by_profit": _build_ranking(company_entries, "NET_PROFIT", "万元"),
        "by_roe": _build_ranking(company_entries, "ROE", "%"),
        "by_gross_margin": _build_ranking(company_entries, "GROSS_MARGIN", "%"),
        "by_ocf": _build_ranking(company_entries, "OCF", "万元"),
    }

    avg_debt_asset_ratio = _avg("DEBT_ASSET_RATIO")
    kpi_summary = {
        "company_count": len(company_entries),
        "reconciled_statement_count": reconciled_statement_count,
        "total_rev": _sum("REV"),
        "total_net_profit": _sum("NET_PROFIT"),
        "total_parent_net_profit": _sum("PARENT_NET_PROFIT"),
        "total_ocf": _sum("OCF"),
        "total_assets": _sum("ASSET_TOTAL"),
        "avg_gross_margin": _avg("GROSS_MARGIN"),
        "avg_net_margin": _avg("NET_MARGIN"),
        "avg_roe": _avg("ROE"),
        "avg_debt_asset_ratio": avg_debt_asset_ratio,
        "avg_debt_ratio": avg_debt_asset_ratio,
        "avg_rev_growth": _avg("REV_GROWTH"),
        "active_alert_count": total_open_alert_count,
        "high_risk_alert_count": high_risk_alert_count,
        "rev_leader": rankings["by_rev"][0] if rankings["by_rev"] else None,
        "profit_leader": rankings["by_profit"][0] if rankings["by_profit"] else None,
        "roe_leader": rankings["by_roe"][0] if rankings["by_roe"] else None,
        "gm_leader": rankings["by_gross_margin"][0] if rankings["by_gross_margin"] else None,
        "ocf_leader": rankings["by_ocf"][0] if rankings["by_ocf"] else None,
    }

    # Build multi-period trends for all companies across matching report_type periods (default FY)
    trend_rt = chosen_rt if chosen_rt in ("FY", "Q3") else "FY"
    trend_periods = [m["period"] for m in all_period_metas if m["report_type"] == trend_rt][-6:]
    if not trend_periods:
        trend_periods = [m["period"] for m in all_period_metas][-6:]

    trend_series = []
    for comp in selected:
        points = []
        for p in trend_periods:
            s = _company_metrics_snapshot(ctx, comp.company_id, p, external=external)
            points.append({
                "period": p,
                "REV": s.get("REV"),
                "NET_PROFIT": s.get("NET_PROFIT"),
                "PARENT_NET_PROFIT": s.get("PARENT_NET_PROFIT"),
                "OCF": s.get("OCF"),
                "GROSS_MARGIN": s.get("GROSS_MARGIN"),
                "NET_MARGIN": s.get("NET_MARGIN"),
                "ROE": s.get("ROE"),
                "DEBT_ASSET_RATIO": s.get("DEBT_ASSET_RATIO"),
                "REV_GROWTH": s.get("REV_GROWTH"),
            })
        trend_series.append({
            "company_id": comp.company_id,
            "company_code": comp.company_code,
            "short_name": short_name_of(comp),
            "stock_code": comp.stock_code,
            "points": points,
        })

    notices = portal.announcements(ctx)
    return {
        "period": chosen_period,
        "report_type": chosen_rt,
        "available_periods": available_periods,
        "all_available_periods": all_period_metas,
        "kpi_summary": kpi_summary,
        "companies": company_entries,
        "rankings": rankings,
        "trends": {"report_type": trend_rt, "periods": trend_periods, "series": trend_series},
        "active_alerts": all_open_alerts,
        "announcements": notices,
        "unread_count": sum(not item["is_read"] for item in notices) if ctx.user else 0,
    }


def comparisons(
    ctx,
    *,
    company_ids: str | None = None,
    periods: str | None = None,
    ind_codes: str | None = None,
    stmt_type: str | None = None,
):
    selected = _select_companies(ctx, company_ids)
    external = not ctx.user or ctx.role == "ir"

    # Determine periods
    if periods:
        period_list = [p.strip() for p in periods.split(",") if p.strip()]
        require(
            1 <= len(period_list) <= 12 and all(re.fullmatch(r"\d{4}-(0[1-9]|1[0-2])", p) for p in period_list),
            "periods 须为逗号分隔的 YYYY-MM，最多 12 期",
        )
        period_list = sorted(dict.fromkeys(period_list))
    else:
        all_p = set()
        for comp in selected:
            for m in _company_periods(ctx, comp.company_id):
                if m["report_type"] == "FY":
                    all_p.add(m["period"])
        if not all_p:
            for comp in selected:
                for m in _company_periods(ctx, comp.company_id):
                    all_p.add(m["period"])
        period_list = sorted(all_p)[-6:]

    latest_period = period_list[-1] if period_list else now().strftime("%Y-%m")

    # Determine indicators
    all_defs = [
        d for d in finance.definitions(ctx)
        if not external or d.is_external_visible
    ]
    def_by_code = {d.ind_code: d for d in all_defs}
    if ind_codes:
        requested = [c.strip().upper() for c in ind_codes.split(",") if c.strip()]
        picked_defs = [def_by_code[c] for c in requested if c in def_by_code]
    else:
        picked_defs = [def_by_code[c] for c in DEFAULT_COMPARISON_INDICATORS if c in def_by_code]
        if not picked_defs:
            picked_defs = all_defs

    # Compute indicators per (company_id, period)
    computed_cache: dict[tuple[int, str], dict[str, dict]] = {}
    for comp in selected:
        for p in period_list:
            res = finance.indicators(ctx, comp.company_id, p, external=external)
            computed_cache[(comp.company_id, p)] = {item["ind_code"]: item for item in res.get("items", [])}

    # Build indicator_matrix for latest_period
    indicator_matrix = []
    for d in picked_defs:
        code = d.ind_code
        raw_vals = []
        per_comp = {}
        for comp in selected:
            item = computed_cache.get((comp.company_id, latest_period), {}).get(code, {})
            val = _to_float(item.get("value"))
            yoy = _to_float(item.get("compare_yoy"))
            if val is not None:
                raw_vals.append((comp.company_id, val))
            per_comp[str(comp.company_id)] = {
                "company_id": comp.company_id,
                "company_code": comp.company_code,
                "short_name": short_name_of(comp),
                "value": val,
                "compare_yoy": yoy,
                "rank": None,
            }
        # Rank descending (except DEBT_ASSET_RATIO where lower is safer, still mark numeric rank descending or keep value)
        sorted_vals = sorted(raw_vals, key=lambda pair: pair[1], reverse=True)
        for idx, (cid, _) in enumerate(sorted_vals, 1):
            per_comp[str(cid)]["rank"] = idx

        pool_avg = round(mean(v for _, v in raw_vals), 2) if raw_vals else None
        indicator_matrix.append({
            "ind_code": code,
            "ind_name": d.ind_name,
            "ind_category": d.ind_category,
            "unit": d.unit,
            "pool_avg": pool_avg,
            "values": [per_comp[str(comp.company_id)] for comp in selected],
            "by_company": per_comp,
        })

    # Build trend_series across all selected periods
    trend_series = {}
    for d in picked_defs:
        code = d.ind_code
        series = []
        for comp in selected:
            vals = [
                _to_float(computed_cache.get((comp.company_id, p), {}).get(code, {}).get("value"))
                for p in period_list
            ]
            series.append({
                "company_id": comp.company_id,
                "company_code": comp.company_code,
                "short_name": short_name_of(comp),
                "stock_code": comp.stock_code,
                "values": vals,
            })
        trend_series[code] = {
            "ind_code": code,
            "ind_name": d.ind_name,
            "unit": d.unit,
            "periods": period_list,
            "series": series,
        }

    # Build statement_comparison for latest_period
    stype = statements.statement_type(stmt_type) if stmt_type else 2
    account_meta = {a.account_code: (a.std_code, a.account_name) for a in ctx.all("fin_account")}
    stmt_rows_map: dict[str, dict] = {}
    for comp in selected:
        hdr = ctx.one("fin_statement_header", company_id=comp.company_id, period=latest_period, stmt_type=stype, is_active=1)
        if not hdr:
            continue
        for line in statements.details(ctx, hdr)["lines"]:
            acode = line["account_code"]
            std_code, _ = account_meta.get(acode, (None, line["account_name"]))
            entry = stmt_rows_map.setdefault(acode, {
                "account_code": acode,
                "std_code": std_code,
                "account_name": line["account_name"],
                "line_no": line["line_no"],
                "values": {},
            })
            entry["values"][str(comp.company_id)] = _to_float(line["amount"])

    stmt_rows = sorted(stmt_rows_map.values(), key=lambda r: (r["line_no"], r["account_code"]))
    for r in stmt_rows:
        r.pop("line_no", None)

    return {
        "companies": [
            {
                "company_id": c.company_id,
                "company_code": c.company_code,
                "short_name": short_name_of(c),
                "company_name": c.company_name,
                "stock_code": c.stock_code,
                "industry_code": c.industry_code,
                "industry_name": getattr(c, "industry_name", None) or c.industry_code,
            }
            for c in selected
        ],
        "periods": period_list,
        "latest_period": latest_period,
        "indicator_defs": [
            {
                "ind_code": d.ind_code,
                "ind_name": d.ind_name,
                "ind_category": d.ind_category,
                "unit": d.unit,
                "formula_desc": d.formula_desc,
            }
            for d in picked_defs
        ],
        "indicator_matrix": indicator_matrix,
        "trend_series": trend_series,
        "statement_comparison": {
            "stmt_type": stype,
            "stmt_name": statements.TYPES[stype],
            "period": latest_period,
            "unit": "万元",
            "rows": stmt_rows,
        },
    }


def sync_public_financials(ctx, body):
    """Sync real public statutory financial statements from Eastmoney F10,
    validate CAS reconciliation, activate headers, recompute indicators, and write etl_batch + audit log.
    """
    target_companies = []
    if body.company_ids:
        target_companies = [ctx.company(cid) for cid in dict.fromkeys(body.company_ids)]
    elif body.company_id is not None:
        target_companies = [ctx.company(body.company_id)]
    elif body.stock_code:
        comp = ctx.one("fin_company", stock_code=body.stock_code.strip().upper(), status=1)
        require(comp, f"未找到股票代码为 {body.stock_code} 的已接入上市公司", 404)
        ctx.company(comp.company_id)
        target_companies = [comp]
    else:
        target_companies = ctx.accessible_companies(watchlist_only=True)
        require(target_companies, "当前没有可同步的关注上市公司", 404)

    pub_source = ctx.one("data_source", source_code="DS-PUB-EASTMONEY", is_deleted=0)
    if not pub_source:
        pub_source = ctx.one("data_source", source_type="public_api", is_deleted=0)
    if not pub_source:
        pub_source = ctx.add(
            "data_source",
            source_code="DS-PUB-EASTMONEY",
            source_name="东方财富沪深公开财报接口",
            source_type="public_api",
            company_id=target_companies[0].company_id,
            conn_config={"endpoint": eastmoney.BASE_URL, "provider": "eastmoney"},
            extract_freq="0 2 * * *",
            retry_times=3,
            retry_interval_sec=60,
            field_map={"TOTAL_ASSETS": "ASSET_TOTAL", "OPERATE_INCOME": "REV", "NETPROFIT": "NET_PROFIT"},
            clean_strategy="standard",
            status=1,
            operator_id=ctx.uid,
            is_deleted=0,
            created_at=now(),
            updated_at=now(),
        )

    account_by_std = {
        row.std_code: row for row in ctx.all("fin_account", status=1) if row.std_code
    }
    moment = now()
    batch_no = identifier("BPUB")
    ctx.lock(f"etl:{pub_source.source_id}")

    synced_companies = []
    total_stmts = 0
    success_stmts = 0
    error_stmts = 0
    raw_summary_entries = []

    for comp in target_companies:
        require(comp.stock_code, f"公司 {comp.company_code} 未配置股票代码")
        try:
            records = eastmoney.fetch_company_periods(
                comp.stock_code,
                periods=body.periods,
                use_local_snapshot=body.use_local_snapshot,
            )
        except Exception as exc:
            raise DomainError(400, f"同步 {comp.company_name}({comp.stock_code}) 失败：{exc}") from None

        comp_periods_synced = []
        for rec in records:
            period = rec["period"]
            rdate = rec["report_date"]
            rtype = rec["report_type"]
            ddate = rec.get("disclosure_date")
            sname = rec.get("source_name") or "东方财富公开财报"
            stmts = rec["statements"]

            # Strict CAS reconciliation before writing
            bs = stmts[1]
            inc = stmts[2]
            cf = stmts[3]
            asset = bs.get("ASSET_TOTAL")
            liab = bs.get("LIAB_TOTAL")
            eq = bs.get("EQUITY_TOTAL")
            tp = inc.get("TOTAL_PROFIT")
            tax = inc.get("TAX_EXP", Decimal("0.00"))
            np_val = inc.get("NET_PROFIT")
            if None in (asset, liab, eq, tp, np_val, cf.get("OCF"), cf.get("ICF"), cf.get("FCF_FIN")):
                error_stmts += 3
                total_stmts += 3
                continue
            diff_ale = asset - (liab + eq)
            diff_pnl = (tp - tax) - np_val
            if abs(diff_ale) > Decimal("0.15") or abs(diff_pnl) > Decimal("0.15"):
                error_stmts += 3
                total_stmts += 3
                continue

            total_stmts += 3
            success_stmts += 3
            comp_periods_synced.append(period)
            raw_summary_entries.append({
                "company_code": comp.company_code,
                "stock_code": comp.stock_code,
                "period": period,
                "report_type": rtype,
                "diff_ale": str(diff_ale),
                "diff_pnl": str(diff_pnl),
            })

            # Create batch lazily after first valid record or before inserting headers
            # We create etl_batch after loop and back-link headers if needed, or create upfront
            pass

        synced_companies.append({
            "company_id": comp.company_id,
            "company_code": comp.company_code,
            "short_name": short_name_of(comp),
            "stock_code": comp.stock_code,
            "periods_synced": comp_periods_synced,
            "records": records,
        })

    # Create etl_batch first so headers can link to batch_id
    cutoff = moment.date() + timedelta(days=int(sources.setting(ctx, "archive.retain_days", 365)))
    missing_rate = round(100 * error_stmts / total_stmts, 4) if total_stmts else 0.0
    quality_score = round(100 * success_stmts / total_stmts, 4) if total_stmts else 100.0
    batch = ctx.add(
        "etl_batch",
        batch_no=batch_no,
        source_id=pub_source.source_id,
        trigger_type="manual",
        trigger_user_id=ctx.uid,
        total_rows=total_stmts,
        success_rows=success_stmts,
        error_rows=error_stmts,
        missing_rate=missing_rate,
        quality_score=quality_score,
        is_blocked=0,
        archive_status=1,
        retain_until=cutoff,
        status=2,
        started_at=moment,
        finished_at=now(),
        next_run_at=sources.next_run(pub_source.extract_freq),
        error_msg="",
        created_at=moment,
    )

    stmt_url_keys = {1: "balance_sheet", 2: "income_statement", 3: "cash_flow"}
    for entry in synced_companies:
        cid = entry["company_id"]
        ccode = entry["company_code"]
        records = entry.pop("records")
        for rec in records:
            period = rec["period"]
            if period not in entry["periods_synced"]:
                continue
            rdate = rec["report_date"]
            rtype = rec["report_type"]
            ddate = rec.get("disclosure_date")
            sname = rec.get("source_name") or "东方财富公开财报"
            stmts = rec["statements"]
            new_headers = {}

            for stype in (1, 2, 3):
                # Archive previous active version if exists, create new active version or update in place
                existing_versions = ctx.all("fin_statement_header", company_id=cid, period=period, stmt_type=stype)
                prev_active = next((h for h in existing_versions if h.is_active), None)
                next_ver_num = max((h.version_num for h in existing_versions), default=0) + 1
                next_ver_str = f"V1.{next_ver_num - 1}"
                if prev_active:
                    ctx.change(prev_active, is_active=0, parse_status="archived", revision=prev_active.revision + 1, updated_at=now())
                    for old_line in ctx.all("fin_statement", header_id=prev_active.header_id):
                        ctx.change(old_line, is_active=0, updated_at=now())

                surl = rec.get("source_urls", {}).get(stmt_url_keys[stype])
                fname = f"{ccode}_{period}_{rtype}_{statements.TYPES[stype]}.json"
                hdr = ctx.add(
                    "fin_statement_header",
                    company_id=cid,
                    stmt_type=stype,
                    period=period,
                    version=next_ver_str,
                    version_num=next_ver_num,
                    template_id=1,
                    batch_id=batch.batch_id,
                    source_file_name=fname,
                    currency="CNY",
                    unit="万元",
                    is_reviewed=1,
                    review_note="公开财报接口自动同步并完成会计勾稽校验",
                    reviewer_id=ctx.uid,
                    reviewed_at=now(),
                    is_reconciled=1,
                    parse_status="parsed",
                    is_active=1,
                    revision=1,
                    activated_by=ctx.uid,
                    activated_at=now(),
                    adjust_reason="公开法定财报同步生效",
                    created_by=ctx.uid,
                    created_at=now(),
                    updated_at=now(),
                    report_type=rtype,
                    report_date=rdate,
                    disclosure_date=ddate,
                    accounting_standard="CAS",
                    source_name=sname,
                    source_url=surl,
                )
                new_headers[stype] = hdr.header_id

                line_no = 0
                for std_code in eastmoney.STMT_LINE_ORDER[stype]:
                    if std_code not in stmts[stype] or std_code not in account_by_std:
                        continue
                    line_no += 1
                    acc = account_by_std[std_code]
                    ctx.add(
                        "fin_statement",
                        header_id=hdr.header_id,
                        company_id=cid,
                        stmt_type=stype,
                        period=period,
                        account_id=acc.account_id,
                        account_code=acc.account_code,
                        account_name=acc.account_name,
                        amount=stmts[stype][std_code],
                        currency="CNY",
                        version=next_ver_num,
                        is_active=1,
                        parse_confidence=Decimal("100.00"),
                        review_status=1,
                        line_no=line_no,
                        created_at=now(),
                        updated_at=now(),
                    )

            # Write reconciliation record for BS
            bs = stmts[1]
            diff_ale = bs["ASSET_TOTAL"] - (bs["LIAB_TOTAL"] + bs["EQUITY_TOTAL"])
            ctx.add(
                "fin_reconciliation",
                company_id=cid,
                period=period,
                header_id=new_headers[1],
                recon_run_id=identifier("REC"),
                related_headers={str(k): v for k, v in new_headers.items()},
                rule_code="RC-BS-BALANCE",
                rule_version="V2.0",
                rule_name="资产＝负债＋权益",
                left_value=bs["ASSET_TOTAL"],
                right_value=bs["LIAB_TOTAL"] + bs["EQUITY_TOTAL"],
                diff_value=diff_ale,
                threshold=Decimal("0.15"),
                check_status=1,
                review_note="通过",
                reviewer_id=ctx.uid,
                checked_at=now(),
                created_at=now(),
            )
            # Recompute indicators for this company & period
            finance.run_indicators(ctx, cid, period)

    archive_payload = json.dumps(raw_summary_entries, ensure_ascii=False).encode("utf-8")
    ctx.add(
        "etl_archive_file",
        batch_id=batch.batch_id,
        file_name=f"{batch_no}.json",
        storage_key=f"db://archive/{batch_no}",
        file_hash=sha256(archive_payload).hexdigest(),
        row_count=total_stmts,
        retain_until=cutoff,
        created_at=now(),
    )
    ctx.change(pub_source, last_sync_at=now(), quality_score=quality_score, updated_at=now())
    ctx.audit(
        action_type="sync_public",
        target_id=pub_source.source_id,
        after_val={"batch_no": batch_no, "companies": len(synced_companies), "statements": success_stmts},
    )
    return {
        "batch_id": batch.batch_id,
        "batch_no": batch_no,
        "total_statements": total_stmts,
        "synced_statements": success_stmts,
        "error_statements": error_stmts,
        "quality_score": quality_score,
        "companies": synced_companies,
    }
