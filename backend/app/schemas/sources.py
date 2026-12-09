from pydantic import BaseModel, Field

from .common import Code, Id, Name, Period


class SourceSchedule(BaseModel):
    extract_freq: str = Field(max_length=100)
    retry_times: int = Field(ge=0, le=10)
    retry_interval_sec: int = Field(ge=1, le=86400)


class SourceInput(SourceSchedule):
    source_code: Code
    source_name: Name
    source_type: Code
    company_id: Id
    endpoint: str = Field(min_length=1, max_length=2000)
    token: str | None = Field(None, max_length=4096)
    extract_freq: str = ""
    retry_times: int = 3
    retry_interval_sec: int = 60
    field_map: dict[str, str] | None = None
    clean_strategy: str | None = None


class ExtractInput(BaseModel):
    idempotency_key: str | None = Field(None, min_length=1, max_length=150)


class PublicSyncInput(BaseModel):
    company_id: Id | None = None
    company_ids: list[Id] | None = None
    stock_code: str | None = Field(None, max_length=32)
    periods: list[Period] | None = None
    use_local_snapshot: bool = False


class IssueResolution(BaseModel):
    handle_status: int = Field(ge=0, le=2)
    note: str | None = Field(None, max_length=2000)

