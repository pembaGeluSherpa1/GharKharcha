"""
Feature 4 — shared household expense tests.

Uses the shared conftest engine/fixtures. Categories are pre-seeded by the
`setup_db` autouse fixture, so `category_id` FKs are always valid.
"""

import uuid

from fastapi.testclient import TestClient

from app.main import app
from tests.conftest import TestingSession
from app.models.category import Category

client = TestClient(app)


# ── Helpers ───────────────────────────────────────────────────────────────────

def _category_id(type_name: str = "Food") -> int:
    db = TestingSession()
    cat = db.query(Category).filter_by(type=type_name).first()
    cid = cat.id
    db.close()
    return cid


def _register(email: str, name: str = "Test User") -> dict:
    r = client.post("/auth/register", json={
        "name": name, "email": email, "password": "Secret123"
    })
    assert r.status_code == 201
    return r.json()


def _auth(email: str) -> dict:
    r = client.post("/auth/login", json={"email": email, "password": "Secret123"})
    assert r.status_code == 200
    return {"Authorization": f"Bearer {r.json()['access_token']}"}


def _create_household(admin_email: str, name: str = "Sharma Ghar") -> dict:
    r = client.post("/households", json={"name": name}, headers=_auth(admin_email))
    assert r.status_code == 201
    return r.json()


def _add_member(admin_email: str, household_guid: str, member: dict) -> None:
    r = client.post(
        f"/households/{household_guid}/members",
        json={"user_id": member["guid"]},
        headers=_auth(admin_email),
    )
    assert r.status_code == 201


def _create_shared(admin_email: str, hh: dict, category_id: int, **kwargs) -> dict:
    payload = {
        "household_id": hh["guid"],
        "amount": 500.0,
        "category_id": category_id,
        **kwargs,
    }
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth(admin_email))
    assert r.status_code == 201
    return r.json()


# ── POST create ───────────────────────────────────────────────────────────────

def test_create_shared_expense_success():
    cid = _category_id()
    admin = _register("admin@test.com")
    hh = _create_household("admin@test.com")

    expense = _create_shared("admin@test.com", hh, cid, remark="House rent")
    assert expense["scope"] == "SHARED"
    assert expense["household_id"] == hh["guid"]
    assert expense["amount"] == 500.0
    assert expense["user"]["guid"] == admin["guid"]
    assert expense["category"]["type"] == "Food"


def test_create_shared_expense_member_can_create():
    cid = _category_id()
    _register("admin@test.com")
    member = _register("member@test.com")
    hh = _create_household("admin@test.com")
    _add_member("admin@test.com", hh["guid"], member)

    payload = {"household_id": hh["guid"], "amount": 120.0, "category_id": cid}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("member@test.com"))
    assert r.status_code == 201
    assert r.json()["user"]["email"] == "member@test.com"


def test_create_shared_expense_input_source_metadata():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")

    payload = {"household_id": hh["guid"], "amount": 90.0, "category_id": cid, "input_source": "OCR"}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 201
    assert r.json()["input_source"] == "OCR"


def test_create_shared_expense_non_member_returns_404():
    cid = _category_id()
    _register("admin@test.com")
    _register("stranger@test.com")
    hh = _create_household("admin@test.com")

    payload = {"household_id": hh["guid"], "amount": 100.0, "category_id": cid}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("stranger@test.com"))
    assert r.status_code == 404


