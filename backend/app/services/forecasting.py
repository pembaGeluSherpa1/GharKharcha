"""
Feature 5 — spending prediction & insight generation.

Design:
  * The offline-trained artifact (app/services/ml/data/model.pkl) is loaded
    once and cached per path. Requests never retrain anything.
  * Feature vectors are built to match the artifact's own feature_cols order;
    names we cannot populate from the live schema (household_size uses the
    member count; monthly_income and the spending-profile one-hots are
    unknown at request time) get neutral values so the forest still runs.
  * Cold start (fewer than three historical months) or a missing/broken
    artifact falls back to a deterministic trailing-average / budget-ratio
    baseline instead of raising.
"""

from __future__ import annotations

import math
import pickle
from datetime import date
from functools import lru_cache
from pathlib import Path

from app.core.config import settings

# Version tags recorded on every ml_insights row.
PKL_VERSION     = "rf-pkl-v1"
FALLBACK_VERSION = "rf-fallback-avg-v1"

# Minimum months of history needed to build lag_1..lag_3 features.
MIN_HISTORY_MONTHS = 3

SPIKE_FACTOR = 1.5          # predicted > 1.5 × trailing average → spike
HIGH_CATEGORY_SHARE = 0.40  # category > 40 % of predicted total → dominant


# ── Artifact loading ──────────────────────────────────────────────────────────

@lru_cache(maxsize=4)
def load_artifact(model_path: str):
    """
    Return (model, feature_cols) or None when the artifact is missing or
    incompatible. Never raises — callers treat None as "use fallback".
    """
    path = Path(model_path)
    if not path.is_file():
        return None
    try:
        with path.open("rb") as f:
            payload = pickle.load(f)
    except Exception:
        return None

    if isinstance(payload, dict):
        model        = payload.get("model")
        feature_cols = payload.get("feature_cols")
    else:
        model, feature_cols = payload, None

    if model is None or not hasattr(model, "predict"):
        return None
    if feature_cols is None:
        return None

    return model, list(feature_cols)


def reset_artifact_cache() -> None:
    """Test hook: drop cached artifacts so a new MODEL_PATH is honoured."""
    load_artifact.cache_clear()


def artifact_path() -> str:
    return settings.MODEL_PATH


# ── Monthly aggregation ────────────────────────────────────────────────────────

def aggregate_monthly(rows) -> dict[tuple[int, int], float]:
    """
    rows: iterable of (expense_date: date, amount: float).
    Returns {(year, month): total_amount}.
    """
    totals: dict[tuple[int, int], float] = {}
    for expense_date, amount in rows:
        totals[(expense_date.year, expense_date.month)] = (
            totals.get((expense_date.year, expense_date.month), 0.0) + float(amount)
        )
    return totals


def trailing_average(monthly: dict[tuple[int, int], float]) -> float:
    vals = [v for v in monthly.values() if v > 0]
    return sum(vals) / len(vals) if vals else 0.0


# ── Feature construction (aligned to the artifact) ────────────────────────────

def build_feature_vector(
    monthly: dict[tuple[int, int], float],
    target_month: date,
    household_size: int,
    feature_cols: list[str],
) -> list[float]:
    """
    Produce a row whose column order matches the artifact's feature_cols.

    Source of each feature:
      month                    → target month number
      lag_1 / lag_2 / lag_3    → totals of the three months before the target
      rolling_mean / rolling_std→ stats of that 3-month window
      household_size           → live member count (personal scope → 1)
      monthly_income           → unknown at request time → neutral 0.0
      household_spending_profile_* → unknown → all-zero one-hots
      anything else            → 0.0
    """
    def total_months_back(n: int) -> float:
        y, m = target_month.year, target_month.month
        for _ in range(n):
            m -= 1
            if m == 0:
                m, y = 12, y - 1
        return float(monthly.get((y, m), 0.0))

    lag_1 = total_months_back(1)
    lag_2 = total_months_back(2)
    lag_3 = total_months_back(3)
    window = [lag_3, lag_2, lag_1]
    roll_mean = sum(window) / 3.0
    roll_std  = math.sqrt(sum((v - roll_mean) ** 2 for v in window) / 3.0)

    available = {
        "month":          float(target_month.month),
        "lag_1":          lag_1,
        "lag_2":          lag_2,
        "lag_3":          lag_3,
        "rolling_mean":   roll_mean,
        "rolling_std":    roll_std,
        "household_size": float(household_size),
        "monthly_income": 0.0,
    }

    return [float(available.get(name, 0.0)) for name in feature_cols]


