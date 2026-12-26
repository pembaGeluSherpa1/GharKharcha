from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)


# ── Helpers ───────────────────────────────────────────────────────────────────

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


def _create_household(token_header: dict, name: str = "Sharma Ghar") -> dict:
    r = client.post("/households", json={"name": name}, headers=token_header)
    assert r.status_code == 201
    return r.json()


# ── POST /households ──────────────────────────────────────────────────────────

def test_create_household_returns_201():
    _register("admin@test.com")
    r = client.post("/households", json={"name": "Sharma Ghar"}, headers=_auth("admin@test.com"))
    assert r.status_code == 201
    data = r.json()
    assert data["name"] == "Sharma Ghar"
    assert "guid" in data


def test_create_household_no_token_returns_403():
    r = client.post("/households", json={"name": "No Auth"})
    assert r.status_code == 403


def test_creator_is_automatically_admin():
    admin = _register("admin@test.com")
    hh    = _create_household(_auth("admin@test.com"))

    r = client.get(f"/households/{hh['guid']}/members", headers=_auth("admin@test.com"))
    assert r.status_code == 200
    members = r.json()
    assert len(members) == 1
    assert members[0]["user_id"] == admin["guid"]
    assert members[0]["member_role"] == "ADMIN"


# ── GET /households ───────────────────────────────────────────────────────────

def test_list_own_households():
    _register("admin@test.com")
    _create_household(_auth("admin@test.com"), "House A")
    _create_household(_auth("admin@test.com"), "House B")

    r = client.get("/households", headers=_auth("admin@test.com"))
    assert r.status_code == 200
    assert len(r.json()) == 2


def test_list_households_only_shows_own():
    _register("admin@test.com")
    _register("other@test.com")
    _create_household(_auth("admin@test.com"))

    r = client.get("/households", headers=_auth("other@test.com"))
    assert r.status_code == 200
    assert len(r.json()) == 0


# ── GET /households/{id} ──────────────────────────────────────────────────────

def test_get_household_as_member():
    _register("admin@test.com")
    hh = _create_household(_auth("admin@test.com"))
    r  = client.get(f"/households/{hh['guid']}", headers=_auth("admin@test.com"))
    assert r.status_code == 200
    assert r.json()["guid"] == hh["guid"]


def test_get_household_non_member_returns_404():
    _register("admin@test.com")
    _register("stranger@test.com")
    hh = _create_household(_auth("admin@test.com"))
    r  = client.get(f"/households/{hh['guid']}", headers=_auth("stranger@test.com"))
    assert r.status_code == 404


