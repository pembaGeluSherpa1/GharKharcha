import uuid
from datetime import datetime

from sqlalchemy import ForeignKey, String, Text, func
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.session import Base
from app.models.types import UUID


class User(Base):
    __tablename__ = "users"

    guid:          Mapped[uuid.UUID]   = mapped_column(UUID(), primary_key=True, default=uuid.uuid4)
    name:          Mapped[str]         = mapped_column(String(120), nullable=False)
    email:         Mapped[str]         = mapped_column(String(255), nullable=False, unique=True)
    password_hash: Mapped[str]         = mapped_column(Text, nullable=False)
    date_created:  Mapped[datetime]    = mapped_column(nullable=False, server_default=func.now())
    address_id:    Mapped[int | None]  = mapped_column(
                       ForeignKey("address.id", ondelete="SET NULL"), nullable=True
                   )

    address: Mapped["Address"] = relationship("Address", lazy="joined")  # type: ignore[name-defined]
