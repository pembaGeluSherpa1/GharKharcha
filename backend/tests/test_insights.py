"""
Feature 5 — prediction & insight tests.

The shared conftest provides the engine, schema, and pre-seeded categories.
The default MODEL_PATH points at the real offline artifact, so most tests
exercise the rf-pkl-v1 path; dedicated tests force the fallback by pointing
MODEL_PATH at a missing file and clearing the artifact cache.
"""

import uuid as _uuid
from datetime import date

from fastapi.testclient import TestClient

import app.core.config as cfg
import app.services.forecasting as forecasting

from app.main import app
from tests.conftest import TestingSession
from app.models.budget import Budget
from app.models.category import Category
from app.models.ml_insight import MLInsight

client = TestClient(app)

def _lookup_guid(email: str) -> str:
    """Resolve a registered user's guid via /auth/me."""
    r = client.post("/auth/login", json={"email": email, "password": "Secret123"})
    token = r.json()["access_token"]
    me = client.get("/auth/me", headers={"Authorization": f"Bearer {token}"})
    return me.json()["guid"]


VALID_TYPES = {
    "BUDGET_WARNING",
    "SPENDING_SPIKE",
    "HIGH_SPENDING_CATEGORY",
    "BUDGET_WITHIN_LIMIT",
}


# ── Helpers ───────────────────────────────────────────────────────────────────

def _category_id(type_name: str = "Food") -> int:
    db = TestingSession()
    cid = db.query(Category).filter_by(type=type_name).one().id
    db.close()
    return cid


def _register(email: str) -> dict:
    r = client.post("/auth/register", json={
        "name": "Test User", "email": email, "password": "Secret123"
    })
    assert r.status_code == 201
    return r.json()


def _auth(email: str) -> dict:
    r = client.post("/auth/login", json={"email": email, "password": "Secret123"})
    assert r.status_code == 200
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def _create_household(admin_email: str) -> dict:
    r = client.post("/households", json={"name": "Sharma Ghar"}, headers=_auth(admin_email))
    assert r.status_code == 201
    return r.json()


def _add_member(admin_email: str, household_guid: str, member: dict) -> None:
    r = client.post(
        f"/households/{household_guid}/members",
        json={"user_id": member["guid"]},
        headers=_auth(admin_email),
    )
    assert r.status_code == 201


def _add_personal_expenses(email: str, category_id: int, months_amounts: dict) -> None:
    """months_amounts: {'2025-01-15': 3000.0, ...}"""
    for iso_day, amount in months_amounts.items():
        r = client.post(
            "/expenses/personal",
            json={"amount": amount, "category_id": category_id, "expense_date": iso_day},
            headers=_auth(email),
        )
        assert r.status_code == 201


def _add_shared_expenses(email: str, hh: dict, category_id: int, months_amounts: dict) -> None:
    for iso_day, amount in months_amounts.items():
        payload = {
            "household_id": hh["guid"],
            "amount": amount,
            "category_id": category_id,
            "expense_date": iso_day,
        }
        r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth(email))
        assert r.status_code == 201


def _insert_budget(*, scope: str, category_ids: list[int], month: str,
                   user_guid: str | None, household_guid: str | None,
                   limit_amount: float) -> None:
    db = TestingSession()
    for cid in category_ids:
        db.add(Budget(
            limit_amount=limit_amount,
            budget_month=date.fromisoformat(month),
            scope=scope,
            user_id=_uuid.UUID(user_guid) if user_guid else None,
            household_id=_uuid.UUID(household_guid) if household_guid else None,
            category_id=cid,
        ))
    db.commit()
    db.close()


def _db_rows(**filters) -> list[MLInsight]:
    db = TestingSession()
    q = db.query(MLInsight)
    for attr, value in filters.items():
        q = q.filter(getattr(MLInsight, attr) == value)
    rows = q.all()
    db.close()
    return rows


# ── Personal forecast: artifact path ─────────────────────────────────────────