# ── Prediction (artifact with deterministic fallback) ──────────────────────────

def predict_amount(
    monthly: dict[tuple[int, int], float],
    target_month: date,
    household_size: int,
    budget_total: float,
) -> tuple[float, str]:
    """
    Predict next-month total spend.

    Returns (amount, model_version). Uses the cached forest artifact when it
    exists and there is enough history; otherwise falls back to the trailing
    monthly average, or — with no history at all — the budget total.
    """
    artifact = load_artifact(artifact_path())

    if artifact is not None and len(monthly) >= MIN_HISTORY_MONTHS:
        model, feature_cols = artifact
        try:
            row   = build_feature_vector(monthly, target_month, household_size, feature_cols)
            value = float(model.predict([row])[0])
            return max(0.0, value), PKL_VERSION
        except Exception:
            pass  # fall through to baseline

    # ── Deterministic baseline ───────────────────────────────────────────────
    avg = trailing_average(monthly)
    if avg > 0:
        return avg, FALLBACK_VERSION
    # Cold start: no history — assume spending lands on the budget.
    return max(0.0, budget_total), FALLBACK_VERSION


# ── Insight rule mapper ──────────────────────────────────────────────────────

def classify_insight_type(
    predicted: float,
    budget: float | None,
    historical_mean: float,
) -> str:
    if budget is not None and predicted > budget:
        return "BUDGET_WARNING"
    if historical_mean > 0 and predicted > historical_mean * SPIKE_FACTOR:
        return "SPENDING_SPIKE"
    return "BUDGET_WITHIN_LIMIT"


def build_insight_messages(
    *,
    scope: str,
    period_start: date,
    period_end: date,
    predicted_total: float,
    model_version: str,
    category_predictions: dict[int, float],
    category_budgets: dict[int, float],
    overall_budget: float | None,
    historical_mean: float,
) -> list[dict]:
    """
    Build the full insight row payloads (dicts) for one forecast run.
    Caller fills scope-specific owner ids before inserting.
    """
    rows: list[dict] = []

    # ── Overall (category_id = NULL) ─────────────────────────────────────────
    overall_type = classify_insight_type(predicted_total, overall_budget, historical_mean)
    if overall_budget is not None:
        message = (
            f"Predicted spend Rs. {predicted_total:,.0f} against budget Rs. {overall_budget:,.0f}."
        )
    elif historical_mean > 0:
        message = (
            f"Predicted spend Rs. {predicted_total:,.0f}; trailing average Rs. {historical_mean:,.0f}."
        )
    else:
        message = f"Predicted spend Rs. {predicted_total:,.0f} for this period."
    rows.append({
        "insight_type":     overall_type,
        "message":          message,
        "predicted_amount": round(predicted_total, 2),
        "category_id":      None,
        "model_version":    model_version,
    })

    # ── Per category ──────────────────────────────────────────────────────────
    for cat_id, cat_predicted in category_predictions.items():
        cat_budget = category_budgets.get(cat_id)

        if cat_budget is not None:
            cat_type = (
                "BUDGET_WARNING" if cat_predicted > cat_budget else "BUDGET_WITHIN_LIMIT"
            )
            message = (
                f"Category {cat_id}: predicted Rs. {cat_predicted:,.0f} "
                f"against budget Rs. {cat_budget:,.0f}."
            )
        elif (
            predicted_total > 0
            and cat_predicted / predicted_total > HIGH_CATEGORY_SHARE
        ):
            cat_type = "HIGH_SPENDING_CATEGORY"
            share = cat_predicted / predicted_total
            message = (
                f"Category {cat_id} is predicted to dominate spending "
                f"({share:.0%} of Rs. {predicted_total:,.0f})."
            )
        else:
            continue  # nothing notable about this category

        rows.append({
            "insight_type":     cat_type,
            "message":          message,
            "predicted_amount": round(cat_predicted, 2),
            "category_id":      cat_id,
            "model_version":    model_version,
        })

    return rows
