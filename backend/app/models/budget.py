import uuid
from datetime import date

from sqlalchemy import Date, ForeignKey, Integer, Numeric, String
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.session import Base
from app.models.types import UUID


class Budget(Base):
    __tablename__ = "budgets"

    id:           Mapped[int]         = mapped_column(Integer, primary_key=True, autoincrement=True)
    limit_amount: Mapped[float]       = mapped_column(Numeric(12, 2), nullable=False)
    budget_month: Mapped[date]        = mapped_column(Date, nullable=False)
    scope:        Mapped[str]         = mapped_column(String(15), nullable=False)
    user_id:      Mapped[uuid.UUID | None] = mapped_column(
                      UUID(), ForeignKey("users.guid", ondelete="CASCADE"), nullable=True
                  )
    household_id: Mapped[uuid.UUID | None] = mapped_column(
                      UUID(), ForeignKey("household.guid", ondelete="CASCADE"), nullable=True
                  )
    category_id:  Mapped[int]         = mapped_column(Integer, ForeignKey("category.id"), nullable=False)

    category: Mapped["Category"] = relationship("Category")  # type: ignore[name-defined]
