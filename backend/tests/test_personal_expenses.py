from datetime import date

from fastapi.testclient import TestClient

from app.main import app
from tests.conftest import TestingSession
from app.models.category import Category

client = TestClient(app)


# ── Seed helpers ──────────────────────────────────────────────────────────────

def _seed_category(type_name: str = "Food") -> int:
    """
    Categories are pre-seeded by the conftest fixture; look up by name
    and insert only if a non-standard category is requested.
    """
    db = TestingSession()
    cat = db.query(Category).filter_by(type=type_name).first()
    if not cat:
        cat = Category(type=type_name)
        db.add(cat)
        db.commit()
        db.refresh(cat)
    cid = cat.id
    db.close()
    return cid


def _register(email: str, name: str = "Test User") -> dict:
    r = client.post("/auth/register", json={
        "name": name, "email": email, "password": "Secret123"
    })
    assert r.status_code == 201
    return r.json()


def _token(email: str) -> str:
    r = client.post("/auth/login", json={"email": email, "password": "Secret123"})
    assert r.status_code == 200
    return r.json()["access_token"]


def _auth(email: str) -> dict:
    return {"Authorization": f"Bearer {_token(email)}"}


def _create_expense(token_header: dict, category_id: int, **kwargs) -> dict:
    payload = {"amount": 150.0, "category_id": category_id, **kwargs}
    r = client.post("/expenses/personal", json=payload, headers=token_header)
    assert r.status_code == 201
    return r.json()


# ── GET /categories ───────────────────────────────────────────────────────────

def test_list_categories_no_auth_required():
    _seed_category("Food")
    _seed_category("Groceries")
    r = client.get("/categories")
    assert r.status_code == 200
    types = [c["type"] for c in r.json()]
    assert "Food" in types
    assert "Groceries" in types


def test_list_categories_contains_predefined_set():
    r = client.get("/categories")
    assert r.status_code == 200
    types = {c["type"] for c in r.json()}
    expected = {
        "Food", "Groceries", "Transportation", "Utilities", "Entertainment",
        "Education", "Healthcare", "Shopping", "Assets", "Other",
    }
    assert expected.issubset(types)


# ── POST /expenses/personal ───────────────────────────────────────────────────

