from app.api.base import data, router
from app.core.access import OptionalUser, User, access
from app.models.database import as_dict
from app.schemas.common import Code, Envelope, Id, Period, StatusInput
from app.schemas.portal import (
    AnnouncementInput, CompanyCreateInput, CompanyUpdateInput, DictionaryInput, ParameterInput,
)
from app.services import companies as company_service
from app.services import portal as service

routes = router(tags=["M10 门户与多公司总览"])
Admin = access("admin")
Operator = access("admin", "analyst")
CompanyEditor = access("admin", "cfo", "analyst")
Management = access("admin", "cfo")


@routes.get("/companies", response_model=Envelope)
def list_companies(ctx: OptionalUser, industry_code: str | None = None,
                   watchlist_only: bool = False, period: Period | None = None):
    return data(ctx, company_service.list_companies(ctx, industry_code=industry_code,
                                                    watchlist_only=watchlist_only, period=period))


@routes.post("/companies", response_model=Envelope)
def create_company(ctx: CompanyEditor, body: CompanyCreateInput):
    return data(ctx, company_service.create_company(ctx, body))


@routes.put("/companies/{company_id}", response_model=Envelope)
def update_company(ctx: CompanyEditor, company_id: Id, body: CompanyUpdateInput):
    return data(ctx, company_service.update_company(ctx, company_id, body))


@routes.get("/overview", response_model=Envelope)
def overview(ctx: OptionalUser, period: Period | None = None, report_type: str | None = "FY",
             company_ids: str | None = None):
    return data(ctx, company_service.overview(ctx, period=period, report_type=report_type, company_ids=company_ids))


@routes.get("/comparisons", response_model=Envelope)
def comparisons(ctx: OptionalUser, company_ids: str | None = None, periods: str | None = None,
                ind_codes: str | None = None, stmt_type: str | None = None):
    return data(ctx, company_service.comparisons(ctx, company_ids=company_ids, periods=periods,
                                                 ind_codes=ind_codes, stmt_type=stmt_type))


@routes.get("/dashboard", response_model=Envelope)
def dashboard(ctx: OptionalUser, company_id: Id | None = None, period: Period | None = None):
    return data(ctx, service.dashboard(ctx, ctx.company(company_id), period))


@routes.get("/announcements", response_model=Envelope)
def announcements(ctx: OptionalUser):
    return data(ctx, service.announcements(ctx))


@routes.post("/announcements", response_model=Envelope)
def publish(ctx: Management, body: AnnouncementInput):
    return data(ctx, service.publish(ctx, body))


@routes.post("/notifications/read-all", response_model=Envelope)
def read_all(ctx: User):
    return data(ctx, service.read_all(ctx))


@routes.get("/parameters", response_model=Envelope)
def parameters(ctx: access("admin", "cfo", "auditor")):
    return data(ctx, [as_dict(row) for row in ctx.all("sys_param")])


@routes.put("/parameters/{param_code}", response_model=Envelope)
def update_parameter(ctx: Management, param_code: Code, body: ParameterInput):
    return data(ctx, service.update_parameter(ctx, param_code, body))


@routes.get("/dictionaries", response_model=Envelope)
def dictionaries(ctx: User, dict_type: str | None = None, only_active: bool = False):
    result = [as_dict(row) for row in ctx.all("sys_dict_item") if (not only_active or row.status == 1)
              and (dict_type is None or row.dict_type == dict_type)]
    return data(ctx, sorted(result, key=lambda row: (row["dict_type"], row["sort_order"], row["dict_id"])))


@routes.post("/dictionaries", response_model=Envelope)
def save_dictionary(ctx: Admin, body: DictionaryInput):
    return data(ctx, service.save_dictionary(ctx, body))


@routes.put("/dictionaries/{id}/status", response_model=Envelope)
def dictionary_status(ctx: Admin, id: Id, body: StatusInput):
    return data(ctx, service.dictionary_status(ctx, id, body.status))

