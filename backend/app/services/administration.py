import csv
import io
import re
import secrets
import time
from datetime import datetime, timedelta

from sqlalchemy import delete, select, update

from app.core.errors import DomainError, require
from app.core.masking import mask_value
from app.core.security import fingerprint, identifier, issue_token, now, password_hash, password_valid
from app.models.database import as_dict, encode


DUMMY_HASH = "$2b$10$gyioa.Bn34Cp.T0XWel.Ue9bdHdfKXHSoqRSCb/ZL/eRYApE/RQFi"


def captcha(ctx):
    key = identifier("CAP")
    code = "1024" if ctx.settings.demo_captcha else str(secrets.randbelow(9000) + 1000)
    ctx.save_state("captcha", key, {
        "code": fingerprint(ctx.settings.jwt_secret, key + code),
        "expires": time.time() + ctx.settings.captcha_seconds,
    })
    return {"captcha_id": key, "code_preview": code, "expires_in": ctx.settings.captcha_seconds}


def verify_captcha(ctx, body):
    import hmac

    # A challenge is consumed even when the supplied credentials are invalid.
    from app.models.database import Repository

    with ctx.db.session() as session:
        repo = Repository(ctx.db, session)
        repo.lock(f"captcha:{body.captcha_id}")
        record = repo.state("captcha", body.captcha_id)
        repo.delete_state("captcha", body.captcha_id)
        session.commit()
    require(record and time.time() < record["expires"] and hmac.compare_digest(
        record["code"], fingerprint(ctx.settings.jwt_secret, body.captcha_id + body.captcha_code)
    ), "验证码错误或已过期")


def user_info(ctx, user, private=False):
    role = ctx.get("sys_role", user.role_id)
    dept = ctx.get("org_department", user.dept_id) if user.dept_id else None
    result = {key: getattr(user, key) for key in ("user_id", "username", "real_name", "role_code", "dept_id")}
    result.update(role_name=role.role_name, dept_name=dept.dept_name if dept else None)
    if private:
        result.update({key: getattr(user, key) for key in ("email", "job_title", "status", "last_login_at")})
    else:
        result["permissions"] = as_dict(role)["permissions"]
        result["company_ids"] = sorted(
            scope.company_id for scope in ctx.all("sys_user_scope", user_id=user.user_id, status=1)
            if scope.dept_id is None or scope.dept_id == user.dept_id
        )
    return result


def login(ctx, body):
    verify_captcha(ctx, body)
    ctx.lock(f"user:{body.username.casefold()}")
    user = ctx.one("sys_user", username=body.username, is_deleted=0)
    valid_password = password_valid(body.password, user.password_hash if user else DUMMY_HASH)
    moment = now()
    if user:
        ctx.actor = (user.user_id, user.username)
    ctx.audit(action_type="login")
    require(user and user.status == 1, "账号或密码错误", 401)
    locked_until = user.locked_until
    if isinstance(locked_until, str):
        locked_until = datetime.fromisoformat(locked_until)
    require(not locked_until or locked_until <= moment, "账号已锁定，请15分钟后重试", 429)
    if not valid_password:
        failures = (0 if locked_until else user.fail_count) + 1
        ctx.change(user, fail_count=failures, locked_until=moment + timedelta(minutes=15) if failures >= 5 else None)
        ctx.session.commit()
        if failures >= 5:
            raise DomainError(429, "连续5次密码错误，账号已锁定15分钟")
        raise DomainError(401, "账号或密码错误")
    ctx.change(user, fail_count=0, locked_until=None, last_login_at=moment, updated_at=moment)
    token, claims = issue_token(ctx.settings, user)
    ctx.save_state("token", claims["jti"], {"last_seen": claims["iat"], "expires": claims["exp"]})
    return {"access_token": token, "token_type": "bearer", "expires_in": ctx.settings.token_seconds,
            "user": user_info(ctx, user)}


def valid_email(email):
    require(not email or re.fullmatch(r"[^\s@]+@[^\s@]+\.[^\s@]+", email), "邮箱格式不正确")