def test_create_expense_success():
    cid = _seed_category()
    _register("alice@test.com")
    r = client.post(
        "/expenses/personal",
        json={"amount": 250.0, "category_id": cid, "remark": "Lunch"},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 201
    data = r.json()
    assert data["amount"] == 250.0
    assert data["remark"] == "Lunch"
    assert data["scope"] == "PERSONAL"
    assert data["household_id"] is None
    assert data["category"]["type"] == "Food"


def test_create_expense_sets_input_source():
    cid = _seed_category()
    _register("alice@test.com")
    r = client.post(
        "/expenses/personal",
        json={"amount": 50.0, "category_id": cid, "input_source": "VOICE"},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 201
    assert r.json()["input_source"] == "VOICE"


def test_create_expense_ocr_input_source():
    cid = _seed_category()
    _register("alice@test.com")
    r = client.post(
        "/expenses/personal",
        json={"amount": 99.0, "category_id": cid, "input_source": "OCR"},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 201
    assert r.json()["input_source"] == "OCR"


def test_create_expense_uses_provided_date():
    cid = _seed_category()
    _register("alice@test.com")
    r = client.post(
        "/expenses/personal",
        json={"amount": 100.0, "category_id": cid, "expense_date": "2025-06-15"},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 201
    assert r.json()["expense_date"] == "2025-06-15"


def test_create_expense_zero_amount_returns_422():
    cid = _seed_category()
    _register("alice@test.com")
    r = client.post(
        "/expenses/personal",
        json={"amount": 0, "category_id": cid},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 422


def test_create_expense_negative_amount_returns_422():
    cid = _seed_category()
    _register("alice@test.com")
    r = client.post(
        "/expenses/personal",
        json={"amount": -50.0, "category_id": cid},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 422


def test_create_expense_with_household_id_returns_422():
    cid = _seed_category()
    _register("alice@test.com")
    r = client.post(
        "/expenses/personal",
        json={
            "amount": 100.0,
            "category_id": cid,
            "household_id": "00000000-0000-0000-0000-000000000000",
        },
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 422


def test_create_expense_invalid_category_returns_404():
    _register("alice@test.com")
    r = client.post(
        "/expenses/personal",
        json={"amount": 100.0, "category_id": 9999},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 404


def test_create_expense_no_token_returns_403():
    cid = _seed_category()
    r = client.post("/expenses/personal", json={"amount": 100.0, "category_id": cid})
    assert r.status_code == 403


# ── GET /expenses/personal ────────────────────────────────────────────────────

def test_list_expenses_returns_own_only():
    cid = _seed_category()
    _register("alice@test.com")
    _register("bob@test.com")
    _create_expense(_auth("alice@test.com"), cid, remark="Alice lunch")
    _create_expense(_auth("bob@test.com"),   cid, remark="Bob lunch")

    r = client.get("/expenses/personal", headers=_auth("alice@test.com"))
    assert r.status_code == 200
    remarks = [e["remark"] for e in r.json()]
    assert "Alice lunch" in remarks
    assert "Bob lunch" not in remarks


def test_list_expenses_filter_by_category():
    food_id = _seed_category("Food")
    util_id = _seed_category("Utilities")
    _register("alice@test.com")
    _create_expense(_auth("alice@test.com"), food_id)
    _create_expense(_auth("alice@test.com"), util_id)

    r = client.get(f"/expenses/personal?category_id={food_id}", headers=_auth("alice@test.com"))
    assert r.status_code == 200
    assert all(e["category_id"] == food_id for e in r.json())


def test_list_expenses_filter_by_date_range():
    cid = _seed_category()
    _register("alice@test.com")
    _create_expense(_auth("alice@test.com"), cid, expense_date="2025-01-10")
    _create_expense(_auth("alice@test.com"), cid, expense_date="2025-03-20")

    r = client.get(
        "/expenses/personal?from_date=2025-01-01&to_date=2025-02-01",
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 200
    assert len(r.json()) == 1
    assert r.json()[0]["expense_date"] == "2025-01-10"


def test_list_expenses_filter_by_input_source():
    cid = _seed_category()
    _register("alice@test.com")
    _create_expense(_auth("alice@test.com"), cid, input_source="VOICE")
    _create_expense(_auth("alice@test.com"), cid, input_source="MANUAL")

    r = client.get("/expenses/personal?input_source=VOICE", headers=_auth("alice@test.com"))
    assert r.status_code == 200
    assert all(e["input_source"] == "VOICE" for e in r.json())


def test_list_expenses_pagination():
    cid = _seed_category()
    _register("alice@test.com")
    for i in range(5):
        _create_expense(_auth("alice@test.com"), cid, remark=f"Expense {i}")

    r = client.get("/expenses/personal?limit=2&offset=0", headers=_auth("alice@test.com"))
    assert r.status_code == 200
    assert len(r.json()) == 2

    r2 = client.get("/expenses/personal?limit=2&offset=2", headers=_auth("alice@test.com"))
    assert len(r2.json()) == 2


# ── GET /expenses/personal/{id} ───────────────────────────────────────────────

def test_get_expense_success():
    cid = _seed_category()
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid, remark="Tea")

    r = client.get(f"/expenses/personal/{expense['id']}", headers=_auth("alice@test.com"))
    assert r.status_code == 200
    assert r.json()["remark"] == "Tea"


def test_get_expense_other_user_returns_404():
    cid = _seed_category()
    _register("alice@test.com")
    _register("bob@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid)

    r = client.get(f"/expenses/personal/{expense['id']}", headers=_auth("bob@test.com"))
    assert r.status_code == 404


def test_get_nonexistent_expense_returns_404():
    _register("alice@test.com")
    r = client.get("/expenses/personal/999999", headers=_auth("alice@test.com"))
    assert r.status_code == 404


# ── PATCH /expenses/personal/{id} ────────────────────────────────────────────

def test_update_amount():
    cid = _seed_category()
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid, amount=100.0)

    r = client.patch(
        f"/expenses/personal/{expense['id']}",
        json={"amount": 200.0},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 200
    assert r.json()["amount"] == 200.0


def test_update_remark():
    cid = _seed_category()
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid, remark="Old")

    r = client.patch(
        f"/expenses/personal/{expense['id']}",
        json={"remark": "New"},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 200
    assert r.json()["remark"] == "New"


def test_update_category():
    food_id = _seed_category("Food")
    util_id = _seed_category("Utilities")
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), food_id)

    r = client.patch(
        f"/expenses/personal/{expense['id']}",
        json={"category_id": util_id},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 200
    assert r.json()["category_id"] == util_id
    assert r.json()["category"]["type"] == "Utilities"


def test_update_zero_amount_returns_422():
    cid = _seed_category()
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid)

    r = client.patch(
        f"/expenses/personal/{expense['id']}",
        json={"amount": 0},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 422


def test_update_expense_other_user_returns_404():
    cid = _seed_category()
    _register("alice@test.com")
    _register("bob@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid)

    r = client.patch(
        f"/expenses/personal/{expense['id']}",
        json={"remark": "Hacked"},
        headers=_auth("bob@test.com"),
    )
    assert r.status_code == 404


def test_update_to_invalid_category_returns_404():
    cid = _seed_category()
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid)

    r = client.patch(
        f"/expenses/personal/{expense['id']}",
        json={"category_id": 9999},
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 404


# ── DELETE /expenses/personal/{id} ───────────────────────────────────────────

def test_delete_expense_success():
    cid = _seed_category()
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid)

    r = client.delete(
        f"/expenses/personal/{expense['id']}",
        headers=_auth("alice@test.com"),
    )
    assert r.status_code == 204

    r2 = client.get(f"/expenses/personal/{expense['id']}", headers=_auth("alice@test.com"))
    assert r2.status_code == 404


def test_delete_expense_other_user_returns_404():
    cid = _seed_category()
    _register("alice@test.com")
    _register("bob@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid)

    r = client.delete(
        f"/expenses/personal/{expense['id']}",
        headers=_auth("bob@test.com"),
    )
    assert r.status_code == 404

    # Record must still exist and be visible to its owner
    r2 = client.get(f"/expenses/personal/{expense['id']}", headers=_auth("alice@test.com"))
    assert r2.status_code == 200


def test_delete_nonexistent_expense_returns_404():
    _register("alice@test.com")
    r = client.delete("/expenses/personal/999999", headers=_auth("alice@test.com"))
    assert r.status_code == 404


# ── Persistence: data survives within the same test ──────────────────────────

def test_created_expense_persists_in_list():
    cid = _seed_category()
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid, remark="Persistent")

    r = client.get("/expenses/personal", headers=_auth("alice@test.com"))
    ids = [e["id"] for e in r.json()]
    assert expense["id"] in ids


def test_deleted_expense_absent_from_list():
    cid = _seed_category()
    _register("alice@test.com")
    expense = _create_expense(_auth("alice@test.com"), cid)
    client.delete(f"/expenses/personal/{expense['id']}", headers=_auth("alice@test.com"))

    r = client.get("/expenses/personal", headers=_auth("alice@test.com"))
    ids = [e["id"] for e in r.json()]
    assert expense["id"] not in ids


# ── DB-level invariant checks ────────────────────────────────────────────────

def test_expense_row_stores_personal_scope_and_null_household():
    from app.models.expense import Expense

    cid = _seed_category()
    _register("alice@test.com")
    _create_expense(_auth("alice@test.com"), cid, input_source="VOICE")

    db = TestingSession()
    row = db.query(Expense).order_by(Expense.id.desc()).first()
    db.close()

    assert row is not None
    assert row.scope == "PERSONAL"
    assert row.household_id is None
    assert row.input_source == "VOICE"
    assert row.amount > 0
