import uuid
from datetime import date, datetime

from sqlalchemy import Date, DateTime, ForeignKey, Numeric, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.session import Base
from app.models.types import UUID
from app.models.expense import ExpensePK  # portable BIGSERIAL id (BigInteger on PG)

VALID_INSIGHT_TYPES = (
    "BUDGET_WARNING",
    "SPENDING_SPIKE",
    "HIGH_SPENDING_CATEGORY",
    "BUDGET_WITHIN_LIMIT",
)


class MLInsight(Base):
    __tablename__ = "ml_insights"

    id:               Mapped[int]   = mapped_column(ExpensePK, primary_key=True, autoincrement=True)
    insight_type:     Mapped[str]   = mapped_column(String(30), nullable=False)
    message:          Mapped[str]   = mapped_column(Text, nullable=False)
    predicted_amount: Mapped[float] = mapped_column(Numeric(12, 2), nullable=False)
    period_start:     Mapped[date]  = mapped_column(Date, nullable=False)
    period_end:       Mapped[date]  = mapped_column(Date, nullable=False)
    model_version:    Mapped[str]   = mapped_column(String(30), nullable=False)
    scope:            Mapped[str]   = mapped_column(String(15), nullable=False)
    user_id:          Mapped[uuid.UUID | None] = mapped_column(
                          UUID(), ForeignKey("users.guid", ondelete="CASCADE"), nullable=True
                      )
    household_id:     Mapped[uuid.UUID | None] = mapped_column(
                          UUID(), ForeignKey("household.guid", ondelete="CASCADE"), nullable=True
                      )
    category_id:      Mapped[int | None] = mapped_column(
                          ForeignKey("category.id"), nullable=True
                      )
    generated_at:     Mapped[datetime] = mapped_column(DateTime, nullable=False, server_default=func.now())

    category: Mapped["Category"] = relationship("Category")  # type: ignore[name-defined]