def create_user(ctx, username, real_name, role_code, password=None, dept_id=None, email=None, job_title=""):
    valid_email(email)
    if dept_id:
        require(ctx.one("org_department", dept_id=dept_id, status=1, is_deleted=0), "部门不存在或已停用")
    role = ctx.one("sys_role", role_code=role_code, status=1)
    require(role, "角色不存在或已停用")
    ctx.lock("users:directory")
    require(not ctx.one("sys_user", username=username), "用户账号已存在", 409)
    require(not email or not ctx.one("sys_user", email=email), "邮箱已被使用", 409)
    # Imported users get an undisclosed temporary password until administratively provisioned.
    hashed = password_hash(password if password is not None else secrets.token_urlsafe(18))
    return ctx.add("sys_user", username=username, real_name=real_name, role_id=role.role_id,
                   role_code=role_code, password_hash=hashed, salt="bcrypt", dept_id=dept_id,
                   email=email, job_title=job_title, created_at=now(), updated_at=now())


def register(ctx, body):
    verify_captcha(ctx, body)
    require(body.password == body.confirm_password, "两次输入的密码不同")
    row = create_user(ctx, body.username, body.real_name or body.username, "analyst", body.password,
                      email=body.email)
    ctx.audit(action_type="register", target_id=row.user_id)
    return {"user_id": row.user_id, "username": row.username, "role_code": row.role_code}


def rotate_token(ctx, row, **values):
    model = ctx.table("sys_user")
    ctx.session.execute(update(model).where(model.user_id == row.user_id).values(
        token_version=model.token_version + 1, **ctx.fields(model, {"updated_at": now(), **values})
    ))


def list_users(ctx, dept_id, keyword):
    model = ctx.table("sys_user")
    query = ctx.query("sys_user", is_deleted=0).order_by(model.user_id)
    if ctx.role != "admin":
        scope = ctx.table("sys_user_scope")
        query = query.where(model.user_id.in_(select(scope.user_id).where(
            scope.company_id.in_(ctx.scopes), scope.status == 1
        )))
    if dept_id is not None:
        query = query.where(model.dept_id == dept_id)
    rows = ctx.session.scalars(query).all()
    if keyword:
        key = keyword.casefold()
        rows = [row for row in rows if key in (row.username + " " + row.real_name + " " + (row.email or "")).casefold()]
    return [user_info(ctx, row, private=True) for row in rows]


def import_users(ctx, rows):
    count = 0
    skipped = []
    ctx.lock("users:directory")
    for item in rows:
        department = ctx.one("org_department", dept_code=item.dept_code, status=1, is_deleted=0)
        try:
            require(department, "部门不存在或已停用")
            with ctx.session.begin_nested():
                create_user(ctx, item.username, item.real_name, item.role_code,
                            dept_id=department.dept_id, job_title=item.job_title)
            count += 1
        except DomainError as error:
            skipped.append({"username": item.username, "reason": error.message})
    return {"created_count": count, "skipped": skipped}


def update_user_role(ctx, identity, body):
    row = ctx.need("sys_user", identity)
    ctx.lock(f"user:{row.username.casefold()}")
    role = ctx.one("sys_role", role_code=body.role_code, status=1)
    require(role, "角色已停用")
    old = user_info(ctx, row)
    ids = old["company_ids"] if body.company_ids is None else sorted(set(body.company_ids))
    for company_id in ids:
        ctx.company(company_id)
    rotate_token(ctx, row, role_code=role.role_code, role_id=role.role_id)
    model = ctx.table("sys_user_scope")
    if body.company_ids is not None:
        ctx.session.execute(delete(model).where(model.user_id == identity))
        for company_id in ids:
            scope = "EXTERNAL" if role.role_code == "ir" else "*"
            ctx.add("sys_user_scope", user_id=identity, company_id=company_id, dept_id=row.dept_id,
                    account_scope=scope, indicator_scope=scope, status=1)
    elif role.role_code == "ir" or old["role_code"] == "ir":
        scope = "EXTERNAL" if role.role_code == "ir" else "*"
        ctx.session.execute(update(model).where(model.user_id == identity).values(
            account_scope=scope, indicator_scope=scope
        ))
    result = {"user_id": identity, "role_code": role.role_code, "company_ids": ids}
    ctx.audit(target_id=identity, before_val={"role_code": old["role_code"], "company_ids": old["company_ids"]},
              after_val=result)
    return result


