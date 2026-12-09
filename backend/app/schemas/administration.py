from typing import Any, Literal

from pydantic import BaseModel, Field

from .common import Code, Id, Name

Role = Literal["analyst", "cfo", "ir", "auditor", "admin"]


class CaptchaInput(BaseModel):
    captcha_id: Code
    captcha_code: Code


class Login(CaptchaInput):
    username: Code
    password: str = Field(min_length=1, max_length=300)


class Registration(Login):
    email: str | None = None
    real_name: Name | None = None
    confirm_password: str


class ResetPassword(BaseModel):
    email: Name


class NewUser(BaseModel):
    username: Code
    real_name: Name
    email: str | None = None
    role_code: Role
    dept_id: Id
    job_title: str | None = None
    password: str | None = None


class ImportUser(BaseModel):
    username: Code
    real_name: Name
    dept_code: Code
    role_code: Role
    job_title: str = ""


class ImportUsers(BaseModel):
    rows: list[ImportUser] = Field(max_length=500)


class UserRole(BaseModel):
    role_code: Role
    company_ids: list[Id] | None = None


class NewDepartment(BaseModel):
    dept_code: Code
    dept_name: Name
    parent_id: Id | None = None
    level: int | None = Field(None, ge=1)


class RolePermissions(BaseModel):
    permissions: dict[str, Any]


class DataPermission(BaseModel):
    role_code: Role
    company_id: Id
    source_id: Id | None = None
    dept_id: Id | None = None
    field_name: Code
    mask_rule: Literal["keep_last4", "full_mask"]
    access_scope: Literal["read", "export", "all", "*"]

