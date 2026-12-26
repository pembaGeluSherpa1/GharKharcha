"""
Shared test infrastructure.

Both test modules import fixtures from here via pytest's auto-discovery.
A single in-memory SQLite engine is created once per session; each test
function gets a clean schema via the `setup_db` fixture.
"""

import pytest
from fastapi.testclient import TestClient
from passlib.context import CryptContext
from sqlalchemy import create_engine
from sqlalchemy.orm import sessionmaker
from sqlalchemy.pool import StaticPool

# Replace bcrypt with plaintext before anything else imports the app
import app.core.security as _sec
_sec.pwd_context = CryptContext(schemes=["plaintext"], deprecated="auto")

# Import every ORM model so all tables are present in Base.metadata
# before create_all runs.
import app.models  # noqa: F401,E402  (registers Address/User/Household/etc.)

from app.db.session import Base, get_db  # noqa: E402
from app.main import app                 # noqa: E402

engine = create_engine(
    "sqlite://",
    connect_args={"check_same_thread": False},
    poolclass=StaticPool,
)
TestingSession = sessionmaker(bind=engine, autocommit=False, autoflush=False)


def override_get_db():
    db = TestingSession()
    try:
        yield db
    finally:
        db.close()


app.dependency_overrides[get_db] = override_get_db


@pytest.fixture(autouse=True)
def setup_db():
    Base.metadata.create_all(bind=engine)
    seed_categories()
    yield
    Base.metadata.drop_all(bind=engine)


def seed_categories():
    """Insert the 10 predefined GharKharcha categories once per test."""
    from app.models.category import Category

    db = TestingSession()
    existing = {c.type for c in db.query(Category).all()}
    for name in [
        "Food", "Groceries", "Transportation", "Utilities", "Entertainment",
        "Education", "Healthcare", "Shopping", "Assets", "Other",
    ]:
        if name not in existing:
            db.add(Category(type=name))
    db.commit()
    db.close()


@pytest.fixture
def client():
    return TestClient(app)
