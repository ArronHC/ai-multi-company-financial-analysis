import time
from typing import Annotated

from fastapi import Depends, Request

from app.models.database import Repository, as_dict
from .errors import DomainError, require
from .masking import sanitize
from .security import read_token

ROLES = ("analyst", "cfo", "ir", "auditor", "admin")


class Context(Repository):
    def __init__(self, request, session):
        super().__init__(request.app.state.db, session)
        self.settings = request.app.state.settings
        self.request = request
        self.user = None
        self.actor = None
        self.scopes = {}
        self.policies = []
        self.audit_fields = {}

    def authenticate(self, optional=False):
        header = self.request.headers.get("Authorization")
        if not header and optional:
            return
        if not header or not header.lower().startswith("bearer "):
            raise DomainError(401, "请先登录")
        claims = read_token(self.settings, header[7:].strip())
        user = self.get("sys_user", claims["user_id"])
        if user:
            self.actor = (user.user_id, user.username)
        role = self.one("sys_role", role_code=user.role_code, status=1) if user else None
        require(user and user.status == 1 and not user.is_deleted and role and
                user.token_version == claims["token_version"] and user.role_code == claims["role_code"]
                and user.username == claims["username"], "登录已失效，请重新登录", 401)
        with self.db.session() as heartbeat_session:
            heartbeat = Repository(self.db, heartbeat_session)
            heartbeat.lock(f"token:{claims['jti']}")
            record = heartbeat.state("token", claims["jti"])
            current = int(time.time())
            require(record and current - record["last_seen"] < self.settings.idle_seconds,
                    "会话空闲超时，请重新登录", 401)
            if current > record["last_seen"]:
                heartbeat.save_state("token", claims["jti"], {**record, "last_seen": current})
            heartbeat_session.commit()
        self.user = user
        for scope in self.all("sys_user_scope", user_id=user.user_id, status=1):
            if scope.dept_id is None or scope.dept_id == user.dept_id:
                self.scopes[scope.company_id] = scope
        self.policies = [
            row for row in self.all("sys_data_permission", role_code=user.role_code, status=1)
            if row.dept_id is None or row.dept_id == user.dept_id
        ]

    @property
    def role(self):
        return self.user.role_code if self.user else None

    @property
    def uid(self):
        return self.user.user_id if self.user else None

    def is_public_company(self, row):
        return bool(row and row.status == 1 and (getattr(row, "is_watchlist", 0) or getattr(row, "is_demo", 0)))

    def accessible_companies(self, *, watchlist_only=False):
        rows = sorted(self.all("fin_company", status=1), key=lambda item: item.company_id)
        if self.user:
            rows = [row for row in rows if row.company_id in self.scopes]
        else:
            rows = [row for row in rows if self.is_public_company(row)]
        if watchlist_only:
            rows = [row for row in rows if getattr(row, "is_watchlist", 0)]
        return rows

    def company(self, company_id):
        if company_id is None:
            if self.user:
                company_id = min(self.scopes, default=None)
                require(company_id is not None, "当前用户未分配上市公司范围", 403)
            else:
                public_list = self.accessible_companies()
                require(public_list, "未配置公开上市公司主体", 404)
                company_id = public_list[0].company_id
        if self.user:
            require(company_id in self.scopes, "无权访问该上市公司主体", 403)
        row = self.get("fin_company", company_id)
        require(row and row.status == 1 and (self.user or self.is_public_company(row)),
                "上市公司主体不存在或无公开访问权限", 404 if self.user else 403)
        self.audit_fields.setdefault("company_id", row.company_id)
        return row

    def allowed_companies(self, query, company_column):
        return query.where(company_column.in_(self.scopes))

    def scoped_get(self, name, identity, company_field="company_id"):
        row = self.get(name, identity)
        require(row and not getattr(row, "is_deleted", 0), "记录不存在", 404)
        self.company(getattr(row, company_field))
        return row

    def account_allowed(self, company_id, *keys):
        entry = self.scopes.get(company_id)
        scope = entry.account_scope if entry else "*"
        if not scope or scope == "*":
            return True
        # External scope exposes published headline totals and excludes granular line-item detail.
        if scope.upper() == "EXTERNAL":
            return bool(set(keys) & {"REV", "NET_PROFIT", "PARENT_NET_PROFIT", "ASSET_TOTAL",
                                     "LIAB_TOTAL", "EQUITY_TOTAL", "PARENT_EQUITY", "OCF",
                                     "6001", "6999", "6998", "1999", "2999", "4999", "4900", "7001"})
        return bool(set(keys) & scope.replace(";", ",").split(","))

    def indicator_allowed(self, company_id, definition, external=False):
        entry = self.scopes.get(company_id)
        scope = entry.indicator_scope if entry else "*"
        if (external or self.role == "ir" or scope == "EXTERNAL") and not definition.is_external_visible:
            return False
        return not scope or scope in ("*", "EXTERNAL") or definition.ind_code in scope.split(",")

    def output(self, data, **options):
        external = options.pop("external", False)
        return sanitize(data, self.policies, external=self.role == "ir" or external, **options)

    def audit(self, **fields):
        self.audit_fields.update(fields)

    def need(self, name, identity):
        row = self.get(name, identity)
        require(row and not getattr(row, "is_deleted", 0), "记录不存在", 404)
        return row


def context(request: Request):
    return request.state.context


def authenticated(*roles):
    def authorize(ctx: Annotated[Context, Depends(context)]):
        ctx.authenticate()
        require(not roles or ctx.role in roles, "当前角色无权执行该操作", 403)
        permissions = as_dict(ctx.one("sys_role", role_code=ctx.role))["permissions"] or {}
        route = ctx.request.scope["route"].path
        if isinstance(permissions, dict):
            require(permissions.get(f"{ctx.request.method} {route}", True) is not False,
                    "该角色的操作权限已停用", 403)
        return ctx
    return authorize


def optional_user(ctx: Annotated[Context, Depends(context)]):
    ctx.authenticate(optional=True)
    return ctx


Public = Annotated[Context, Depends(context)]
User = Annotated[Context, Depends(authenticated())]
OptionalUser = Annotated[Context, Depends(optional_user)]


def access(*roles):
    return Annotated[Context, Depends(authenticated(*roles))]


