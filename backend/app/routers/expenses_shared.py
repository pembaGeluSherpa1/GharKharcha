import uuid
from datetime import date

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy.orm import Session

from app.core.deps import get_current_user
from app.db.session import get_db
from app.models.category import Category
from app.models.expense import Expense
from app.models.household import Household
from app.models.user import User
from app.routers.households import _get_membership_or_404
from app.schemas.expense import (
    SharedExpenseIn,
    SharedExpenseOut,
    SharedExpenseUpdate,
)

router = APIRouter(prefix="/households", tags=["expenses"])


# ── Private helpers ────────────────────────────────────────────────────────────

def _require_member(household_id: uuid.UUID, current_user: User, db: Session) -> None:
    """
    Household must exist AND the current user must be a member.
    Both failures return 404 so household existence is never leaked,
    matching the convention used across Feature 2's routes.
    """
    if not db.get(Household, household_id):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Household not found")
    _get_membership_or_404(household_id, current_user.guid, db)


def _get_shared_expense_or_404(
    household_id: uuid.UUID,
    expense_id:  int,
    current_user: User,
    db: Session,
) -> Expense:
    """
    Return the expense only when it is a SHARED expense belonging to the
    given household. Personal expenses are never reachable through these
    routes, and everything unauthorised returns 404.
    """
    _require_member(household_id, current_user, db)

    expense = db.get(Expense, expense_id)
    if expense is None or expense.scope != "SHARED":
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Expense not found")
    if expense.household_id != household_id:
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Expense not found")
    return expense


# ── POST /households/{household_id}/expenses ──────────────────────────────────

@router.post(
    "/{household_id}/expenses",
    response_model=SharedExpenseOut,
    status_code=status.HTTP_201_CREATED,
)
def create_shared_expense(
    household_id:  uuid.UUID,
    body:          SharedExpenseIn,
    current_user:  User = Depends(get_current_user),
    db:            Session = Depends(get_db),
):
    _require_member(household_id, current_user, db)

    if body.household_id != household_id:
        raise HTTPException(
            status_code=status.HTTP_422_UNPROCESSABLE_ENTITY,
            detail="household_id in body must match the route",
        )
    if not db.get(Category, body.category_id):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Category not found")

    expense = Expense(
        amount=body.amount,
        remark=body.remark,
        scope="SHARED",
        input_source=body.input_source,
        expense_date=body.expense_date or date.today(),
        user_id=current_user.guid,
        household_id=household_id,
        category_id=body.category_id,
    )
    db.add(expense)
    db.commit()
    db.refresh(expense)
    return expense


# ── GET /households/{household_id}/expenses ───────────────────────────────────

@router.get("/{household_id}/expenses", response_model=list[SharedExpenseOut])
def list_shared_expenses(
    household_id:  uuid.UUID,
    category_id:   int | None  = Query(default=None),
    from_date:     date | None = Query(default=None),
    to_date:       date | None = Query(default=None),
    input_source:  str | None  = Query(default=None),
    user_id:       uuid.UUID | None = Query(default=None),
    limit:         int         = Query(default=50, ge=1, le=200),
    offset:        int         = Query(default=0, ge=0),
    current_user:  User        = Depends(get_current_user),
    db:            Session     = Depends(get_db),
):
    _require_member(household_id, current_user, db)

    q = (
        db.query(Expense)
        .filter(Expense.scope == "SHARED", Expense.household_id == household_id)
    )
    if category_id  is not None: q = q.filter(Expense.category_id  == category_id)
    if from_date    is not None: q = q.filter(Expense.expense_date >= from_date)
    if to_date      is not None: q = q.filter(Expense.expense_date <= to_date)
    if input_source is not None: q = q.filter(Expense.input_source == input_source.upper())
    if user_id      is not None: q = q.filter(Expense.user_id       == user_id)

    return q.order_by(Expense.expense_date.desc(), Expense.id.desc()).offset(offset).limit(limit).all()


# ── GET /households/{household_id}/expenses/{expense_id} ──────────────────────

@router.get("/{household_id}/expenses/{expense_id}", response_model=SharedExpenseOut)
def get_shared_expense(
    household_id:  uuid.UUID,
    expense_id:    int,
    current_user:  User    = Depends(get_current_user),
    db:            Session = Depends(get_db),
):
    return _get_shared_expense_or_404(household_id, expense_id, current_user, db)


# ── PATCH /households/{household_id}/expenses/{expense_id} ─────────────────────

@router.patch("/{household_id}/expenses/{expense_id}", response_model=SharedExpenseOut)
def update_shared_expense(
    household_id:  uuid.UUID,
    expense_id:    int,
    body:          SharedExpenseUpdate,
    current_user:  User    = Depends(get_current_user),
    db:            Session = Depends(get_db),
):
    expense = _get_shared_expense_or_404(household_id, expense_id, current_user, db)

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


# ── DELETE /households/{household_id}/expenses/{expense_id} ───────────────────

@router.delete(
    "/{household_id}/expenses/{expense_id}",
    status_code=status.HTTP_204_NO_CONTENT,
)
def delete_shared_expense(
    household_id:  uuid.UUID,
    expense_id:     int,
    current_user:   User    = Depends(get_current_user),
    db:             Session = Depends(get_db),
):
    expense = _get_shared_expense_or_404(household_id, expense_id, current_user, db)
    db.delete(expense)
    db.commit()
