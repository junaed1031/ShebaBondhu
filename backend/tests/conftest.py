from typing import Any, Generator
from unittest.mock import MagicMock

import pytest
from fastapi import APIRouter, Depends
from fastapi.testclient import TestClient

from app.core.firebase import set_firestore_client
from app.core.security import (
    User,
    get_current_user,
    get_firebase_user,
    require_role,
    set_user_repository,
)
from app.main import create_app
from app.modules.notification.repository import set_fcm_token_repository

test_router = APIRouter(prefix="/test-auth", tags=["Testing"])


@test_router.get("/token-only")
async def token_only_endpoint(
    user_data: dict[str, Any] = Depends(get_firebase_user),
) -> dict[str, Any]:
    return {"status": "ok", "uid": user_data.get("uid")}


@test_router.get("/me")
async def current_user_endpoint(
    user: User = Depends(get_current_user),
) -> dict[str, Any]:
    return {"uid": user.uid, "role": user.role, "name": getattr(user, "name", None)}


@test_router.get("/doctor-only")
async def doctor_only_endpoint(
    user: User = Depends(require_role("doctor")),
) -> dict[str, Any]:
    return {"status": "allowed", "uid": user.uid, "role": user.role}


class FakeDocSnapshot:
    def __init__(self, doc_id: str, data: dict[str, Any] | None) -> None:
        self.id = doc_id
        self._data = data

    @property
    def exists(self) -> bool:
        return self._data is not None

    def to_dict(self) -> dict[str, Any] | None:
        return dict(self._data) if self._data is not None else None


class FakeDocRef:
    def __init__(
        self, store: dict[str, dict[str, Any]], collection_name: str, doc_id: str
    ) -> None:
        self.store = store
        self.collection_name = collection_name
        self.id = doc_id

    def get(self) -> FakeDocSnapshot:
        col = self.store.get(self.collection_name, {})
        data = col.get(self.id)
        return FakeDocSnapshot(self.id, data)

    def set(self, data: dict[str, Any], merge: bool = False) -> None:
        if self.collection_name not in self.store:
            self.store[self.collection_name] = {}
        if merge and self.id in self.store[self.collection_name]:
            self.store[self.collection_name][self.id].update(data)
        else:
            self.store[self.collection_name][self.id] = dict(data)

    def update(self, data: dict[str, Any]) -> None:
        if (
            self.collection_name not in self.store
            or self.id not in self.store[self.collection_name]
        ):
            raise Exception("Document does not exist")
        self.store[self.collection_name][self.id].update(data)


class FakeCollectionRef:
    def __init__(
        self, store: dict[str, dict[str, Any]], collection_name: str
    ) -> None:
        self.store = store
        self.collection_name = collection_name

    def document(self, doc_id: str) -> FakeDocRef:
        return FakeDocRef(self.store, self.collection_name, doc_id)


class FakeFirestore:
    def __init__(self) -> None:
        self.store: dict[str, dict[str, Any]] = {}

    def collection(self, collection_name: str) -> FakeCollectionRef:
        return FakeCollectionRef(self.store, collection_name)


@pytest.fixture
def fake_db() -> Generator[FakeFirestore, None, None]:
    """Provide clean FakeFirestore instance."""
    db = FakeFirestore()
    set_firestore_client(db)
    yield db
    set_firestore_client(None)
    set_user_repository(None)
    set_fcm_token_repository(None)


@pytest.fixture
def mock_firestore(fake_db: FakeFirestore) -> Generator[FakeFirestore, None, None]:
    """Mock Firestore client so tests do not call real Firebase."""
    yield fake_db


@pytest.fixture
def test_app(mock_firestore: FakeFirestore) -> Any:
    """Create test application with test routes included."""
    application = create_app()
    application.include_router(test_router)
    return application


@pytest.fixture
def client(test_app: Any) -> Generator[TestClient, None, None]:
    """Provide a TestClient for testing endpoints."""
    with TestClient(test_app) as test_client:
        yield test_client
