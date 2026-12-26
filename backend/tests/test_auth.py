from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)

VALID_USER = {
    "name":     "Ram Bahadur",
    "email":    "ram@gharkharcha.com",
    "password": "Secret123",
}


def register(payload: dict = VALID_USER):
    return client.post("/auth/register", json=payload)


def login(email: str = VALID_USER["email"], password: str = VALID_USER["password"]):
    return client.post("/auth/login", json={"email": email, "password": password})


def auth_header(token: str) -> dict:
    return {"Authorization": f"Bearer {token}"}


# ── Registration ──────────────────────────────────────────────────────────────

def test_register_success():
    r = register()
    assert r.status_code == 201
    data = r.json()
    assert data["email"] == VALID_USER["email"]
    assert data["name"]  == VALID_USER["name"]
    assert "guid" in data
    assert "password_hash" not in data


def test_register_with_address():
    payload = {**VALID_USER, "address": {"city": "Kathmandu", "state": "Bagmati", "country": "Nepal"}}
    r = client.post("/auth/register", json=payload)
    assert r.status_code == 201
    assert r.json()["address"]["city"] == "Kathmandu"


def test_register_duplicate_email_returns_409():
    register()
    r = register()
    assert r.status_code == 409
    assert "already registered" in r.json()["detail"].lower()


def test_register_weak_password_no_uppercase():
    r = register({**VALID_USER, "password": "secret123"})
    assert r.status_code == 422


def test_register_weak_password_no_digit():
    r = register({**VALID_USER, "password": "SecretPass"})
    assert r.status_code == 422


def test_register_short_password():
    r = register({**VALID_USER, "password": "Ab1"})
    assert r.status_code == 422


def test_register_invalid_email():
    r = register({**VALID_USER, "email": "not-an-email"})
    assert r.status_code == 422


# ── Password hashing ──────────────────────────────────────────────────────────

def test_password_is_hashed():
    from app.core.security import verify_password
    from tests.conftest import TestingSession
    from app.models.user import User

    register()
    db   = TestingSession()
    user = db.query(User).filter(User.email == VALID_USER["email"]).first()
    db.close()

    assert user is not None
    assert user.password_hash is not None
    assert verify_password(VALID_USER["password"], user.password_hash)


# ── Login ─────────────────────────────────────────────────────────────────────

def test_login_success():
    register()
    r = login()
    assert r.status_code == 200
    data = r.json()
    assert "access_token" in data
    assert "refresh_token" in data
    assert data["token_type"] == "bearer"


def test_login_wrong_password_returns_401():
    register()
    r = login(password="WrongPass1")
    assert r.status_code == 401
    assert "invalid" in r.json()["detail"].lower()


def test_login_unknown_email_returns_401():
    r = login(email="ghost@gharkharcha.com")
    assert r.status_code == 401


# ── GET /auth/me ──────────────────────────────────────────────────────────────

def test_me_returns_profile():
    register()
    token = login().json()["access_token"]
    r = client.get("/auth/me", headers=auth_header(token))
    assert r.status_code == 200
    assert r.json()["email"] == VALID_USER["email"]


def test_me_no_token_returns_403():
    r = client.get("/auth/me")
    assert r.status_code == 403


def test_me_invalid_token_returns_401():
    r = client.get("/auth/me", headers=auth_header("bad.token.here"))
    assert r.status_code == 401


def test_me_tampered_token_returns_401():
    register()
    token    = login().json()["access_token"]
    tampered = token[:-4] + "xxxx"
    r = client.get("/auth/me", headers=auth_header(tampered))
    assert r.status_code == 401


# ── PATCH /auth/me ────────────────────────────────────────────────────────────

def test_update_name():
    register()
    token = login().json()["access_token"]
    r = client.patch("/auth/me", json={"name": "Sita Devi"}, headers=auth_header(token))
    assert r.status_code == 200
    assert r.json()["name"] == "Sita Devi"


def test_update_address():
    register()
    token = login().json()["access_token"]
    r = client.patch(
        "/auth/me",
        json={"address": {"city": "Pokhara", "state": "Gandaki", "country": "Nepal"}},
        headers=auth_header(token),
    )
    assert r.status_code == 200
    assert r.json()["address"]["city"] == "Pokhara"


def test_update_address_twice_updates_in_place():
    register()
    token = login().json()["access_token"]
    client.patch("/auth/me", json={"address": {"city": "Pokhara",   "state": "Gandaki", "country": "Nepal"}}, headers=auth_header(token))
    r = client.patch("/auth/me", json={"address": {"city": "Biratnagar", "state": "Koshi",   "country": "Nepal"}}, headers=auth_header(token))
    assert r.status_code == 200
    assert r.json()["address"]["city"] == "Biratnagar"


def test_update_me_no_token_returns_403():
    r = client.patch("/auth/me", json={"name": "Hacker"})
    assert r.status_code == 403
