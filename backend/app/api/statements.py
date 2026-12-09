import re
from typing import Annotated

from fastapi import File, Form, UploadFile

from app.api.base import data, router
from app.core.access import access
from app.core.errors import require
from app.models.database import as_dict
from app.schemas.common import Envelope, Id, Period, RevisionInput
from app.schemas.statements import Activation, LineCorrection, MappingInput, StatementGroup, StatementReview
from app.services import statements as service

routes = router(tags=["M4 报表解析与版本"])
Analyst = access("analyst")
Operator = access("analyst", "admin")
Reviewer = access("analyst", "cfo")
Reader = access("analyst", "cfo", "auditor", "ir")


@routes.get("/statement-templates", response_model=Envelope)
def templates(ctx: access("analyst", "admin", "cfo")):
    return data(ctx, [as_dict(row) for row in ctx.all("fin_stmt_template")])


@routes.get("/account-mappings", response_model=Envelope)
def mappings(ctx: Operator, template_id: int | None = None):
    return data(ctx, [as_dict(row) for row in ctx.all("fin_account_mapping",
                **({"template_id": template_id} if template_id is not None else {}))])


@routes.post("/account-mappings", response_model=Envelope)
def add_mapping(ctx: Operator, body: MappingInput):
    return data(ctx, service.add_mapping(ctx, body))


@routes.get("/statement-versions", response_model=Envelope)
def versions(ctx: Reader, company_id: Id | None = None, period: Period | None = None, stmt_type: str | None = None):
    model = ctx.table("fin_statement_header")
    query = ctx.allowed_companies(ctx.query("fin_statement_header"), model.company_id)
    if company_id is not None:
        ctx.company(company_id)
        query = query.where(model.company_id == company_id)
    if period is not None:
        query = query.where(model.period == period)
    if stmt_type is not None:
        query = query.where(model.stmt_type == service.statement_type(stmt_type))
    return data(ctx, [as_dict(row) for row in service.sorted_versions(ctx.session.scalars(query))])


@routes.get("/statement-versions/diff", response_model=Envelope)
def diff(ctx: access("analyst", "cfo", "auditor"), left_header_id: Id, right_header_id: Id):
    return data(ctx, service.diff_versions(ctx, left_header_id, right_header_id))


@routes.get("/statement-versions/multi-period", response_model=Envelope)
def multi_period(ctx: access("analyst", "cfo", "ir"), company_id: Id, stmt_type: str, periods: str):
    values = [value.strip() for value in periods.split(",")]
    require(1 <= len(values) <= 36 and len(values) == len(set(values)) and all(
        re.fullmatch(r"\d{4}-(0[1-9]|1[0-2])", value) for value in values), "期间须为互不重复的 YYYY-MM，最多36期")
    return data(ctx, service.multi_period(ctx, company_id, service.statement_type(stmt_type), sorted(values)))


@routes.get("/statement-versions/{header_id}", response_model=Envelope)
def detail(ctx: Reader, header_id: Id):
    row = ctx.scoped_get("fin_statement_header", header_id)
    return data(ctx, service.details(ctx, row))


@routes.post("/statement-versions/precheck", response_model=Envelope)
def precheck(ctx: Analyst, body: StatementGroup):
    ctx.company(body.company_id)
    rows = service.sorted_versions(service.group(ctx, body.company_id, body.period, service.statement_type(body.stmt_type)))
    return data(ctx, {"exists": bool(rows), "existing_versions": [as_dict(row) for row in rows]})


@routes.post("/statement-versions/upload", response_model=Envelope)
def upload(ctx: Analyst, file: Annotated[UploadFile, File()], company_id: Annotated[Id, Form()],
           stmt_type: Annotated[str, Form()], period: Annotated[Period, Form()],
           template_id: Annotated[Id, Form()], confirm_new_version: Annotated[bool, Form()] = False):
    try:
        content = file.file.read(service.MAX_FILE_SIZE + 1)
    finally:
        file.file.close()
    return data(ctx, service.upload(ctx, file.filename or "", content, company_id, period,
                                    service.statement_type(stmt_type), template_id, confirm_new_version))


@routes.put("/statement-versions/{header_id}/lines/{stmt_id}", response_model=Envelope)
def correct(ctx: Analyst, header_id: Id, stmt_id: Id, body: LineCorrection):
    return data(ctx, service.correct_line(ctx, header_id, stmt_id, body))


@routes.post("/statement-versions/{header_id}/reviews", response_model=Envelope)
def review(ctx: Reviewer, header_id: Id, body: StatementReview):
    return data(ctx, service.review(ctx, header_id, body))


@routes.post("/statement-versions/{header_id}/reconcile", response_model=Envelope)
def reconcile(ctx: Analyst, header_id: Id, body: RevisionInput):
    return data(ctx, service.reconcile(ctx, header_id, body.revision))


@routes.post("/statement-versions/{header_id}/activate", response_model=Envelope)
def activate(ctx: Reviewer, header_id: Id, body: Activation):
    return data(ctx, service.activate(ctx, header_id, body))


