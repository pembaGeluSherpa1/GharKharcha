# ─────────────────────────────────────────────────────────────
# predictor.py
#
# Bridges the Random Forest model and the rest of the FastAPI app.
#
# Responsibilities
# ----------------
# 1. Build feature vectors from raw expense rows fetched from the DB.
# 2. Train (or retrain) the RandomForestRegressor.
# 3. Predict next-month total expenditure (overall and per category).
# 4. Compare predictions against budgets and return structured
#    ml_insight dicts ready to be inserted into the `ml_insights` table.
#
# Expected expense row format (dict)
# -----------------------------------
#   {
#       "expense_date": datetime.date,
#       "amount":       float,
#       "category_id":  int | None,
#   }
#
# Expected budget row format (dict)
# ----------------------------------
#   {
#       "category_id":    int | None,   # None → overall budget
#       "monthly_amount": float,
#   }
# ─────────────────────────────────────────────────────────────

from __future__ import annotations

import datetime
from collections import defaultdict
from typing import Any

from .random_forest import RandomForestRegressor

# ── Insight type constants (must match the ml_insights.insight_type CHECK) ──
BUDGET_WARNING        = "BUDGET_WARNING"
SPENDING_SPIKE        = "SPENDING_SPIKE"
HIGH_SPENDING_CATEGORY = "HIGH_SPENDING_CATEGORY"
BUDGET_WITHIN_LIMIT   = "BUDGET_WITHIN_LIMIT"

# A category is considered "high spending" when its share of total
# predicted spend exceeds this threshold.
HIGH_CATEGORY_SHARE_THRESHOLD = 0.40   # 40 %

# A spike is flagged when prediction exceeds the historical mean by this factor.
SPIKE_FACTOR = 1.5   # 50 % above historical average


