from app.api.base import data, router
from app.core.access import User, access
from app.models.database import as_dict
from app.schemas.common import CompanyPeriod, Envelope, Id, Paging, Period
from app.schemas.finance import AlertEvaluateInput, Assignment, Closure, IndicatorDefinition, RuleInput
from app.services import finance as service

routes = router(tags=["M5 指标与 M6 风险"])
IndicatorEditor = access("analyst", "admin")
AnalystCFO = access("analyst", "cfo")
RiskReader = access("cfo", "analyst", "auditor")
CFO = access("cfo")


@routes.get("/indicator-definitions", response_model=Envelope)
def definitions(ctx: User, category: str | None = None):
    return data(ctx, [as_dict(row) for row in service.definitions(ctx, category)
                      if ctx.role != "ir" or row.is_external_visible])


@routes.post("/indicator-definitions", response_model=Envelope)
def save_definition(ctx: IndicatorEditor, body: IndicatorDefinition):
    return data(ctx, service.save_definition(ctx, body))


@routes.get("/indicators", response_model=Envelope)
def indicators(ctx: User, company_id: Id, period: Period, category: str | None = None):
    ctx.company(company_id)
    return data(ctx, service.indicators(ctx, company_id, period, category))


@routes.post("/indicator-runs", response_model=Envelope)
def run_indicators(ctx: AnalystCFO, body: CompanyPeriod):
    return data(ctx, service.run_indicators(ctx, body.company_id, body.period))


@routes.get("/alert-rules", response_model=Envelope)
def rules(ctx: access("cfo", "analyst", "auditor", "admin")):
    return data(ctx, [as_dict(row) for row in ctx.all("risk_alert_rule")])


@routes.post("/alert-rules", response_model=Envelope)
def add_rule(ctx: access("cfo", "admin"), body: RuleInput):
    return data(ctx, service.save_rule(ctx, body))


@routes.post("/alerts/evaluate", response_model=Envelope)
def evaluate(ctx: AnalystCFO, body: AlertEvaluateInput):
    if body.company_id is None:
        return data(ctx, service.evaluate_all_alerts(ctx, body.period))
    return data(ctx, service.evaluate_alerts(ctx, body.company_id, body.period))


@routes.get("/alerts", response_model=Envelope)
def alerts(ctx: RiskReader, paging: Paging, company_id: Id | None = None, status: int | None = None,
           alert_level: int | None = None, period: Period | None = None):
    if company_id is not None:
        ctx.company(company_id)
    model = ctx.table("risk_alert")
    filters = {key: value for key, value in {"company_id": company_id, "status": status,
                                             "alert_level": alert_level, "period": period}.items()
               if value is not None}
    query = ctx.allowed_companies(ctx.query("risk_alert", **filters), model.company_id)
    rows = ctx.session.scalars(query.order_by(model.alert_id.desc())).all()
    return data(ctx, paging.result([service.alert_view(ctx, row) for row in rows]))


@routes.post("/alerts/{id}/assign", response_model=Envelope)
def assign(ctx: CFO, id: Id, body: Assignment):
    return data(ctx, service.transition_alert(ctx, id, action="assign", owner_id=body.owner_id, note=body.note))


@routes.post("/alerts/{id}/close", response_model=Envelope)
def close(ctx: AnalystCFO, id: Id, body: Closure):
    return data(ctx, service.transition_alert(ctx, id, action="close", note=body.handle_note))


@routes.get("/risk-scores", response_model=Envelope)
def risk_scores(ctx: RiskReader, company_id: Id, period: Period):
    ctx.company(company_id)
    return data(ctx, service.risk_scores(ctx, company_id, period))