def test_personal_forecast_persists_overall_and_category_rows():
    food = _category_id("Food")
    util = _category_id("Utilities")

    user = _register("alice@test.com")
    # Three months of history → artifact (rf-pkl-v1) is usable.
    _add_personal_expenses("alice@test.com", food, {
        "2025-01-10": 3000.0, "2025-02-10": 3200.0, "2025-03-10": 2800.0,
    })
    _add_personal_expenses("alice@test.com", util, {
        "2025-01-20": 300.0, "2025-02-20": 320.0, "2025-03-20": 280.0,
    })

    r = client.post(
        "/insights/forecast/personal",
        json={"period_start": "2025-04-01"},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 201
    body = r.json()

    assert body["scope"] == "PERSONAL"
    assert body["model_version"] == "rf-pkl-v1"
    assert body["predicted_total"] >= 0
    assert body["period_start"] == "2025-04-01"
    assert body["period_end"] == "2025-04-30"

    rows = _db_rows(user_id=_uuid.UUID(user["guid"]))
    overall = [row for row in rows if row.category_id is None]
    category_rows = [row for row in rows if row.category_id is not None]

    assert len(overall) == 1
    assert {row.category_id for row in category_rows} >= {food, util}

    for row in rows:
        assert row.insight_type in VALID_TYPES
        assert row.predicted_amount >= 0
        assert row.model_version == "rf-pkl-v1"
        assert row.period_end >= row.period_start
        assert row.household_id is None          # chk_insight_scope_owner
        assert row.scope == "PERSONAL"
        assert row.message


def test_personal_forecast_budget_warning_and_high_spending_category():
    food = _category_id("Food")        # no budget row → high-share candidate
    util = _category_id("Utilities")    # budgeted category

    user = _register("bob@test.com")
    _add_personal_expenses("bob@test.com", food, {
        "2025-01-05": 5000.0, "2025-02-05": 6000.0, "2025-03-05": 7000.0,
    })
    _add_personal_expenses("bob@test.com", util, {
        "2025-01-06": 200.0, "2025-02-06": 200.0, "2025-03-06": 200.0,
    })
    # Tiny Utilities budget → category-level BUDGET_WARNING is guaranteed.
    _insert_budget(scope="PERSONAL", category_ids=[util], month="2025-04-01",
                   user_guid=user["guid"], household_guid=None, limit_amount=50.0)

    r = client.post(
        "/insights/forecast/personal",
        json={"period_start": "2025-04-01"},
        headers=_auth("bob@test.com"),
    )
    assert r.status_code == 201

    rows = _db_rows(user_id=_uuid.UUID(user["guid"]))
    types = {row.insight_type for row in rows}

    assert "BUDGET_WARNING" in types                       # overall or Utilities
    util_warning = [row for row in rows
                    if row.category_id == util and row.insight_type == "BUDGET_WARNING"]
    assert util_warning, "Utilities should exceed its tiny budget"

    # Food dominates predicted total → HIGH_SPENDING_CATEGORY
    food_high = [row for row in rows
                 if row.category_id == food and row.insight_type == "HIGH_SPENDING_CATEGORY"]
    assert food_high


def test_personal_forecast_budget_within_limit():
    food = _category_id("Food")
    user = _register("carol@test.com")
    # Large, flat history keeps predicted ≈ trailing mean, so the spike rule
    # cannot fire and the huge budget forces BUDGET_WITHIN_LIMIT.
    _add_personal_expenses("carol@test.com", food, {
        "2025-01-07": 2_000_000.0,
        "2025-02-07": 2_000_000.0,
        "2025-03-07": 2_000_000.0,
    })
    _insert_budget(scope="PERSONAL", category_ids=[food], month="2025-04-01",
                   user_guid=user["guid"], household_guid=None, limit_amount=50_000_000.0)

    r = client.post(
        "/insights/forecast/personal",
        json={"period_start": "2025-04-01"},
        headers=_auth("carol@test.com"),
    )
    assert r.status_code == 201

    rows = _db_rows(user_id=_uuid.UUID(user["guid"]))
    overall = [row for row in rows if row.category_id is None]
    assert overall[0].insight_type == "BUDGET_WITHIN_LIMIT"


# ── Personal forecast: fallback paths ─────────────────────────────────────────

def test_personal_forecast_cold_start_uses_fallback_without_crashing():
    user = _register("dave@test.com")   # no expenses, no budgets

    r = client.post(
        "/insights/forecast/personal",
        json={"period_start": "2025-04-01"},
        headers=_auth("dave@test.com"),
    )
    assert r.status_code == 201
    body = r.json()

    assert body["model_version"] == "rf-fallback-avg-v1"
    assert body["predicted_total"] >= 0
    assert len(body["insights"]) >= 1

    rows = _db_rows(user_id=_uuid.UUID(user["guid"]))
    assert rows
    for row in rows:
        assert row.model_version == "rf-fallback-avg-v1"


def test_personal_forecast_missing_pkl_falls_back(monkeypatch):
    food = _category_id("Food")
    _register("erin@test.com")
    _add_personal_expenses("erin@test.com", food, {
        "2025-01-08": 2000.0, "2025-02-08": 2500.0, "2025-03-08": 3000.0,
    })

    monkeypatch.setattr(cfg.settings, "MODEL_PATH", "app/services/ml/data/missing.pkl")
    forecasting.reset_artifact_cache()

    try:
        r = client.post(
            "/insights/forecast/personal",
            json={"period_start": "2025-04-01"},
            headers=_auth("erin@test.com"),
        )
        assert r.status_code == 201
        assert r.json()["model_version"] == "rf-fallback-avg-v1"
        # Trailing average of the three seeded months.
        assert abs(r.json()["predicted_total"] - 2500.0) < 1e-6
    finally:
        forecasting.reset_artifact_cache()


def test_personal_forecast_corrupt_pkl_falls_back(monkeypatch, tmp_path):
    bad = tmp_path / "bad.pkl"
    bad.write_bytes(b"not a pickle")

    food = _category_id("Food")
    _register("frank@test.com")
    _add_personal_expenses("frank@test.com", food, {
        "2025-01-09": 1000.0, "2025-02-09": 1000.0, "2025-03-09": 4000.0,
    })

    monkeypatch.setattr(cfg.settings, "MODEL_PATH", str(bad))
    forecasting.reset_artifact_cache()

    try:
        r = client.post(
            "/insights/forecast/personal",
            json={"period_start": "2025-04-01"},
            headers=_auth("frank@test.com"),
        )
        assert r.status_code == 201
        assert r.json()["model_version"] == "rf-fallback-avg-v1"
        assert abs(r.json()["predicted_total"] - 2000.0) < 1e-6
    finally:
        forecasting.reset_artifact_cache()


# ── Shared household forecast ────────────────────────────────────────────────

def test_shared_forecast_persists_rows_with_household_owner():
    food = _category_id("Food")
    admin = _register("admin@test.com")
    member = _register("member@test.com")
    hh = _create_household("admin@test.com")
    _add_member("admin@test.com", hh["guid"], member)

    _add_shared_expenses("admin@test.com", hh, food, {
        "2025-01-11": 4000.0, "2025-02-11": 4100.0, "2025-03-11": 3900.0,
    })

    r = client.post(
        f"/households/{hh['guid']}/insights/forecast",
        json={"period_start": "2025-04-01"},
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 201
    body = r.json()

    assert body["scope"] == "SHARED"
    assert body["model_version"] == "rf-pkl-v1"

    rows = _db_rows(household_id=_uuid.UUID(hh["guid"]))
    assert rows
    overall = [row for row in rows if row.category_id is None]
    assert len(overall) == 1

    for row in rows:
        assert row.insight_type in VALID_TYPES
        assert row.user_id is None               # chk_insight_scope_owner
        assert row.scope == "SHARED"
        assert row.household_id == _uuid.UUID(hh["guid"])
        assert row.predicted_amount >= 0
        assert row.model_version == "rf-pkl-v1"

    # Any member can read the household insight list.
    r2 = client.get(f"/households/{hh['guid']}/insights", headers=_auth("member@test.com"))
    assert r2.status_code == 200
    assert len(r2.json()) >= 1


def test_shared_forecast_budget_mapping():
    food = _category_id("Food")
    admin = _register("gadmin@test.com")
    hh = _create_household("gadmin@test.com")

    _add_shared_expenses("gadmin@test.com", hh, food, {
        "2025-01-12": 8000.0, "2025-02-12": 8200.0, "2025-03-12": 7800.0,
    })
    _insert_budget(scope="SHARED", category_ids=[food], month="2025-04-01",
                   user_guid=None, household_guid=hh["guid"], limit_amount=10.0)

    r = client.post(
        f"/households/{hh['guid']}/insights/forecast",
        json={"period_start": "2025-04-01"},
        headers=_auth("gadmin@test.com"),
    )
    assert r.status_code == 201

    rows = _db_rows(household_id=_uuid.UUID(hh["guid"]))
    types = {row.insight_type for row in rows}
    assert "BUDGET_WARNING" in types


# ── Access control ────────────────────────────────────────────────────────────

def test_personal_insights_never_leak_across_users():
    food = _category_id("Food")
    _register("alice@test.com")
    _register("mallory@test.com")
    _add_personal_expenses("alice@test.com", food, {
        "2025-01-13": 1000.0, "2025-02-13": 1000.0, "2025-03-13": 1000.0,
    })
    client.post(
        "/insights/forecast/personal",
        json={"period_start": "2025-04-01"},
        headers=_auth("alice@test.com"),
    )

    r = client.get("/insights/personal", headers=_auth("mallory@test.com"))
    assert r.status_code == 200
    assert r.json() == []


def test_shared_insights_non_member_returns_404():
    _register("hadmin@test.com")
    _register("stranger@test.com")
    hh = _create_household("hadmin@test.com")

    for method, kwargs in (("get", {}), ("post", {"json": {"period_start": "2025-04-01"}})):
        r = getattr(client, method)(
            f"/households/{hh['guid']}/insights"
            if method == "get" else f"/households/{hh['guid']}/insights/forecast",
            headers=_auth("stranger@test.com"),
            **kwargs,
        )
        assert r.status_code == 404


def test_shared_forecast_unknown_household_returns_404():
    _register("iadmin@test.com")
    ghost = str(_uuid.uuid4())
    r = client.post(
        f"/households/{ghost}/insights/forecast",
        json={"period_start": "2025-04-01"},
        headers=_auth("iadmin@test.com"),
    )
    assert r.status_code == 404


# ── Validation ────────────────────────────────────────────────────────────────

def test_period_end_before_start_rejected_personal():
    _register("jadmin@test.com")
    r = client.post(
        "/insights/forecast/personal",
        json={"period_start": "2025-04-01", "period_end": "2025-03-31"},
        headers=_auth("jadmin@test.com"),
    )
    assert r.status_code == 422


def test_period_end_before_start_rejected_shared():
    _register("kadmin@test.com")
    hh = _create_household("kadmin@test.com")
    r = client.post(
        f"/households/{hh['guid']}/insights/forecast",
        json={"period_start": "2025-04-01", "period_end": "2025-03-31"},
        headers=_auth("kadmin@test.com"),
    )
    assert r.status_code == 422


def test_forecast_requires_token():
    r = client.post("/insights/forecast/personal", json={"period_start": "2025-04-01"})
    assert r.status_code == 403


# ── Strict PERSONAL vs SHARED isolation ───────────────────────────────────────

def test_personal_and_shared_insight_rows_never_mix():
    food = _category_id("Food")
    _register("ladmin@test.com")
    hh = _create_household("ladmin@test.com")

    _add_personal_expenses("ladmin@test.com", food, {
        "2025-01-14": 1500.0, "2025-02-14": 1500.0, "2025-03-14": 1500.0,
    })
    _add_shared_expenses("ladmin@test.com", hh, food, {
        "2025-01-15": 9000.0, "2025-02-15": 9000.0, "2025-03-15": 9000.0,
    })

    client.post("/insights/forecast/personal",
                json={"period_start": "2025-04-01"}, headers=_auth("ladmin@test.com"))
    client.post(f"/households/{hh['guid']}/insights/forecast",
                json={"period_start": "2025-04-01"}, headers=_auth("ladmin@test.com"))

    db = TestingSession()
    personal = db.query(MLInsight).filter(MLInsight.scope == "PERSONAL").all()
    shared   = db.query(MLInsight).filter(MLInsight.scope == "SHARED").all()
    db.close()

    for row in personal:
        assert row.user_id is not None and row.household_id is None
    for row in shared:
        assert row.household_id is not None and row.user_id is None

    # The same admin appears as PERSONAL owner but never as SHARED owner.
    admin_guid = _uuid.UUID(_lookup_guid("ladmin@test.com"))
    assert all(row.user_id == admin_guid for row in personal)
    assert all(row.user_id is None for row in shared)
