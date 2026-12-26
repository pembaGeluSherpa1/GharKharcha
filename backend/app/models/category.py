from sqlalchemy import ForeignKey, Integer, String, UniqueConstraint
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.session import Base


class Category(Base):
    __tablename__ = "category"

    id:   Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    type: Mapped[str] = mapped_column(String(80), nullable=False, unique=True)

    keywords: Mapped[list["CategoryKeyword"]] = relationship(
        "CategoryKeyword", back_populates="category", cascade="all, delete-orphan"
    )


class CategoryKeyword(Base):
    __tablename__ = "category_keywords"

    id:          Mapped[int] = mapped_column(Integer, primary_key=True, autoincrement=True)
    category_id: Mapped[int] = mapped_column(Integer, ForeignKey("category.id", ondelete="CASCADE"), nullable=False)
    keyword:     Mapped[str] = mapped_column(String(100), nullable=False)
    lang_script: Mapped[str] = mapped_column(String(20),  nullable=False, default="ROMAN")

    __table_args__ = (
        UniqueConstraint("category_id", "keyword", name="uq_category_keyword"),
    )

    category: Mapped["Category"] = relationship("Category", back_populates="keywords")
