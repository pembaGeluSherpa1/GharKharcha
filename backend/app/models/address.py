from sqlalchemy import Integer, String
from sqlalchemy.orm import Mapped, mapped_column

from app.db.session import Base


class Address(Base):
    __tablename__ = "address"

    id:      Mapped[int] = mapped_column(Integer, primary_key=True)
    city:    Mapped[str] = mapped_column(String(100), nullable=False)
    state:   Mapped[str] = mapped_column(String(100), nullable=False)
    country: Mapped[str] = mapped_column(String(100), nullable=False, default="Nepal")
