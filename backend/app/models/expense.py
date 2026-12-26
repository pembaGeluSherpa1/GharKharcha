import uuid
from datetime import date, datetime

from sqlalchemy import (
    BigInteger, Date, ForeignKey, Integer,
    Numeric, String, Text, func,
)
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.session import Base
from app.models.types import UUID

# SQLite only auto-increments INTEGER PRIMARY KEY (rowid alias);
# PostgreSQL uses BIGSERIAL. Render BIGINT on PG, INTEGER on SQLite.
ExpensePK = BigInteger().with_variant(Integer, "sqlite")


class Expense(Base):
    __tablename__ = "expenses"

    id:           Mapped[int]        = mapped_column(ExpensePK, primary_key=True, autoincrement=True)
    amount:       Mapped[float]      = mapped_column(Numeric(12, 2), nullable=False)
    remark:       Mapped[str | None] = mapped_column(Text, nullable=True)
    scope:        Mapped[str]        = mapped_column(String(15),  nullable=False, default="PERSONAL")
    input_source: Mapped[str]        = mapped_column(String(15),  nullable=False, default="MANUAL")
    expense_date: Mapped[date]       = mapped_column(Date, nullable=False, server_default=func.current_date())
    user_id:      Mapped[uuid.UUID]  = mapped_column(UUID(), ForeignKey("users.guid"), nullable=False)
    household_id: Mapped[uuid.UUID | None] = mapped_column(
                      UUID(), ForeignKey("household.guid", ondelete="CASCADE"), nullable=True
                  )
    category_id:  Mapped[int]        = mapped_column(Integer, ForeignKey("category.id"), nullable=False)
    created_at:   Mapped[datetime]   = mapped_column(nullable=False, server_default=func.now())

    user:     Mapped["User"]     = relationship("User",     foreign_keys=[user_id])      # type: ignore[name-defined]
    category: Mapped["Category"] = relationship("Category", foreign_keys=[category_id])  # type: ignore[name-defined]
