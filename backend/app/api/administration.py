from app.api.base import data, ok, router
from app.core.access import Public, User, access
from app.models.database import as_dict
from app.schemas.administration import (
    DataPermission, ImportUsers, Login, NewDepartment, NewUser, Registration, ResetPassword,
    Role, RolePermissions, UserRole,
)
from app.schemas.common import Envelope, Paging, StatusInput
from app.services import administration as service

routes = router(tags=["M1 认证、组织与审计"])
Admin = access("admin")
Management = access("admin", "cfo", "auditor")
Audit = access("admin", "auditor")


@routes.get("/auth/captcha", response_model=Envelope)
def captcha(ctx: Public):
    return ok(service.captcha(ctx))


@routes.post("/auth/login", response_model=Envelope)
def login(ctx: Public, body: Login):
    result = service.login(ctx, body)
    result["user"] = ctx.output(result["user"])
    return ok(result)


@routes.post("/auth/register", response_model=Envelope)
def register(ctx: Public, body: Registration):
    return data(ctx, service.register(ctx, body))


@routes.post("/auth/logout", response_model=Envelope)
def logout(ctx: User):
    ctx.lock(f"user:{ctx.user.username.casefold()}")
    service.rotate_token(ctx, ctx.user)
    ctx.audit(action_type="logout", target_id=ctx.uid)
    return ok()


@routes.post("/auth/reset-password", response_model=Envelope)
def reset_password(ctx: Public, body: ResetPassword):
    service.valid_email(body.email)
    return ok({"sent": True, "note": "演示请求已受理。请联系系统管理员处理密码恢复。"})


@routes.get("/auth/me", response_model=Envelope)
def me(ctx: User):
    return data(ctx, service.user_info(ctx, ctx.user))


@routes.get("/users", response_model=Envelope)
def users(ctx: Management, paging: Paging, dept_id: int | None = None, keyword: str | None = None):
    return data(ctx, paging.result(service.list_users(ctx, dept_id, keyword)))


@routes.post("/users", response_model=Envelope)
def add_user(ctx: Admin, body: NewUser):
    row = service.create_user(ctx, **body.model_dump())
    return data(ctx, service.user_info(ctx, row, private=True))


@routes.post("/users/import", response_model=Envelope)
def import_users(ctx: Admin, body: ImportUsers):
    return data(ctx, service.import_users(ctx, body.rows))


@routes.put("/users/{id}/status", response_model=Envelope)
def user_status(ctx: Admin, id: int, body: StatusInput):
    row = ctx.need("sys_user", id)
    ctx.lock(f"user:{row.username.casefold()}")
    service.rotate_token(ctx, row, status=body.status)
    ctx.audit(target_id=id)
    return ok({"user_id": id, "status": body.status})


@routes.put("/users/{id}/role", response_model=Envelope)
def user_role(ctx: Admin, id: int, body: UserRole):
    return data(ctx, service.update_user_role(ctx, id, body))


@routes.get("/departments", response_model=Envelope)
def departments(ctx: User):
    return data(ctx, [as_dict(row) for row in ctx.all("org_department", is_deleted=0)])


@routes.post("/departments", response_model=Envelope)
def add_department(ctx: Admin, body: NewDepartment):
    return data(ctx, service.add_department(ctx, body))


@routes.put("/departments/{id}/status", response_model=Envelope)
def department_status(ctx: Admin, id: int, body: StatusInput):
    return data(ctx, service.department_status(ctx, id, body.status))


@routes.get("/roles", response_model=Envelope)
def roles(ctx: Management):
    return data(ctx, [as_dict(row) for row in ctx.all("sys_role")])


@routes.put("/roles/{role_code}", response_model=Envelope)
def role_permissions(ctx: Admin, role_code: Role, body: RolePermissions):
    return data(ctx, service.set_role_permissions(ctx, role_code, body.permissions))


@routes.get("/data-permissions", response_model=Envelope)
def permissions(ctx: Audit, role_code: Role | None = None):
    query = {"role_code": role_code} if role_code else {}
    return data(ctx, [as_dict(row) for row in ctx.all("sys_data_permission", **query) if row.company_id in ctx.scopes])


@routes.post("/data-permissions", response_model=Envelope)
def add_permission(ctx: Admin, body: DataPermission):
    return data(ctx, service.save_permission(ctx, body))


@routes.get("/audit-logs", response_model=Envelope)
def audit_logs(ctx: Management, paging: Paging, operator: str | None = None,
               module_code: str | None = None, start_at: str | None = None, end_at: str | None = None):
    return data(ctx, paging.result(service.audit_logs(ctx, operator, module_code, start_at, end_at)))


@routes.get("/audit-logs/export", response_model=Envelope)
def export_audit(ctx: Audit, operator: str | None = None, module_code: str | None = None,
                 start_at: str | None = None, end_at: str | None = None):
    return ok(service.audit_csv(ctx, service.audit_logs(ctx, operator, module_code, start_at, end_at)))