def add_department(ctx, body):
    parent = ctx.need("org_department", body.parent_id) if body.parent_id else None
    require(not parent or parent.status == 1, "上级部门已停用")
    level = parent.level + 1 if parent else 1
    require(body.level is None or body.level == level, "部门层级与上级部门不匹配")
    return as_dict(ctx.add("org_department", dept_code=body.dept_code, dept_name=body.dept_name,
                           parent_id=body.parent_id, level=level, created_at=now(), updated_at=now()))


def department_status(ctx, identity, status):
    row = ctx.need("org_department", identity)
    if not status:
        require(not ctx.one("sys_user", dept_id=identity, status=1, is_deleted=0), "部门仍有在职用户")
        require(not ctx.one("org_department", parent_id=identity, status=1, is_deleted=0), "部门仍有启用的下级部门")
    return as_dict(ctx.change(row, status=status, updated_at=now()))


def set_role_permissions(ctx, role_code, permissions):
    ctx.lock(f"role:{role_code}")
    row = ctx.one("sys_role", role_code=role_code)
    require(row, "角色不存在", 404)
    before = as_dict(row)["permissions"]
    ctx.change(row, permissions=permissions, updated_at=now())
    model = ctx.table("sys_user")
    ctx.session.execute(update(model).where(model.role_id == row.role_id).values(token_version=model.token_version + 1))
    ctx.audit(before_val={"permissions": before}, after_val={"permissions": permissions}, target_id=row.role_id)
    return as_dict(row)


def save_permission(ctx, body):
    ctx.company(body.company_id)
    if body.source_id is not None:
        source = ctx.scoped_get("data_source", body.source_id)
        require(source.company_id == body.company_id, "数据源与策略上市公司主体不一致")
    if body.dept_id is not None:
        ctx.need("org_department", body.dept_id)
    keys = body.model_dump(exclude={"mask_rule", "access_scope"})
    ctx.lock(f"data-permissions:{body.company_id}")
    row = ctx.one("sys_data_permission", **keys)
    changes = {"mask_rule": body.mask_rule, "access_scope": body.access_scope, "status": 1,
               "updated_by": ctx.uid, "updated_at": now()}
    if row:
        before = as_dict(row)
        ctx.change(row, **changes)
    else:
        before = None
        row = ctx.add("sys_data_permission", **keys, **changes, created_at=now())
    result = as_dict(row)
    ctx.audit(before_val=before, after_val=result, target_id=row.perm_id)
    example = "DEMO1234"
    return {**result, "preview_raw": example, "preview_masked": mask_value(example, body.mask_rule)}


def audit_logs(ctx, operator, module_code, start_at, end_at):
    model = ctx.table("sys_audit_log")
    query = ctx.query("sys_audit_log").order_by(model.log_id.desc())
    if operator:
        query = query.where(model.operator_name.contains(operator, autoescape=True))
    if module_code:
        query = query.where(model.module_code == module_code)
    try:
        start = datetime.fromisoformat(start_at).replace(tzinfo=None) if start_at else None
        end = datetime.fromisoformat(end_at).replace(tzinfo=None) if end_at else None
    except ValueError:
        raise DomainError(400, "审计筛选时间格式应为 ISO 日期或日期时间") from None
    if end and len(end_at) == 10:
        end = end.replace(hour=23, minute=59, second=59, microsecond=999999)
    require(not start or not end or start <= end, "审计筛选开始时间不能晚于结束时间")
    if start:
        query = query.where(model.created_at >= encode(model.__table__.c.created_at, start))
    if end:
        query = query.where(model.created_at <= encode(model.__table__.c.created_at, end))
    rows = []
    for row in ctx.session.scalars(query):
        item = as_dict(row)
        after = item["after_val"]
        company = after.get("company_id") if isinstance(after, dict) else None
        if company is None or company in ctx.scopes:
            rows.append(item)
    return rows


def audit_csv(ctx, rows):
    stream = io.StringIO()
    fields = list(ctx.table("sys_audit_log").__table__.columns.keys())
    writer = csv.DictWriter(stream, fieldnames=fields)
    writer.writeheader()
    for row in ctx.output(rows, scope="export"):
        writer.writerow({key: "'" + text if text[:1] in "=+-@\t\r" and text else text
                         for key, value in row.items() if key in fields
                         for text in [str(value) if value is not None else ""]})
    ctx.audit(action_type="export")
    return {"filename": "audit-logs.csv", "content": stream.getvalue()}

