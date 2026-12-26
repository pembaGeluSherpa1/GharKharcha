from __future__ import annotations

import datetime
import math
from collections import defaultdict
from typing import Any

from .random_forest import RandomForestRegressor


BUDGET_WARNING         = "BUDGET_WARNING"
SPENDING_SPIKE         = "SPENDING_SPIKE"
HIGH_SPENDING_CATEGORY = "HIGH_SPENDING_CATEGORY"
BUDGET_WITHIN_LIMIT    = "BUDGET_WITHIN_LIMIT"

HIGH_CATEGORY_SHARE = 0.40   
SPIKE_FACTOR        = 1.50   


class ExpenditurePredictor:
    """
    Wraps RandomForestRegressor for monthly expenditure prediction.

    Expected expense row:
        { "expense_date": date, "amount": float, "category_id": int | None }

    Expected budget row:
        { "category_id": int | None, "monthly_amount": float }
        (category_id = None means overall household budget)
    """

    MODEL_VERSION = "rf_v1"

    def __init__(
        self,
        n_estimators=100,
        max_depth=8,
        min_samples_split=2,
        random_state=42,
    ):
        self._model      = RandomForestRegressor(
            n_estimators=n_estimators,
            max_depth=max_depth,
            min_samples_split=min_samples_split,
            random_state=random_state,
        )
        self._is_trained = False

    # ── Feature engineering ───────────────────────────────────────────────────
    # Raw expenses → monthly totals → time-series feature vectors.
    # Features for month t: [year, month, lag1, lag2, lag3, rolling_mean, rolling_std]
    # Target: total spend in month t

    @staticmethod
    def _aggregate(rows: list[dict]) -> dict[tuple[int, int], float]:
        totals: dict[tuple[int, int], float] = defaultdict(float)
        for r in rows:
            d = r["expense_date"]
            if isinstance(d, datetime.datetime):
                d = d.date()
            totals[(d.year, d.month)] += float(r["amount"])
        return dict(totals)

    @staticmethod
    def _build_xy(monthly: dict[tuple[int, int], float]):
        months  = sorted(monthly)
        amounts = [monthly[m] for m in months]

        # Need at least 4 months: 3 lags + 1 target
        if len(months) < 4:
            return [], []

        X, y = [], []
        for i in range(3, len(months)):
            yr, mo  = months[i]
            l1, l2, l3 = amounts[i-1], amounts[i-2], amounts[i-3]
            window  = [l3, l2, l1]
            mean    = sum(window) / 3
            std     = math.sqrt(sum((v - mean) ** 2 for v in window) / 3)
            X.append([yr, mo, l1, l2, l3, mean, std])
            y.append(amounts[i])

        return X, y

    @staticmethod
    def _feature_for(monthly: dict[tuple[int, int], float], target: datetime.date):
        months  = sorted(monthly)
        amounts = [monthly[m] for m in months]

        if len(months) < 3:
            return None

        l1, l2, l3 = amounts[-1], amounts[-2], amounts[-3]
        window = [l3, l2, l1]
        mean   = sum(window) / 3
        std    = math.sqrt(sum((v - mean) ** 2 for v in window) / 3)
        return [target.year, target.month, l1, l2, l3, mean, std]

    # ── Training ──────────────────────────────────────────────────────────────

    def train(self, expense_rows: list[dict[str, Any]]) -> None:
        monthly = self._aggregate(expense_rows)
        X, y    = self._build_xy(monthly)
        if not X:
            return
        self._model.fit(X, y)
        self._is_trained = True

    # ── Prediction ────────────────────────────────────────────────────────────

    def predict_next_month(
        self,
        expense_rows: list[dict[str, Any]],
        target_month: datetime.date,
    ) -> float:
        if not self._is_trained:
            return 0.0
        monthly = self._aggregate(expense_rows)
        fv      = self._feature_for(monthly, target_month)
        if fv is None:
            return 0.0
        result = self._model.predict([fv])
        return max(0.0, float(result[0]))

    # ── Insight generation ────────────────────────────────────────────────────

    def generate_insights(
        self,
        expense_rows: list[dict[str, Any]],
        budget_rows:  list[dict[str, Any]],
        target_month: datetime.date,
    ) -> list[dict[str, Any]]:
        if not self._is_trained:
            return []

        period_start = target_month.replace(day=1)
        period_end   = _last_day(period_start)

        predicted_total = self.predict_next_month(expense_rows, target_month)

        # Per-category predictions using separate single-category predictors
        cat_ids = {r["category_id"] for r in expense_rows if r.get("category_id")}
        cat_preds: dict[int, float] = {}
        for cid in cat_ids:
            p = ExpenditurePredictor(
                n_estimators=self._model.n_estimators,
                max_depth=self._model.max_depth,
                min_samples_split=self._model.min_samples_split,
            )
            cat_rows = [r for r in expense_rows if r.get("category_id") == cid]
            p.train(cat_rows)
            cat_preds[cid] = p.predict_next_month(cat_rows, target_month)

        # Historical baseline
        monthly          = self._aggregate(expense_rows)
        historical_mean  = sum(monthly.values()) / len(monthly) if monthly else 0.0

        budget_map: dict[int | None, float] = {
            b.get("category_id"): float(b["monthly_amount"]) for b in budget_rows
        }

        insights = []

        # Overall budget check
        ob = budget_map.get(None)
        if ob is not None:
            itype = BUDGET_WARNING if predicted_total > ob else BUDGET_WITHIN_LIMIT
            insights.append(_insight(itype, period_start, period_end, self.MODEL_VERSION, None, predicted_total))

        # Spending spike check
        if historical_mean > 0 and predicted_total > historical_mean * SPIKE_FACTOR:
            insights.append(_insight(SPENDING_SPIKE, period_start, period_end, self.MODEL_VERSION, None, predicted_total))

        # Per-category checks
        for cid, cp in cat_preds.items():
            if budget_map.get(cid) and cp > budget_map[cid]:
                insights.append(_insight(BUDGET_WARNING, period_start, period_end, self.MODEL_VERSION, cid, cp))
            if predicted_total > 0 and cp / predicted_total > HIGH_CATEGORY_SHARE:
                insights.append(_insight(HIGH_SPENDING_CATEGORY, period_start, period_end, self.MODEL_VERSION, cid, cp))

        return insights


def _last_day(first: datetime.date) -> datetime.date:
    if first.month == 12:
        return first.replace(day=31)
    return first.replace(month=first.month + 1, day=1) - datetime.timedelta(days=1)


def _insight(itype, ps, pe, mv, cid, amount) -> dict[str, Any]:
    return {
        "insight_type":     itype,
        "period_start":     ps,
        "period_end":       pe,
        "model_version":    mv,
        "category_id":      cid,
        "predicted_amount": round(amount, 2),
    }