def test_get_nonexistent_household_returns_404():
    _register("admin@test.com")
    r = client.get(
        "/households/00000000-0000-0000-0000-000000000000",
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 404


# ── POST /households/{id}/members ─────────────────────────────────────────────

def test_admin_can_add_member():
    _register("admin@test.com")
    new_user = _register("member@test.com")
    hh       = _create_household(_auth("admin@test.com"))

    r = client.post(
        f"/households/{hh['guid']}/members",
        json={"user_id": new_user["guid"]},
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 201
    assert r.json()["user_id"] == new_user["guid"]
    assert r.json()["member_role"] == "MEMBER"


def test_admin_can_add_member_as_admin():
    _register("admin@test.com")
    new_user = _register("admin2@test.com")
    hh       = _create_household(_auth("admin@test.com"))

    r = client.post(
        f"/households/{hh['guid']}/members",
        json={"user_id": new_user["guid"], "member_role": "ADMIN"},
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 201
    assert r.json()["member_role"] == "ADMIN"


def test_duplicate_member_returns_409():
    _register("admin@test.com")
    new_user = _register("member@test.com")
    hh       = _create_household(_auth("admin@test.com"))
    payload  = {"user_id": new_user["guid"]}

    client.post(f"/households/{hh['guid']}/members", json=payload, headers=_auth("admin@test.com"))
    r = client.post(f"/households/{hh['guid']}/members", json=payload, headers=_auth("admin@test.com"))
    assert r.status_code == 409
    assert "already a member" in r.json()["detail"].lower()


def test_non_admin_cannot_add_member_returns_403():
    _register("admin@test.com")
    plain_user = _register("plain@test.com")
    new_user   = _register("intruder@test.com")
    hh         = _create_household(_auth("admin@test.com"))

    client.post(
        f"/households/{hh['guid']}/members",
        json={"user_id": plain_user["guid"]},
        headers=_auth("admin@test.com"),
    )

    r = client.post(
        f"/households/{hh['guid']}/members",
        json={"user_id": new_user["guid"]},
        headers=_auth("plain@test.com"),
    )
    assert r.status_code == 403


def test_add_nonexistent_user_returns_404():
    _register("admin@test.com")
    hh = _create_household(_auth("admin@test.com"))
    r  = client.post(
        f"/households/{hh['guid']}/members",
        json={"user_id": "00000000-0000-0000-0000-000000000000"},
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 404


# ── GET /households/{id}/members ─────────────────────────────────────────────

def test_member_can_list_members():
    _register("admin@test.com")
    new_user = _register("member@test.com")
    hh       = _create_household(_auth("admin@test.com"))
    client.post(
        f"/households/{hh['guid']}/members",
        json={"user_id": new_user["guid"]},
        headers=_auth("admin@test.com"),
    )

    r = client.get(f"/households/{hh['guid']}/members", headers=_auth("member@test.com"))
    assert r.status_code == 200
    assert len(r.json()) == 2


def test_non_member_cannot_list_members_returns_404():
    _register("admin@test.com")
    _register("stranger@test.com")
    hh = _create_household(_auth("admin@test.com"))

    r = client.get(f"/households/{hh['guid']}/members", headers=_auth("stranger@test.com"))
    assert r.status_code == 404


# ── PATCH /households/{id}/members/{user_id} ─────────────────────────────────

def test_admin_can_promote_to_admin():
    _register("admin@test.com")
    new_user = _register("promote@test.com")
    hh       = _create_household(_auth("admin@test.com"))
    client.post(f"/households/{hh['guid']}/members", json={"user_id": new_user["guid"]}, headers=_auth("admin@test.com"))

    r = client.patch(
        f"/households/{hh['guid']}/members/{new_user['guid']}",
        json={"member_role": "ADMIN"},
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 200
    assert r.json()["member_role"] == "ADMIN"


def test_admin_can_demote_to_member():
    _register("admin@test.com")
    new_user = _register("demote@test.com")
    hh       = _create_household(_auth("admin@test.com"))
    client.post(f"/households/{hh['guid']}/members", json={"user_id": new_user["guid"], "member_role": "ADMIN"}, headers=_auth("admin@test.com"))

    r = client.patch(
        f"/households/{hh['guid']}/members/{new_user['guid']}",
        json={"member_role": "MEMBER"},
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 200
    assert r.json()["member_role"] == "MEMBER"


def test_non_admin_cannot_change_role_returns_403():
    _register("admin@test.com")
    new_user = _register("member@test.com")
    third    = _register("third@test.com")
    hh       = _create_household(_auth("admin@test.com"))
    client.post(f"/households/{hh['guid']}/members", json={"user_id": new_user["guid"]}, headers=_auth("admin@test.com"))
    client.post(f"/households/{hh['guid']}/members", json={"user_id": third["guid"]},    headers=_auth("admin@test.com"))

    r = client.patch(
        f"/households/{hh['guid']}/members/{third['guid']}",
        json={"member_role": "ADMIN"},
        headers=_auth("member@test.com"),
    )
    assert r.status_code == 403


# ── DELETE /households/{id}/members/{user_id} ────────────────────────────────

def test_admin_can_remove_member():
    _register("admin@test.com")
    new_user = _register("member@test.com")
    hh       = _create_household(_auth("admin@test.com"))
    client.post(f"/households/{hh['guid']}/members", json={"user_id": new_user["guid"]}, headers=_auth("admin@test.com"))

    r = client.delete(
        f"/households/{hh['guid']}/members/{new_user['guid']}",
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 204

    members = client.get(f"/households/{hh['guid']}/members", headers=_auth("admin@test.com")).json()
    assert all(m["user_id"] != new_user["guid"] for m in members)


def test_non_admin_cannot_remove_member_returns_403():
    _register("admin@test.com")
    new_user = _register("member@test.com")
    third    = _register("third@test.com")
    hh       = _create_household(_auth("admin@test.com"))
    client.post(f"/households/{hh['guid']}/members", json={"user_id": new_user["guid"]}, headers=_auth("admin@test.com"))
    client.post(f"/households/{hh['guid']}/members", json={"user_id": third["guid"]},    headers=_auth("admin@test.com"))

    r = client.delete(
        f"/households/{hh['guid']}/members/{third['guid']}",
        headers=_auth("member@test.com"),
    )
    assert r.status_code == 403


def test_remove_nonexistent_member_returns_404():
    _register("admin@test.com")
    hh = _create_household(_auth("admin@test.com"))
    r  = client.delete(
        f"/households/{hh['guid']}/members/00000000-0000-0000-0000-000000000000",
        headers=_auth("admin@test.com"),
    )
    assert r.status_code == 404
