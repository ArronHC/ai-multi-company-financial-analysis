from pydantic import BaseModel, Field

from .common import Code, Id, Name, Period, Status


class AlertEvaluateInput(BaseModel):
    company_id: Id | None = None
    period: Period


class IndicatorDefinition(BaseModel):
    ind_code: Code
    ind_name: Name
    ind_category: Code
    formula_expr: str = Field(min_length=1, max_length=500)
    formula_desc: str = Field(default="", max_length=2000)
    unit: Code
    is_external_visible: Status = 0


class RuleInput(BaseModel):
    rule_code: Code
    rule_name: Name
    rule_category: Code
    ind_code: Code | None = None
    condition_expr: str = Field(min_length=1, max_length=500)
    alert_level: int = Field(ge=1, le=3)
    owner_id: Id | None = None
    rule_source: str | None = None


class Assignment(BaseModel):
    owner_id: Id
    note: str | None = Field(None, max_length=2000)


class Closure(BaseModel):
    handle_note: str = Field(default="", max_length=2000)

