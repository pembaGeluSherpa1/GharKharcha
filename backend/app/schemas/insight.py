import uuid
from datetime import date, datetime

from pydantic import BaseModel, Field, model_validator

from app.schemas.expense import CategoryOut


# ── Forecast request ──────────────────────────────────────────────────────────

class ForecastRequest(BaseModel):
    # First day of the month to predict, e.g. 2026-12-01.
    period_start: date
    # Optional explicit end; defaults to the last day of period_start's month.
    period_end:   date | None = None

    @model_validator(mode="after")
    def check_period(self) -> "ForecastRequest":
        if self.period_end is not None and self.period_end < self.period_start:
            raise ValueError("period_end must be greater than or equal to period_start")
        return self


# ── Insight rows ──────────────────────────────────────────────────────────────

class InsightOut(BaseModel):
    id:               int
    insight_type:     str
    message:          str
    predicted_amount: float
    period_start:     date
    period_end:       date
    model_version:    str
    scope:            str
    user_id:          uuid.UUID | None
    household_id:     uuid.UUID | None
    category_id:      int | None
    category:         CategoryOut | None
    generated_at:     datetime

    model_config = {"from_attributes": True}


class ForecastResult(BaseModel):
    scope:            str
    period_start:     date
    period_end:       date
    model_version:    str                       # dominant version used
    predicted_total:  float = Field(ge=0)
    insights:         list[InsightOut]
