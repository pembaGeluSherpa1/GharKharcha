import uuid
from datetime import datetime

from pydantic import BaseModel, EmailStr, Field, field_validator



class AddressIn(BaseModel):
    city:    str = Field(max_length=100)
    state:   str = Field(max_length=100)
    country: str = Field(default="Nepal", max_length=100)


class AddressOut(AddressIn):
    id: int

    model_config = {"from_attributes": True}



class RegisterIn(BaseModel):
    name:     str      = Field(min_length=1, max_length=120)
    email:    EmailStr
    password: str      = Field(min_length=8, max_length=128)
    address:  AddressIn | None = None

    @field_validator("password")
    @classmethod
    def password_strength(cls, v: str) -> str:
        if not any(c.isupper() for c in v):
            raise ValueError("Password must contain at least one uppercase letter")
        if not any(c.isdigit() for c in v):
            raise ValueError("Password must contain at least one digit")
        return v



class LoginIn(BaseModel):
    email:    EmailStr
    password: str


class TokenOut(BaseModel):
    access_token:  str
    refresh_token: str
    token_type:    str = "bearer"



class UserOut(BaseModel):
    guid:         uuid.UUID
    name:         str
    email:        str
    date_created: datetime
    address:      AddressOut | None = None

    model_config = {"from_attributes": True}


class UpdateProfileIn(BaseModel):
    name:    str | None      = Field(default=None, min_length=1, max_length=120)
    address: AddressIn | None = None
