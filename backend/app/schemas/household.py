import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, Field



class HouseholdIn(BaseModel):
    name: str = Field(min_length=1, max_length=120)


class HouseholdOut(BaseModel):
    guid:         uuid.UUID
    name:         str
    created_by_id: uuid.UUID
    created_at:   datetime

    model_config = {"from_attributes": True}



class MemberOut(BaseModel):
    user_id:     uuid.UUID
    member_role: str
    joined_at:   datetime
    name:        str
    email:       str

    model_config = {"from_attributes": True}


class AddMemberIn(BaseModel):
    user_id:     uuid.UUID
    member_role: Literal["ADMIN", "MEMBER"] = "MEMBER"


class UpdateRoleIn(BaseModel):
    member_role: Literal["ADMIN", "MEMBER"]
