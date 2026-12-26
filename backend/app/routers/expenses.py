from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.core.deps import get_current_user
from app.db.session import get_db
from app.models.category import Category
from app.models.expense import Expense
from app.models.user import User
from app.schemas.expense import (
    CategoryOut,
    PersonalExpenseIn,
    PersonalExpenseOut,
    PersonalExpenseUpdate,
)

router = APIRouter(tags=["expenses"])


# ── GET /categories ───────────────────────────────────────────────────────────

@router.get("/categories", response_model=list[CategoryOut])
def list_categories(db: Session = Depends(get_db)):
    return db.query(Category).order_by(Category.id).all()


# ── POST /expenses/personal ───────────────────────────────────────────────────

@router.post(
    "/expenses/personal",
    response_model=PersonalExpenseOut,
    status_code=status.HTTP_201_CREATED,
)
def create_personal_expense(
    body: PersonalExpenseIn,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    if not db.get(Category, body.category_id):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Category not found")

    expense = Expense(
        amount=body.amount,
        remark=body.remark,
        scope="PERSONAL",
        input_source=body.input_source,
        expense_date=body.expense_date or date.today(),
        user_id=current_user.guid,
        household_id=None,
        category_id=body.category_id,
    )
    db.add(expense)
    db.commit()
    db.refresh(expense)
    return expense


# ── GET /expenses/personal ────────────────────────────────────────────────────

@router.get("/expenses/personal", response_model=list[PersonalExpenseOut])
def list_personal_expenses(
    category_id:  int | None  = Query(default=None),
    from_date:    date | None = Query(default=None),
    to_date:      date | None = Query(default=None),
    input_source: str | None  = Query(default=None),
    limit:        int         = Query(default=50, ge=1, le=200),
    offset:       int         = Query(default=0, ge=0),
    current_user: User        = Depends(get_current_user),
    db:           Session     = Depends(get_db),
):
    q = (
        db.query(Expense)
        .filter(Expense.user_id == current_user.guid, Expense.scope == "PERSONAL")
    )
    if category_id  is not None: q = q.filter(Expense.category_id  == category_id)
    if from_date    is not None: q = q.filter(Expense.expense_date >= from_date)
    if to_date      is not None: q = q.filter(Expense.expense_date <= to_date)
    if input_source is not None: q = q.filter(Expense.input_source == input_source.upper())

    return q.order_by(Expense.expense_date.desc(), Expense.id.desc()).offset(offset).limit(limit).all()


# ── GET /expenses/personal/{id} ───────────────────────────────────────────────

@router.get("/expenses/personal/{expense_id}", response_model=PersonalExpenseOut)
def get_personal_expense(
    expense_id:   int,
    current_user: User    = Depends(get_current_user),
    db:           Session = Depends(get_db),
):
    expense = _get_own_expense_or_error(expense_id, current_user, db)
    return expense


# ── PATCH /expenses/personal/{id} ────────────────────────────────────────────

@router.patch("/expenses/personal/{expense_id}", response_model=PersonalExpenseOut)
def update_personal_expense(
    expense_id:   int,
    body:         PersonalExpenseUpdate,
    current_user: User    = Depends(get_current_user),
    db:           Session = Depends(get_db),
):
    expense = _get_own_expense_or_error(expense_id, current_user, db)

    if body.amount       is not None: expense.amount       = body.amount
    if body.remark       is not None: expense.remark       = body.remark
    if body.expense_date is not None: expense.expense_date = body.expense_date
    if body.input_source is not None: expense.input_source = body.input_source
    if body.category_id  is not None:
        if not db.get(Category, body.category_id):
            raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Category not found")
        expense.category_id = body.category_id

    db.commit()
    db.refresh(expense)
    return expense


# ── DELETE /expenses/personal/{id} ───────────────────────────────────────────

@router.delete("/expenses/personal/{expense_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_personal_expense(
    expense_id:   int,
    current_user: User    = Depends(get_current_user),
    db:           Session = Depends(get_db),
):
    expense = _get_own_expense_or_error(expense_id, current_user, db)
    db.delete(expense)
    db.commit()


# ── Private helper ────────────────────────────────────────────────────────────

def _get_own_expense_or_error(expense_id: int, current_user: User, db: Session) -> Expense:
    """
    Return the expense only when it is a PERSONAL expense owned by
    current_user. Anything else — missing, shared, or another user's —
    returns 404 so record existence is never leaked across users.
    """
    expense = db.get(Expense, expense_id)
    if expense is None or expense.scope != "PERSONAL":
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Expense not found")
    if expense.user_id != current_user.guid:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Expense not found")
    return expense
