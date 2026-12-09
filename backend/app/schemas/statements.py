from decimal import Decimal

from pydantic import BaseModel, Field

from .common import Code, CompanyPeriod, Id, Name, RevisionInput


class MappingInput(BaseModel):
    template_id: Id
    source_account_name: Name
    std_code: Code


class StatementGroup(CompanyPeriod):
    stmt_type: str | int


class LineCorrection(RevisionInput):
    amount: Decimal = Field(max_digits=19, decimal_places=4, allow_inf_nan=False)


class StatementReview(RevisionInput):
    review_note: str = Field(max_length=4000)
    approved: bool


class Activation(RevisionInput):
    adjust_reason: str | None = Field(None, max_length=4000)

