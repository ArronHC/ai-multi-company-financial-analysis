from app.api.base import data, router
from app.core.access import User, access
from app.models.database import as_dict
from app.schemas.common import ApprovalInput, CompanyPeriod, Envelope, Id, Period, RevisionInput
from app.schemas.intelligence import (
    Feedback, PeerInput, QuestionInput, ReportInput, ReportReview, ReportTemplate, SessionInput,
)
from app.services import qa, reporting

routes = router(tags=["M7 问答、M8 对标与 M9 报告"])
CFO = access("cfo")
Comparison = access("ir", "cfo", "analyst")
DisclosureReader = access("ir", "cfo", "auditor")
Submitter = access("analyst", "ir")


@routes.get("/qa-sessions", response_model=Envelope)
def sessions(ctx: User):
    model = ctx.table("qa_session")
    query = ctx.allowed_companies(ctx.query("qa_session", user_id=ctx.uid), model.company_id)
    return data(ctx, [qa.session_dict(row) for row in ctx.session.scalars(query.order_by(model.session_id.desc()))])


@routes.post("/qa-sessions", response_model=Envelope)
def create_session(ctx: User, body: SessionInput):
    return data(ctx, qa.create_session(ctx, body))


@routes.get("/qa-sessions/{id}/messages", response_model=Envelope)
def messages(ctx: User, id: Id):
    session = qa.session_view(ctx, id)
    return data(ctx, [qa.message_view(ctx, row) for row in qa.history(ctx, id) if qa.can_view_message(ctx, session, row)],
                company=session.company_id)


@routes.post("/qa-sessions/{id}/messages", response_model=Envelope)
def send_message(ctx: User, id: Id, body: QuestionInput):
    return data(ctx, qa.send(ctx, id, body))


@routes.post("/qa-messages/{msg_id}/feedback", response_model=Envelope)
def feedback(ctx: User, msg_id: Id, body: Feedback):
    return data(ctx, qa.feedback(ctx, msg_id, body))


@routes.get("/peers", response_model=Envelope)
def peers(ctx: access("ir", "cfo", "analyst", "auditor"), industry_code: str | None = None, audit_status: int | None = None):
    filters = {"is_active": 1}
    if industry_code is not None:
        filters["industry_code"] = industry_code
    if audit_status is not None:
        filters["audit_status"] = audit_status
    return data(ctx, [as_dict(row) for row in ctx.all("peer_company", **filters)])


@routes.post("/peers", response_model=Envelope)
def add_peer(ctx: access("ir", "analyst"), body: PeerInput):
    return data(ctx, reporting.save_peer(ctx, body))


@routes.post("/peers/{id}/approve", response_model=Envelope)
def approve_peer(ctx: CFO, id: Id, body: ApprovalInput):
    return data(ctx, reporting.approve_peer(ctx, id, body.approved))


@routes.get("/benchmarks", response_model=Envelope)
def benchmarks(ctx: Comparison, company_id: Id, period: Period, industry_code: str | None = None):
    return data(ctx, reporting.benchmarks(ctx, ctx.company(company_id), period, industry_code))


@routes.get("/disclosure-checks", response_model=Envelope)
def disclosure_checks(ctx: DisclosureReader, company_id: Id, period: Period):
    ctx.company(company_id)
    return data(ctx, reporting.disclosure_checks(ctx, company_id, period))


@routes.post("/disclosure-checks/run", response_model=Envelope)
def run_disclosure(ctx: access("ir", "cfo"), body: CompanyPeriod):
    return data(ctx, reporting.run_disclosure(ctx, ctx.company(body.company_id), body.period))


@routes.get("/report-templates", response_model=Envelope)
def templates(ctx: User):
    return data(ctx, [as_dict(row) for row in ctx.all("report_template", status=1)
                      if ctx.role != "ir" or row.is_external_caliber or row.template_type in ("benchmark", "ir", "overview")])


@routes.post("/report-templates", response_model=Envelope)
def add_template(ctx: access("admin", "cfo", "ir"), body: ReportTemplate):
    return data(ctx, reporting.save_template(ctx, body))


@routes.get("/reports", response_model=Envelope)
def reports(ctx: User, report_type: str | None = None, status: int | None = None):
    model = ctx.table("report_doc")
    filters = {"is_deleted": 0}
    if report_type is not None:
        filters["report_type"] = report_type
    if status is not None:
        filters["status"] = status
    if ctx.role == "ir":
        filters["is_external_caliber"] = 1
    query = ctx.allowed_companies(ctx.query("report_doc", **filters), model.company_id)
    return data(ctx, [reporting.report_view(ctx, row) for row in ctx.session.scalars(query.order_by(model.report_id.desc()))])


@routes.post("/reports/generate", response_model=Envelope)
def generate_report(ctx: access("analyst", "ir", "cfo"), body: ReportInput):
    return data(ctx, reporting.generate_report(ctx, body))


@routes.post("/reports/{id}/submit", response_model=Envelope)
def submit_report(ctx: Submitter, id: Id, body: RevisionInput):
    return data(ctx, reporting.transition_report(ctx, id, "submit", body))


@routes.post("/reports/{id}/approve", response_model=Envelope)
def approve_report(ctx: CFO, id: Id, body: ReportReview):
    return data(ctx, reporting.transition_report(ctx, id, "approve", body))


@routes.post("/reports/{id}/reject", response_model=Envelope)
def reject_report(ctx: CFO, id: Id, body: ReportReview):
    return data(ctx, reporting.transition_report(ctx, id, "reject", body))


@routes.post("/reports/{id}/publish", response_model=Envelope)
def publish_report(ctx: CFO, id: Id, body: RevisionInput):
    return data(ctx, reporting.transition_report(ctx, id, "publish", body))


@routes.get("/reports/{id}/export", response_model=Envelope)
def export_report(ctx: User, id: Id):
    row = reporting.visible_report(ctx, ctx.scoped_get("report_doc", id))
    ctx.audit(action_type="export", target_id=id)
    return data(ctx, {"filename": f"report-{id}-v{row.version}.md", "content": row.content or ""},
                company=row.company_id, external=bool(row.is_external_caliber), scope="export")