def test_create_shared_expense_unknown_household_returns_404():
    cid = _category_id()
    _register("admin@test.com")
    ghost = str(uuid.uuid4())
    payload = {"household_id": ghost, "amount": 100.0, "category_id": cid}
    r = client.post(f"/households/{ghost}/expenses", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 404


def test_create_shared_expense_missing_household_id_returns_422():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")

    payload = {"amount": 100.0, "category_id": cid}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 422


def test_create_shared_expense_body_mismatch_returns_422():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    other = str(uuid.uuid4())

    payload = {"household_id": other, "amount": 100.0, "category_id": cid}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 422


def test_create_shared_expense_scope_personal_rejected_422():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")

    payload = {"household_id": hh["guid"], "amount": 100.0, "category_id": cid, "scope": "PERSONAL"}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 422


def test_create_shared_expense_zero_amount_returns_422():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")

    payload = {"household_id": hh["guid"], "amount": 0, "category_id": cid}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 422


def test_create_shared_expense_negative_amount_returns_422():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")

    payload = {"household_id": hh["guid"], "amount": -10.0, "category_id": cid}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 422


def test_create_shared_expense_invalid_category_returns_404():
    _register("admin@test.com")
    hh = _create_household("admin@test.com")

    payload = {"household_id": hh["guid"], "amount": 100.0, "category_id": 9999}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 404


def test_create_shared_expense_no_token_returns_403():
    cid = _category_id()
    r = client.post("/households/00000000-0000-0000-0000-000000000000/expenses",
                    json={"household_id": "00000000-0000-0000-0000-000000000000",
                          "amount": 1.0, "category_id": cid})
    assert r.status_code == 403


# ── GET list ──────────────────────────────────────────────────────────────────

def test_all_members_see_shared_ledger():
    cid = _category_id()
    _register("admin@test.com")
    member = _register("member@test.com")
    hh = _create_household("admin@test.com")
    _add_member("admin@test.com", hh["guid"], member)
    _create_shared("admin@test.com", hh, cid, remark="Groceries run")

    for email in ("admin@test.com", "member@test.com"):
        r = client.get(f"/households/{hh['guid']}/expenses", headers=_auth(email))
        assert r.status_code == 200
        assert len(r.json()) == 1
        assert r.json()[0]["remark"] == "Groceries run"


def test_list_shared_expenses_non_member_returns_404():
    cid = _category_id()
    _register("admin@test.com")
    _register("stranger@test.com")
    hh = _create_household("admin@test.com")
    _create_shared("admin@test.com", hh, cid)

    r = client.get(f"/households/{hh['guid']}/expenses", headers=_auth("stranger@test.com"))
    assert r.status_code == 404


def test_list_filter_by_category():
    food = _category_id("Food")
    util = _category_id("Utilities")
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    _create_shared("admin@test.com", hh, food)
    _create_shared("admin@test.com", hh, util)

    r = client.get(f"/households/{hh['guid']}/expenses?category_id={food}", headers=_auth("admin@test.com"))
    assert all(e["category_id"] == food for e in r.json())


def test_list_filter_by_date_range():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    _create_shared("admin@test.com", hh, cid, expense_date="2025-01-10")
    _create_shared("admin@test.com", hh, cid, expense_date="2025-03-20")

    r = client.get(
        f"/households/{hh['guid']}/expenses?from_date=2025-01-01&to_date=2025-02-01",
        headers=_auth("admin@test.com"),
    )
    assert len(r.json()) == 1
    assert r.json()[0]["expense_date"] == "2025-01-10"


def test_list_filter_by_input_source():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    _create_shared("admin@test.com", hh, cid, input_source="VOICE")
    _create_shared("admin@test.com", hh, cid, input_source="MANUAL")

    r = client.get(f"/households/{hh['guid']}/expenses?input_source=VOICE", headers=_auth("admin@test.com"))
    assert all(e["input_source"] == "VOICE" for e in r.json())


def test_list_filter_by_user_id():
    cid = _category_id()
    admin = _register("admin@test.com")
    member = _register("member@test.com")
    hh = _create_household("admin@test.com")
    _add_member("admin@test.com", hh["guid"], member)

    _create_shared("admin@test.com", hh, cid)
    payload = {"household_id": hh["guid"], "amount": 75.0, "category_id": cid}
    r = client.post(f"/households/{hh['guid']}/expenses", json=payload, headers=_auth("member@test.com"))
    assert r.status_code == 201

    r = client.get(f"/households/{hh['guid']}/expenses?user_id={admin['guid']}", headers=_auth("admin@test.com"))
    emails = [e["user"]["email"] for e in r.json()]
    assert emails == ["admin@test.com"]


def test_list_pagination():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    for i in range(5):
        _create_shared("admin@test.com", hh, cid, remark=f"Expense {i}")

    page1 = client.get(f"/households/{hh['guid']}/expenses?limit=2&offset=0", headers=_auth("admin@test.com")).json()
    page2 = client.get(f"/households/{hh['guid']}/expenses?limit=2&offset=2", headers=_auth("admin@test.com")).json()
    assert len(page1) == 2
    assert len(page2) == 2
    assert page1[0]["id"] != page2[0]["id"]


# ── GET one ───────────────────────────────────────────────────────────────────

def test_get_shared_expense_success():
    cid = _category_id()
    _register("admin@test.com")
    member = _register("member@test.com")
    hh = _create_household("admin@test.com")
    _add_member("admin@test.com", hh["guid"], member)
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.get(f"/households/{hh['guid']}/expenses/{expense['id']}", headers=_auth("member@test.com"))
    assert r.status_code == 200
    assert r.json()["id"] == expense["id"]


def test_get_shared_expense_non_member_returns_404():
    cid = _category_id()
    _register("admin@test.com")
    _register("stranger@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.get(f"/households/{hh['guid']}/expenses/{expense['id']}", headers=_auth("stranger@test.com"))
    assert r.status_code == 404


# ── PATCH ─────────────────────────────────────────────────────────────────────

def test_update_shared_expense_amount():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.patch(f"/households/{hh['guid']}/expenses/{expense['id']}",
                     json={"amount": 750.0}, headers=_auth("admin@test.com"))
    assert r.status_code == 200
    assert r.json()["amount"] == 750.0


def test_member_can_update_shared_expense_created_by_other():
    cid = _category_id()
    _register("admin@test.com")
    member = _register("member@test.com")
    hh = _create_household("admin@test.com")
    _add_member("admin@test.com", hh["guid"], member)
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.patch(f"/households/{hh['guid']}/expenses/{expense['id']}",
                     json={"remark": "Updated by member"}, headers=_auth("member@test.com"))
    assert r.status_code == 200
    assert r.json()["remark"] == "Updated by member"


def test_update_shared_expense_non_member_returns_404():
    cid = _category_id()
    _register("admin@test.com")
    _register("stranger@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.patch(f"/households/{hh['guid']}/expenses/{expense['id']}",
                     json={"amount": 1.0}, headers=_auth("stranger@test.com"))
    assert r.status_code == 404


def test_update_shared_expense_zero_amount_returns_422():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.patch(f"/households/{hh['guid']}/expenses/{expense['id']}",
                     json={"amount": 0}, headers=_auth("admin@test.com"))
    assert r.status_code == 422


def test_update_shared_expense_invalid_category_returns_404():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.patch(f"/households/{hh['guid']}/expenses/{expense['id']}",
                     json={"category_id": 9999}, headers=_auth("admin@test.com"))
    assert r.status_code == 404


def test_update_rejects_scope_change():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.patch(f"/households/{hh['guid']}/expenses/{expense['id']}",
                     json={"scope": "PERSONAL"}, headers=_auth("admin@test.com"))
    assert r.status_code == 422


def test_update_rejects_household_change():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.patch(f"/households/{hh['guid']}/expenses/{expense['id']}",
                     json={"household_id": str(uuid.uuid4())}, headers=_auth("admin@test.com"))
    assert r.status_code == 422


# ── DELETE ────────────────────────────────────────────────────────────────────

def test_delete_shared_expense_success():
    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.delete(f"/households/{hh['guid']}/expenses/{expense['id']}", headers=_auth("admin@test.com"))
    assert r.status_code == 204

    r2 = client.get(f"/households/{hh['guid']}/expenses/{expense['id']}", headers=_auth("admin@test.com"))
    assert r2.status_code == 404


def test_delete_shared_expense_non_member_returns_404():
    cid = _category_id()
    _register("admin@test.com")
    _register("stranger@test.com")
    hh = _create_household("admin@test.com")
    expense = _create_shared("admin@test.com", hh, cid)

    r = client.delete(f"/households/{hh['guid']}/expenses/{expense['id']}", headers=_auth("stranger@test.com"))
    assert r.status_code == 404

    r2 = client.get(f"/households/{hh['guid']}/expenses/{expense['id']}", headers=_auth("admin@test.com"))
    assert r2.status_code == 200


# ── PERSONAL vs SHARED isolation ─────────────────────────────────────────────

def test_personal_routes_cannot_access_shared_expense():
    cid = _category_id()
    _register("alice@test.com")
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    shared = _create_shared("admin@test.com", hh, cid)

    # Owner of the shared expense tries personal GET/PATCH/DELETE → 404
    for method, kwargs in (("get", {}), ("patch", {"json": {"amount": 5.0}}), ("delete", {})):
        r = getattr(client, method)(
            f"/expenses/personal/{shared['id']}", headers=_auth("admin@test.com"), **kwargs
        )
        assert r.status_code == 404

    # Shared expense never appears in the personal ledger
    r = client.get("/expenses/personal", headers=_auth("admin@test.com"))
    assert all(e["id"] != shared["id"] for e in r.json())


def test_shared_routes_cannot_access_personal_expense():
    cid = _category_id()
    _register("alice@test.com")
    _register("admin@test.com")
    hh = _create_household("admin@test.com")

    # Alice (also household member-free) creates a personal expense
    r = client.post("/expenses/personal",
                    json={"amount": 42.0, "category_id": cid, "remark": "Solo lunch"},
                    headers=_auth("alice@test.com"))
    assert r.status_code == 201
    personal_id = r.json()["id"]

    # Admin tries to reach Alice's personal expense through shared routes → 404
    r = client.get(f"/households/{hh['guid']}/expenses/{personal_id}", headers=_auth("admin@test.com"))
    assert r.status_code == 404

    # Shared ledger listing never contains personal ids
    _create_shared("admin@test.com", hh, cid)
    listing = client.get(f"/households/{hh['guid']}/expenses", headers=_auth("admin@test.com")).json()
    assert all(e["id"] != personal_id for e in listing)
    assert all(e["scope"] == "SHARED" for e in listing)


def test_shared_expense_of_other_household_returns_404():
    cid = _category_id()
    _register("admin@test.com")
    _register("second@test.com")
    hh_a = _create_household("admin@test.com")
    hh_b = _create_household("second@test.com")
    expense_a = _create_shared("admin@test.com", hh_a, cid)

    # second@test.com is admin of hh_b only; hh_a expense is invisible to them
    r = client.get(f"/households/{hh_a['guid']}/expenses/{expense_a['id']}", headers=_auth("second@test.com"))
    assert r.status_code == 404

    # Even a member of hh_b cannot reach hh_a's expense via hh_b's route
    r2 = client.get(f"/households/{hh_b['guid']}/expenses/{expense_a['id']}", headers=_auth("second@test.com"))
    assert r2.status_code == 404


# ── DB-level invariants ──────────────────────────────────────────────────────

def test_shared_expense_row_stores_scope_and_household():
    from app.models.expense import Expense

    cid = _category_id()
    _register("admin@test.com")
    hh = _create_household("admin@test.com")
    created = _create_shared("admin@test.com", hh, cid, input_source="VOICE")

    db = TestingSession()
    row = db.get(Expense, created["id"])
    db.close()

    assert row.scope == "SHARED"
    assert str(row.household_id) == hh["guid"]
    assert row.input_source == "VOICE"
    assert row.amount > 0
