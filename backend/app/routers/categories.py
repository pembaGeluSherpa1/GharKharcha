from difflib import get_close_matches

from fastapi import APIRouter, Depends
from pydantic import BaseModel
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.db.session import get_db
from app.models.category import Category
from app.schemas.expense import CategoryOut

router = APIRouter(tags=["categories"])


class CategoryMatchRequest(BaseModel):
    keywords: list[str]


@router.get("/categories", response_model=list[CategoryOut])
def list_categories(db: Session = Depends(get_db)):
    return db.query(Category).order_by(Category.id).all()


@router.post("/categories/match")
def match_category(payload: CategoryMatchRequest, db: Session = Depends(get_db)):
    cleaned = [k.strip().lower() for k in payload.keywords if len(k.strip()) >= 2]
    if not cleaned:
        return {"category_id": None, "matched_keyword": None, "match_type": "none"}

    exact = db.execute(
        text("""
            SELECT category_id, keyword
            FROM public.category_keywords
            WHERE LOWER(keyword) = ANY(:keywords)
            ORDER BY LENGTH(keyword) DESC
            LIMIT 1
        """),
        {"keywords": cleaned},
    ).fetchone()

    if exact:
        return {"category_id": exact[0], "matched_keyword": exact[1], "match_type": "exact"}

    rows = db.execute(
        text("""
            SELECT category_id, LOWER(keyword)
            FROM public.category_keywords
            ORDER BY LENGTH(keyword) DESC
        """)
    ).fetchall()

    kw_map: dict[str, int] = {}
    for category_id, keyword in rows:
        kw_map.setdefault(keyword, category_id)

    all_keywords = list(kw_map.keys())

    for token in cleaned:
        if len(token) < 4:
            continue
        hits = get_close_matches(token, all_keywords, n=1, cutoff=0.8)
        if hits:
            matched = hits[0]
            return {
                "category_id": kw_map[matched],
                "matched_keyword": matched,
                "match_type": "fuzzy",
            }

    return {"category_id": None, "matched_keyword": None, "match_type": "none"}