class ExpenditurePredictor:
    """
    Wraps RandomForestRegressor to predict monthly expenditure and
    generate ml_insights for GharKharcha.

    Usage
    -----
    predictor = ExpenditurePredictor()
    predictor.train(expense_rows)
    insights  = predictor.generate_insights(
        expense_rows, budget_rows, target_month=date(2026, 12, 1)
    )
    """

    MODEL_VERSION = "rf_v1"

    def __init__(
        self,
        n_estimators: int      = 100,
        max_depth: int         = 8,
        min_samples_split: int = 2,
        random_state: int      = 42,
    ):
        self._model = RandomForestRegressor(
            n_estimators=n_estimators,
            max_depth=max_depth,
            min_samples_split=min_samples_split,
            random_state=random_state,
        )
        self._is_trained = False

    # ------------------------------------------------------------------
    # Training
    # ------------------------------------------------------------------

    def train(self, expense_rows: list[dict[str, Any]]) -> None:
        """
        Build feature vectors from historical expenses and fit the model.

        Each sample represents one calendar month and contains:
            [year, month, lag_1_total, lag_2_total, lag_3_total,
             rolling_3m_mean, rolling_3m_std]

        Target: total amount spent in that month.
        """
        monthly = self._aggregate_by_month(expense_rows)

        if len(monthly) < 2:
            # Not enough history to train; model stays untrained.
            return

        X, y = self._build_features(monthly)

        if len(X) == 0:
            return

        self._model.fit(X, y)
        self._is_trained = True

    # ------------------------------------------------------------------
    # Prediction
    # ------------------------------------------------------------------

    def predict_next_month(
        self,
        expense_rows: list[dict[str, Any]],
        target_month: datetime.date,
    ) -> float:
        """
        Predict the total expenditure for `target_month`.

        Returns 0.0 if the model has not been trained yet.
        """
        if not self._is_trained:
            return 0.0

        monthly = self._aggregate_by_month(expense_rows)
        feature_vector = self._feature_for_month(monthly, target_month)

        if feature_vector is None:
            return 0.0

        result = self._model.predict([feature_vector])
        return max(0.0, float(result[0]))

    # ------------------------------------------------------------------
    # Insight generation
    # ------------------------------------------------------------------

    def generate_insights(
        self,
        expense_rows: list[dict[str, Any]],
        budget_rows:  list[dict[str, Any]],
        target_month: datetime.date,
    ) -> list[dict[str, Any]]:
        """
        Return a list of insight dicts suitable for inserting into
        `ml_insights`.  Each dict has the keys:

            insight_type, period_start, period_end,
            model_version, category_id, predicted_amount
        """
        if not self._is_trained:
            return []

        period_start = target_month.replace(day=1)
        period_end   = _last_day_of_month(period_start)

        # --- Overall prediction ---
        predicted_total = self.predict_next_month(expense_rows, target_month)

        # --- Per-category predictions ---
        category_ids = {
            r["category_id"]
            for r in expense_rows
            if r.get("category_id") is not None
        }

        category_predictions: dict[int, float] = {}
        for cat_id in category_ids:
            cat_rows = [r for r in expense_rows if r.get("category_id") == cat_id]
            cat_predictor = ExpenditurePredictor(
                n_estimators=self._model.n_estimators,
                max_depth=self._model.max_depth,
                min_samples_split=self._model.min_samples_split,
                random_state=42,
            )
            cat_predictor.train(cat_rows)
            category_predictions[cat_id] = cat_predictor.predict_next_month(
                cat_rows, target_month
            )

        # --- Historical baseline (mean monthly spend) ---
        monthly = self._aggregate_by_month(expense_rows)
        historical_mean = (
            sum(monthly.values()) / len(monthly) if monthly else 0.0
        )

        insights: list[dict[str, Any]] = []

        # Build a quick budget lookup  {category_id | None: amount}
        budget_map: dict[int | None, float] = {
            b.get("category_id"): float(b["monthly_amount"])
            for b in budget_rows
        }

        # 1. Overall budget vs prediction
        overall_budget = budget_map.get(None)
        if overall_budget is not None:
            insight_type = (
                BUDGET_WARNING
                if predicted_total > overall_budget
                else BUDGET_WITHIN_LIMIT
            )
            insights.append(
                _make_insight(
                    insight_type, period_start, period_end,
                    self.MODEL_VERSION, None, predicted_total,
                )
            )

        # 2. Spending spike check
        if historical_mean > 0 and predicted_total > historical_mean * SPIKE_FACTOR:
            insights.append(
                _make_insight(
                    SPENDING_SPIKE, period_start, period_end,
                    self.MODEL_VERSION, None, predicted_total,
                )
            )

        # 3. Per-category checks
        for cat_id, cat_predicted in category_predictions.items():
            # Budget warning per category
            cat_budget = budget_map.get(cat_id)
            if cat_budget is not None and cat_predicted > cat_budget:
                insights.append(
                    _make_insight(
                        BUDGET_WARNING, period_start, period_end,
                        self.MODEL_VERSION, cat_id, cat_predicted,
                    )
                )

            # High-spending category
            if (
                predicted_total > 0
                and cat_predicted / predicted_total > HIGH_CATEGORY_SHARE_THRESHOLD
            ):
                insights.append(
                    _make_insight(
                        HIGH_SPENDING_CATEGORY, period_start, period_end,
                        self.MODEL_VERSION, cat_id, cat_predicted,
                    )
                )

        return insights

    # ------------------------------------------------------------------
    # Private helpers
    # ------------------------------------------------------------------

    @staticmethod
    def _aggregate_by_month(
        expense_rows: list[dict[str, Any]],
    ) -> dict[tuple[int, int], float]:
        """Return {(year, month): total_amount} from expense rows."""
        totals: dict[tuple[int, int], float] = defaultdict(float)
        for row in expense_rows:
            d = row["expense_date"]
            if isinstance(d, datetime.datetime):
                d = d.date()
            totals[(d.year, d.month)] += float(row["amount"])
        return dict(totals)

    @staticmethod
    def _build_features(
        monthly: dict[tuple[int, int], float],
    ) -> tuple[list[list[float]], list[float]]:
        """
        Convert the monthly aggregation into (X, y) for training.

        Features for month t:
            [year, month, lag_1, lag_2, lag_3, rolling_mean_3, rolling_std_3]
        Target:
            total spend in month t
        """
        import math

        sorted_months = sorted(monthly.keys())
        # Need at least 4 months to produce one sample with 3 lags
        if len(sorted_months) < 4:
            return [], []

        amounts = [monthly[m] for m in sorted_months]
        X, y = [], []

        for i in range(3, len(sorted_months)):
            year, month = sorted_months[i]
            lag_1 = amounts[i - 1]
            lag_2 = amounts[i - 2]
            lag_3 = amounts[i - 3]
            window = amounts[i - 3: i]
            rolling_mean = sum(window) / 3
            rolling_std  = math.sqrt(
                sum((v - rolling_mean) ** 2 for v in window) / 3
            )
            X.append([year, month, lag_1, lag_2, lag_3, rolling_mean, rolling_std])
            y.append(amounts[i])

        return X, y

    @staticmethod
    def _feature_for_month(
        monthly: dict[tuple[int, int], float],
        target: datetime.date,
    ) -> list[float] | None:
        """Build the feature vector for the target month (not yet in monthly)."""
        import math

        sorted_months = sorted(monthly.keys())
        if len(sorted_months) < 3:
            return None

        amounts = [monthly[m] for m in sorted_months]
        lag_1   = amounts[-1]
        lag_2   = amounts[-2]
        lag_3   = amounts[-3]
        window  = [lag_3, lag_2, lag_1]
        rolling_mean = sum(window) / 3
        rolling_std  = math.sqrt(
            sum((v - rolling_mean) ** 2 for v in window) / 3
        )
        return [
            target.year, target.month,
            lag_1, lag_2, lag_3,
            rolling_mean, rolling_std,
        ]


# ── Module-level helpers ────────────────────────────────────────────────────

def _last_day_of_month(first_of_month: datetime.date) -> datetime.date:
    """Return the last calendar day of the month given its first day."""
    if first_of_month.month == 12:
        return first_of_month.replace(day=31)
    next_month = first_of_month.replace(month=first_of_month.month + 1, day=1)
    return next_month - datetime.timedelta(days=1)


def _make_insight(
    insight_type: str,
    period_start: datetime.date,
    period_end:   datetime.date,
    model_version: str,
    category_id:  int | None,
    predicted_amount: float,
) -> dict[str, Any]:
    return {
        "insight_type":     insight_type,
        "period_start":     period_start,
        "period_end":       period_end,
        "model_version":    model_version,
        "category_id":      category_id,
        "predicted_amount": round(predicted_amount, 2),
    }
