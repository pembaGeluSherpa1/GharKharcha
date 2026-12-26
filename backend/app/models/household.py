import uuid
from datetime import datetime

from sqlalchemy import ForeignKey, Integer, String, UniqueConstraint, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.session import Base
from app.models.types import UUID


class Household(Base):
    __tablename__ = "household"

    guid:          Mapped[uuid.UUID] = mapped_column(UUID(), primary_key=True, default=uuid.uuid4)
    name:          Mapped[str]       = mapped_column(String(120), nullable=False)
    created_by_id: Mapped[uuid.UUID] = mapped_column(UUID(), ForeignKey("users.guid"), nullable=False)
    created_at:    Mapped[datetime]  = mapped_column(nullable=False, server_default=func.now())

    members: Mapped[list["HouseholdMember"]] = relationship(
        "HouseholdMember", back_populates="household", cascade="all, delete-orphan"
    )
    creator: Mapped["User"] = relationship("User", foreign_keys=[created_by_id])  # type: ignore[name-defined]


class HouseholdMember(Base):
    __tablename__ = "household_member"

    id:           Mapped[int]       = mapped_column(Integer, primary_key=True, autoincrement=True)
    household_id: Mapped[uuid.UUID] = mapped_column(UUID(), ForeignKey("household.guid", ondelete="CASCADE"), nullable=False)
    user_id:      Mapped[uuid.UUID] = mapped_column(UUID(), ForeignKey("users.guid",      ondelete="CASCADE"), nullable=False)
    member_role:  Mapped[str]       = mapped_column(String(20), nullable=False, default="MEMBER")
    joined_at:    Mapped[datetime]  = mapped_column(nullable=False, server_default=func.now())

    __table_args__ = (
        UniqueConstraint("household_id", "user_id", name="uq_household_member"),
    )

    household: Mapped["Household"] = relationship("Household", back_populates="members")
    user:      Mapped["User"]      = relationship("User", foreign_keys=[user_id])  # type: ignore[name-defined]
