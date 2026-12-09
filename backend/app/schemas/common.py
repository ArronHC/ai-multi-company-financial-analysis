from typing import Annotated, Any

from fastapi import Depends, Query
from pydantic import BaseModel, Field, StringConstraints

Period = Annotated[str, StringConstraints(pattern=r"^\d{4}-(0[1-9]|1[0-2])$")]
Name = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=150)]
Code = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=80)]
Status = Annotated[int, Field(ge=0, le=1)]
Id = Annotated[int, Field(gt=0)]


class Envelope(BaseModel):
    code: int = 200
    message: str = "ok"
    data: Any = None


class Page(BaseModel):
    page: int = Field(1, ge=1)
    page_size: int = Field(20, ge=1, le=100)

    def result(self, items):
        start = (self.page - 1) * self.page_size
        return {"items": items[start:start + self.page_size], "total": len(items),
                "page": self.page, "page_size": self.page_size}


def read_page(page: Annotated[int, Query(ge=1)] = 1,
              page_size: Annotated[int, Query(ge=1, le=100)] = 20):
    return Page(page=page, page_size=page_size)


Paging = Annotated[Page, Depends(read_page)]


class StatusInput(BaseModel):
    status: Status


class RevisionInput(BaseModel):
    revision: int = Field(ge=1)


class CompanyPeriod(BaseModel):
    company_id: Id
    period: Period


class ApprovalInput(BaseModel):
    approved: bool

