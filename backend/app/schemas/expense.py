import uuid
from datetime import date, datetime
from typing import Literal

from pydantic import BaseModel, Field, field_validator, model_validator


# ── Category ──────────────────────────────────────────────────────────────────

class CategoryOut(BaseModel):
    id:   int
    type: str

    model_config = {"from_attributes": True}


# ── Expense input ─────────────────────────────────────────────────────────────

class PersonalExpenseIn(BaseModel):
    amount:       float = Field(gt=0, description="Must be greater than 0")
    category_id:  int
    remark:       str | None          = Field(default=None, max_length=500)
    expense_date: date | None         = None
    input_source: Literal["MANUAL", "VOICE", "OCR"] = "MANUAL"

    @model_validator(mode="before")
    @classmethod
    def reject_household_id(cls, values: dict) -> dict:
        if isinstance(values, dict) and values.get("household_id") is not None:
            raise ValueError("household_id must be null for personal expenses")
        return values


class PersonalExpenseUpdate(BaseModel):
    amount:       float | None = Field(default=None, gt=0)
    category_id:  int | None   = None
    remark:       str | None   = Field(default=None, max_length=500)
    expense_date: date | None  = None
    input_source: Literal["MANUAL", "VOICE", "OCR"] | None = None

    @field_validator("amount")
    @classmethod
    def amount_positive(cls, v: float | None) -> float | None:
        if v is not None and v <= 0:
            raise ValueError("amount must be greater than 0")
        return v


# ── Expense output ────────────────────────────────────────────────────────────

class PersonalExpenseOut(BaseModel):
    id:           int
    amount:       float
    remark:       str | None
    scope:        str
    input_source: str
    expense_date: date
    category_id:  int
    category:     CategoryOut
    user_id:      uuid.UUID
    household_id: None          # always null for personal
    created_at:   datetime

    model_config = {"from_attributes": True}


# ── Shared household expense schemas ──────────────────────────────────────────

class UserBrief(BaseModel):
    guid:  uuid.UUID
    name:  str
    email: str

    model_config = {"from_attributes": True}


class SharedExpenseIn(BaseModel):
    household_id:  uuid.UUID
    amount:        float = Field(gt=0, description="Must be greater than 0")
    category_id:   int
    remark:        str | None  = Field(default=None, max_length=500)
    expense_date:  date | None = None
    input_source:  Literal["MANUAL", "VOICE", "OCR"] = "MANUAL"

    @model_validator(mode="before")
    @classmethod
    def enforce_shared_shape(cls, values: dict) -> dict:
        if isinstance(values, dict):
            if values.get("household_id") is None:
                raise ValueError("household_id is required for shared expenses")
            scope = values.get("scope")
            if scope is not None and scope != "SHARED":
                raise ValueError("scope must be SHARED on shared expense routes")
        return values


class SharedExpenseUpdate(BaseModel):
    amount:       float | None = Field(default=None, gt=0)
    category_id:  int | None   = None
    remark:       str | None   = Field(default=None, max_length=500)
    expense_date: date | None  = None
    input_source: Literal["MANUAL", "VOICE", "OCR"] | None = None

    @field_validator("amount")
    @classmethod
    def amount_positive(cls, v: float | None) -> float | None:
        if v is not None and v <= 0:
            raise ValueError("amount must be greater than 0")
        return v

    @model_validator(mode="before")
    @classmethod
    def reject_scope_and_household_changes(cls, values: dict) -> dict:
        if isinstance(values, dict):
            if "scope" in values:
                raise ValueError("scope cannot be changed on shared expense routes")
            if "household_id" in values:
                raise ValueError("household_id cannot be changed after creation")
        return values


class SharedExpenseOut(BaseModel):
    id:           int
    amount:       float
    remark:       str | None
    scope:        str
    input_source: str
    expense_date: date
    category_id:  int
    category:     CategoryOut
    user_id:      uuid.UUID
    user:         UserBrief
    household_id: uuid.UUID   # always set for shared
    created_at:   datetime

    model_config = {"from_attributes": True}
