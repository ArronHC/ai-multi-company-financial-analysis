from datetime import date
from typing import Any, Literal

from pydantic import BaseModel, Field, field_validator

from .common import Code, Id, Name, Status

EXCHANGE_ALIASES = {
    "SSE": "SH",
    "SZSE": "SZ",
    "BSE": "BJ",
}


def _normalize_exchange(value: Any) -> Any:
    if value is None:
        return None
    if isinstance(value, str):
        cleaned = value.strip().upper()
        if not cleaned:
            return None
        return EXCHANGE_ALIASES.get(cleaned, cleaned)
    return value


class AnnouncementInput(BaseModel):
    notice_type: Code
    title: Name
    content: str = Field(min_length=1, max_length=20000)
    target_scope: Literal["all", "dept", "department", "user"]
    target_dept_id: Id | None = None
    target_user_id: Id | None = None
    valid_from: date | None = None
    valid_to: date | None = None


class ParameterInput(BaseModel):
    param_value: str | int | float | dict[str, Any]
    change_reason: str = Field(default="", max_length=2000)


class DictionaryInput(BaseModel):
    dict_id: Id | None = None
    dict_type: Code
    item_code: Code
    item_name: Name
    sort_order: int = Field(default=0, ge=0, le=100000)
    status: Status = 1
    remark: str | None = Field(None, max_length=2000)


class CompanyCreateInput(BaseModel):
    company_code: Code
    company_name: Name
    stock_code: str | None = Field(None, max_length=32)
    exchange: Literal["SH", "SZ", "BJ", "HK", "US"] | None = None
    industry_code: Code
    industry_name: str | None = Field(None, max_length=120)
    market_segment: str | None = Field(None, max_length=60)
    base_currency: str = Field(default="CNY", max_length=16)
    is_watchlist: Status = 1
    data_provider: str = Field(default="eastmoney", max_length=60)
    company_profile: str | None = Field(None, max_length=2000)

    @field_validator("exchange", mode="before")
    @classmethod
    def normalize_exchange(cls, value: Any) -> Any:
        return _normalize_exchange(value)


class CompanyUpdateInput(BaseModel):
    company_name: Name | None = None
    stock_code: str | None = Field(None, max_length=32)
    exchange: Literal["SH", "SZ", "BJ", "HK", "US"] | None = None
    industry_code: Code | None = None
    industry_name: str | None = Field(None, max_length=120)
    market_segment: str | None = Field(None, max_length=60)
    is_watchlist: Status | None = None
    company_profile: str | None = Field(None, max_length=2000)
    status: Status | None = None

    @field_validator("exchange", mode="before")
    @classmethod
    def normalize_exchange(cls, value: Any) -> Any:
        return _normalize_exchange(value)

