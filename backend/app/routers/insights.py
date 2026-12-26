import uuid
from datetime import date, timedelta

from fastapi import APIRouter, Depends, HTTPException, Query, status
from sqlalchemy import func
from sqlalchemy.orm import Session

from app.core.deps import get_current_user
from app.db.session import get_db
from app.models.budget import Budget
from app.models.category import Category
from app.models.expense import Expense
from app.models.household import Household, HouseholdMember
from app.models.ml_insight import MLInsight
from app.models.user import User
from app.routers.households import _get_membership_or_404
from app.schemas.insight import ForecastRequest, ForecastResult, InsightOut
from app.services import forecasting

router = APIRouter(tags=["insights"])


# ── Shared internals ──────────────────────────────────────────────────────────

def _last_day(first: date) -> date:
    if first.month == 12:
        return first.replace(day=31)
    return first.replace(month=first.month + 1, day=1) - timedelta(days=1)


def _period_bounds(body: ForecastRequest) -> tuple[date, date]:
    return body.period_start, body.period_end or _last_day(body.period_start)


def _household_expense_rows(db: Session, household_id: uuid.UUID):
    return (
        db.query(Expense.expense_date, Expense.amount)
        .filter(Expense.scope == "SHARED", Expense.household_id == household_id)
        .all()
    )


def _personal_expense_rows(db: Session, user_guid: uuid.UUID):
    return (
        db.query(Expense.expense_date, Expense.amount)
        .filter(Expense.scope == "PERSONAL", Expense.user_id == user_guid)
        .all()
    )


def _category_scoped_rows(db: Session, *, scope: str, user_guid: uuid.UUID | None,
                          household_id: uuid.UUID | None):
    q = (
        db.query(Expense.category_id,
                 Expense.expense_date,
                 Expense.amount)
        .filter(Expense.scope == scope)
    )
    if scope == "PERSONAL":
        q = q.filter(Expense.user_id == user_guid)
    else:
        q = q.filter(Expense.household_id == household_id)
    return q.all()


def _budget_maps(db: Session, *, scope: str, user_guid: uuid.UUID | None,
                 household_id: uuid.UUID | None, month: date) -> tuple[dict[int, float], float]:
    """
    Returns (category_budgets, overall_budget). budgets.category_id is NOT
    NULL in the schema, so the overall budget is the sum of that month's
    category budgets for the owner.
    """
    q = db.query(Budget).filter(Budget.scope == scope, Budget.budget_month == month)
    if scope == "PERSONAL":
        q = q.filter(Budget.user_id == user_guid)
    else:
        q = q.filter(Budget.household_id == household_id)

    rows = q.all()
    category_budgets = {b.category_id: float(b.limit_amount) for b in rows}
    overall = sum(category_budgets.values()) if category_budgets else None
    return category_budgets, overall


def _run_forecast(
    db: Session,
    *,
    scope: str,
    user_guid: uuid.UUID | None,
    household_id: uuid.UUID | None,
    household_size: int,
    period_start: date,
    period_end: date,
) -> ForecastResult:
    target_month = period_start.replace(day=1)

    if scope == "PERSONAL":
        overall_rows = _personal_expense_rows(db, user_guid)
    else:
        overall_rows = _household_expense_rows(db, household_id)

    monthly = forecasting.aggregate_monthly(
        (r.expense_date, r.amount) for r in overall_rows
    )
    cat_budgets, overall_budget = _budget_maps(
        db, scope=scope, user_guid=user_guid, household_id=household_id, month=target_month
    )

    predicted_total, model_version = forecasting.predict_amount(
        monthly, target_month, household_size, overall_budget or 0.0
    )
    historical_mean = forecasting.trailing_average(monthly)

    # Category-wise predictions
    cat_rows = _category_scoped_rows(db, scope=scope, user_guid=user_guid, household_id=household_id)
    cat_monthly: dict[int, dict[tuple[int, int], float]] = {}
    for category_id, expense_date, amount in cat_rows:
        bucket = cat_monthly.setdefault(category_id, {})
        key = (expense_date.year, expense_date.month)
        bucket[key] = bucket.get(key, 0.0) + float(amount)

    category_predictions: dict[int, float] = {}
    for category_id, cat_totals in cat_monthly.items():
        amount, _ver = forecasting.predict_amount(
            cat_totals, target_month, household_size, cat_budgets.get(category_id, 0.0)
        )
        category_predictions[category_id] = amount

    payloads = forecasting.build_insight_messages(
        scope=scope,
        period_start=period_start,
        period_end=period_end,
        predicted_total=predicted_total,
        model_version=model_version,
        category_predictions=category_predictions,
        category_budgets=cat_budgets,
        overall_budget=overall_budget,
        historical_mean=historical_mean,
    )

    insights: list[MLInsight] = []
    for payload in payloads:
        row = MLInsight(
            insight_type=payload["insight_type"],
            message=payload["message"],
            predicted_amount=payload["predicted_amount"],
            period_start=period_start,
            period_end=period_end,
            model_version=payload["model_version"],
            scope=scope,
            user_id=user_guid if scope == "PERSONAL" else None,
            household_id=household_id if scope == "SHARED" else None,
            category_id=payload["category_id"],
        )
        db.add(row)
        insights.append(row)
    db.commit()
    for row in insights:
        db.refresh(row)

    return ForecastResult(
        scope=scope,
        period_start=period_start,
        period_end=period_end,
        model_version=model_version,
        predicted_total=round(predicted_total, 2),
        insights=[InsightOut.model_validate(row) for row in insights],
    )


