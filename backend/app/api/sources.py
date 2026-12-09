from app.api.base import data, ok, router
from app.core.access import access
from app.models.database import as_dict
from app.schemas.common import Envelope, Id, Paging
from app.schemas.sources import ExtractInput, IssueResolution, PublicSyncInput, SourceInput, SourceSchedule
from app.services import companies as company_service
from app.services import sources as service

routes = router(tags=["M2 数据采集与质量"])
Admin = access("admin")
Operator = access("admin", "analyst")
Reader = access("admin", "analyst", "auditor")
BatchReader = access("admin", "analyst", "auditor", "cfo")


@routes.get("/data-sources", response_model=Envelope)
def list_sources(ctx: Reader, company_id: int | None = None, source_type: str | None = None):
    if company_id is not None:
        ctx.company(company_id)
    model = ctx.table("data_source")
    query = ctx.allowed_companies(ctx.query("data_source", is_deleted=0), model.company_id)
    if company_id is not None:
        query = query.where(model.company_id == company_id)
    if source_type:
        query = query.where(model.source_type == source_type)
    return data(ctx, [as_dict(row) for row in ctx.session.scalars(query.order_by(model.source_id))])


@routes.post("/data-sources", response_model=Envelope)
def save_source(ctx: Admin, body: SourceInput):
    return data(ctx, service.save_source(ctx, body))


@routes.post("/data-sources/sync-public", response_model=Envelope)
def sync_public(ctx: Operator, body: PublicSyncInput | None = None):
    return data(ctx, company_service.sync_public_financials(ctx, body or PublicSyncInput()))


@routes.post("/data-sources/{id}/test", response_model=Envelope)
def test_source(ctx: Admin, id: int):
    return data(ctx, service.connection_test(ctx, id))


@routes.post("/data-sources/{id}/extract", response_model=Envelope)
def extract(ctx: Operator, id: int, body: ExtractInput | None = None):
    row = ctx.scoped_get("data_source", id)
    return data(ctx, service.extract(ctx, ctx.settings, row, body.idempotency_key if body else None, ctx.uid))


@routes.put("/data-sources/{id}/schedule", response_model=Envelope)
def schedule(ctx: Admin, id: int, body: SourceSchedule):
    row = ctx.scoped_get("data_source", id)
    ctx.lock(f"etl:{id}")
    return data(ctx, service.set_schedule(ctx, row, body.extract_freq, body.retry_times, body.retry_interval_sec))


@routes.get("/etl-batches", response_model=Envelope)
def batches(ctx: BatchReader, paging: Paging, source_id: int | None = None, company_id: Id | None = None):
    source_ids = service.allowed_source_ids(ctx, source_id, company_id=company_id)
    if not source_ids:
        return data(ctx, paging.result([]))
    model = ctx.table("etl_batch")
    query = ctx.query("etl_batch").where(model.source_id.in_(source_ids))
    source_map = {sid: ctx.get("data_source", sid) for sid in source_ids}
    items = []
    for row in ctx.session.scalars(query.order_by(model.batch_id.desc())):
        src = source_map.get(row.source_id)
        items.append(
            as_dict(row) | {
                "company_id": src.company_id if src else None,
                "source_name": src.source_name if src else None,
            }
        )
    return data(ctx, paging.result(items))


@routes.post("/etl-batches/{id}/validate", response_model=Envelope)
def validate(ctx: Operator, id: int):
    batch, source = service.source_batch(ctx, id)
    return ok(service.validate_batch(ctx, batch, source, rescan=True))


@routes.get("/quality-issues", response_model=Envelope)
def issues(ctx: Reader, batch_id: int | None = None, handle_status: int | None = None):
    if batch_id is not None:
        batch, source = service.source_batch(ctx, batch_id)
        batches = {batch.batch_id: source}
    else:
        sources = {source_id: ctx.get("data_source", source_id) for source_id in service.allowed_source_ids(ctx)}
        batches = {row.batch_id: sources[row.source_id] for row in ctx.all("etl_batch") if row.source_id in sources}
    return ok([service.issue_data(ctx, row, batches[row.batch_id]) for row in ctx.all("etl_quality_issue")
               if row.batch_id in batches and (handle_status is None or row.handle_status == handle_status)])


@routes.post("/quality-issues/{id}/resolve", response_model=Envelope)
def resolve(ctx: Operator, id: int, body: IssueResolution):
    return ok(service.resolve_issue(ctx, id, body))


@routes.get("/archives", response_model=Envelope)
def archives(ctx: Reader, batch_no: str | None = None):
    return data(ctx, service.archive_list(ctx, batch_no))


