from decimal import Decimal
from typing import Any, Literal

from pydantic import BaseModel, Field

from .common import Code, Id, Name, Period, RevisionInput, Status


class SessionInput(BaseModel):
    company_id: Id | None = None
    period: Period
    title: Name | None = None
    scope_type: Literal["single", "multi"] = "single"
    company_ids: list[Id] | None = None


class QuestionInput(BaseModel):
    question_text: str = Field(min_length=1, max_length=4000)
    idempotency_key: str | None = Field(None, min_length=1, max_length=150)
    simulate_offline: bool = False


class Feedback(BaseModel):
    feedback_score: str | int
    feedback_note: str | None = Field(None, max_length=2000)


class PeerInput(BaseModel):
    company_code: Code
    company_name: Name
    industry_code: Code
    fin_summary: dict[str, Any]
    valuation_pe: Decimal | None = Field(None, max_digits=12, decimal_places=4, allow_inf_nan=False)
    valuation_pb: Decimal | None = Field(None, max_digits=12, decimal_places=4, allow_inf_nan=False)
    source: Name


ReportType = Literal["monthly", "special", "ir", "benchmark", "overview"]


class ReportTemplate(BaseModel):
    template_code: Code
    template_name: Name
    template_type: ReportType
    sections_config: list[dict[str, Any]] | dict[str, Any]
    is_external_caliber: Status = 0


class ReportInput(BaseModel):
    company_id: Id | None = None
    period: Period
    report_type: ReportType
    template_id: Id
    title: Name | None = None
    scope_desc: str | None = Field(None, max_length=255)
    scope_type: Literal["single", "multi"] = "single"
    company_ids: list[Id] | None = None


class ReportReview(RevisionInput):
    review_note: str | None = Field(None, max_length=4000)