# ── Personal endpoints ────────────────────────────────────────────────────────

@router.post("/insights/forecast/personal", response_model=ForecastResult,
             status_code=status.HTTP_201_CREATED)
def forecast_personal(
    body: ForecastRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    period_start, period_end = _period_bounds(body)
    return _run_forecast(
        db,
        scope="PERSONAL",
        user_guid=current_user.guid,
        household_id=None,
        household_size=1,
        period_start=period_start,
        period_end=period_end,
    )


@router.get("/insights/personal", response_model=list[InsightOut])
def list_personal_insights(
    from_date: date | None = Query(default=None),
    to_date:   date | None = Query(default=None),
    limit:     int         = Query(default=50, ge=1, le=200),
    offset:    int         = Query(default=0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    q = db.query(MLInsight).filter(
        MLInsight.scope == "PERSONAL",
        MLInsight.user_id == current_user.guid,
    )
    if from_date is not None: q = q.filter(MLInsight.period_start >= from_date)
    if to_date   is not None: q = q.filter(MLInsight.period_end   <= to_date)
    return q.order_by(MLInsight.generated_at.desc()).offset(offset).limit(limit).all()


# ── Shared household endpoints ────────────────────────────────────────────────

def _require_member(household_id: uuid.UUID, current_user: User, db: Session) -> None:
    if not db.get(Household, household_id):
        raise HTTPException(status_code=status.HTTP_404_NOT_FOUND, detail="Household not found")
    _get_membership_or_404(household_id, current_user.guid, db)


@router.post("/households/{household_id}/insights/forecast", response_model=ForecastResult,
             status_code=status.HTTP_201_CREATED)
def forecast_shared(
    household_id: uuid.UUID,
    body: ForecastRequest,
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_member(household_id, current_user, db)

    household_size = (
        db.query(func.count(HouseholdMember.id))
        .filter(HouseholdMember.household_id == household_id)
        .scalar() or 1
    )

    period_start, period_end = _period_bounds(body)
    return _run_forecast(
        db,
        scope="SHARED",
        user_guid=None,
        household_id=household_id,
        household_size=household_size,
        period_start=period_start,
        period_end=period_end,
    )


@router.get("/households/{household_id}/insights", response_model=list[InsightOut])
def list_shared_insights(
    household_id: uuid.UUID,
    from_date: date | None = Query(default=None),
    to_date:   date | None = Query(default=None),
    limit:     int         = Query(default=50, ge=1, le=200),
    offset:    int         = Query(default=0, ge=0),
    current_user: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    _require_member(household_id, current_user, db)

    q = db.query(MLInsight).filter(
        MLInsight.scope == "SHARED",
        MLInsight.household_id == household_id,
    )
    if from_date is not None: q = q.filter(MLInsight.period_start >= from_date)
    if to_date   is not None: q = q.filter(MLInsight.period_end   <= to_date)
    return q.order_by(MLInsight.generated_at.desc()).offset(offset).limit(limit).all()
