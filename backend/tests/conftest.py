import threading
from typing import Any, Generator
from unittest.mock import MagicMock

import pytest
from fastapi import APIRouter, Depends
from fastapi.testclient import TestClient

from app.core.config import get_settings
from app.core.firebase import set_firestore_client
from app.core.security import (
    User,
    get_current_user,
    get_firebase_user,
    require_role,
    set_user_repository,
)
from app.main import create_app
from app.modules.cron.service import set_cron_service
from app.agents.doctor_match import set_doctor_match_service
from app.agents.guardian_alert import set_guardian_alert_agent
from app.agents.llm.factory import set_llm_provider
from app.agents.orchestrator import set_orchestrator
from app.agents.registry import set_tool_registry
from app.agents.tools.medicine_tools import set_interaction_entries_provider
from app.agents.triage import set_triage_agent
from app.modules.appointment.repository import set_appointment_repository
from app.modules.appointment.service import set_appointment_service
from app.modules.chat.repository import set_chat_repository
from app.modules.chat.service import set_chat_service
from app.modules.doctor.repository import set_doctor_repository
from app.modules.doctor.service import set_doctor_service
from app.modules.guardian.repository import set_guardian_repository
from app.modules.guardian.service import set_guardian_service
from app.modules.medicine.repository import set_medicine_repository
from app.modules.medicine.service import set_medicine_service
from app.modules.notification.repository import set_fcm_token_repository
from app.modules.notification.service import set_notification_service
from app.modules.pdf.renderer import set_pdf_renderer
from app.modules.pdf.repository import set_pdf_repository
from app.modules.pdf.service import set_pdf_service
from app.modules.prescription.repository import set_prescription_repository
from app.modules.prescription.service import set_prescription_service
from app.modules.readings.repository import set_reading_repository
from app.modules.readings.service import set_reading_service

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
    def __init__(
        self,
        doc_id: str,
        data: dict[str, Any] | None,
        reference: Any = None,
    ) -> None:
        self.id = doc_id
        self._data = data
        self.reference = reference

    @property
    def exists(self) -> bool:
        return self._data is not None

    def to_dict(self) -> dict[str, Any] | None:
        return dict(self._data) if self._data is not None else None


class FakeQuery:
    def __init__(self, items: list[FakeDocSnapshot]) -> None:
        self.items = list(items)

    def where(
        self,
        field: str | None = None,
        op: str | None = None,
        val: Any = None,
        *,
        filter: Any = None,
    ) -> "FakeQuery":
        if filter is not None:
            field = getattr(filter, "field_path", None)
            op = getattr(filter, "op_string", "==")
            val = getattr(filter, "value", None)
        filtered = []
        for doc in self.items:
            data = doc.to_dict() or {}
            doc_val = data.get(field)
            if op == "==" and doc_val == val:
                filtered.append(doc)
            elif op == "!=" and doc_val != val:
                filtered.append(doc)
            elif op == "<" and doc_val is not None:
                if doc_val < val:
                    filtered.append(doc)
            elif op == "<=" and doc_val is not None:
                if doc_val <= val:
                    filtered.append(doc)
            elif op == ">" and doc_val is not None:
                if doc_val > val:
                    filtered.append(doc)
            elif op == ">=" and doc_val is not None:
                if doc_val >= val:
                    filtered.append(doc)
        return FakeQuery(filtered)

    def order_by(self, field: str, direction: Any = None) -> "FakeQuery":
        def key_func(doc: FakeDocSnapshot) -> Any:
            d = doc.to_dict() or {}
            val = d.get(field)
            return val if val is not None else ""

        reverse = str(direction).upper() in ("DESCENDING", "DESC")
        return FakeQuery(sorted(self.items, key=key_func, reverse=reverse))

    def limit(self, count: int) -> "FakeQuery":
        return FakeQuery(self.items[:count])

    def stream(self):
        for item in self.items:
            yield item

    def get(self, *args: Any, **kwargs: Any):
        return list(self.items)


class FakeDocRef:
    def __init__(
        self,
        store: dict[str, dict[str, Any]],
        collection_name: str,
        doc_id: str,
        parent: Any = None,
    ) -> None:
        self.store = store
        self.collection_name = collection_name
        self.id = doc_id
        self.parent = parent
        self.path = f"{collection_name}/{doc_id}"

    def collection(self, subcollection_name: str) -> "FakeCollectionRef":
        sub_path = f"{self.collection_name}/{self.id}/{subcollection_name}"
        return FakeCollectionRef(self.store, sub_path, parent=self)

    def get(self, *args: Any, **kwargs: Any) -> FakeDocSnapshot:
        col = self.store.get(self.collection_name, {})
        data = col.get(self.id)
        return FakeDocSnapshot(self.id, data, reference=self)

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

    def delete(self) -> None:
        if self.collection_name in self.store:
            self.store[self.collection_name].pop(self.id, None)


class FakeCollectionRef:
    def __init__(
        self,
        store: dict[str, dict[str, Any]],
        collection_name: str,
        parent: Any = None,
    ) -> None:
        self.store = store
        self.collection_name = collection_name
        self.id = collection_name.split("/")[-1]
        self.parent = parent

    def document(self, doc_id: str | None = None) -> FakeDocRef:
        if not doc_id:
            import uuid
            doc_id = uuid.uuid4().hex[:12]
        return FakeDocRef(self.store, self.collection_name, doc_id, parent=self)

    def where(
        self,
        field: str | None = None,
        op: str | None = None,
        val: Any = None,
        *,
        filter: Any = None,
    ) -> FakeQuery:
        col_docs = self.store.get(self.collection_name, {})
        snapshots = [
            FakeDocSnapshot(
                doc_id,
                data,
                reference=FakeDocRef(self.store, self.collection_name, doc_id, parent=self),
            )
            for doc_id, data in col_docs.items()
        ]
        query = FakeQuery(snapshots)
        return query.where(field, op, val, filter=filter)

    def order_by(self, field: str, direction: Any = None) -> FakeQuery:
        col_docs = self.store.get(self.collection_name, {})
        snapshots = [
            FakeDocSnapshot(
                doc_id,
                data,
                reference=FakeDocRef(self.store, self.collection_name, doc_id, parent=self),
            )
            for doc_id, data in col_docs.items()
        ]
        query = FakeQuery(snapshots)
        return query.order_by(field, direction)

    def limit(self, count: int) -> FakeQuery:
        col_docs = self.store.get(self.collection_name, {})
        snapshots = [
            FakeDocSnapshot(
                doc_id,
                data,
                reference=FakeDocRef(self.store, self.collection_name, doc_id, parent=self),
            )
            for doc_id, data in col_docs.items()
        ]
        query = FakeQuery(snapshots)
        return query.limit(count)

    def stream(self):
        col_docs = self.store.get(self.collection_name, {})
        for doc_id, data in col_docs.items():
            yield FakeDocSnapshot(
                doc_id,
                data,
                reference=FakeDocRef(self.store, self.collection_name, doc_id, parent=self),
            )

    def get(self):
        return list(self.stream())


class FakeTransaction:
    def __init__(
        self,
        store: dict[str, dict[str, Any]],
        lock: Any = None,
    ) -> None:
        self.store = store
        self._lock = lock
        self._locked = False
        self._id = b"fake-tx"
        self._read_only = False
        self._max_attempts = 1

    def _clean_up(self) -> None:
        if self._locked and self._lock is not None:
            self._locked = False
            self._lock.release()

    def _begin(self, **kwargs: Any) -> None:
        if self._lock is not None and not self._locked:
            self._lock.acquire()
            self._locked = True

    def _commit(self) -> None:
        if self._locked and self._lock is not None:
            self._locked = False
            self._lock.release()

    def _rollback(self) -> None:
        if self._locked and self._lock is not None:
            self._locked = False
            self._lock.release()

    def get(self, ref: Any, *args: Any, **kwargs: Any) -> Any:
        return ref.get(*args, **kwargs)

    def set(self, ref: Any, data: dict[str, Any], merge: bool = False) -> None:
        ref.set(data, merge=merge)

    def update(self, ref: Any, data: dict[str, Any]) -> None:
        ref.update(data)

    def delete(self, ref: Any) -> None:
        ref.delete()


class FakeFirestore:
    def __init__(self) -> None:
        self.store: dict[str, dict[str, Any]] = {}
        self._tx_lock = threading.Lock()

    def collection(self, collection_name: str) -> FakeCollectionRef:
        return FakeCollectionRef(self.store, collection_name)

    def collection_group(self, collection_id: str) -> FakeQuery:
        snapshots: list[FakeDocSnapshot] = []
        for col_name, docs_dict in self.store.items():
            if col_name == collection_id or col_name.endswith(f"/{collection_id}"):
                parts = col_name.split("/")
                parent_doc_ref = None
                if len(parts) >= 3 and parts[0] == "users":
                    user_id = parts[1]
                    user_col_ref = FakeCollectionRef(self.store, "users")
                    parent_doc_ref = FakeDocRef(self.store, "users", user_id, parent=user_col_ref)
                col_ref = FakeCollectionRef(self.store, col_name, parent=parent_doc_ref)
                for doc_id, data in docs_dict.items():
                    doc_ref = FakeDocRef(self.store, col_name, doc_id, parent=col_ref)
                    snapshots.append(FakeDocSnapshot(doc_id, data, reference=doc_ref))
        return FakeQuery(snapshots)

    def transaction(self) -> FakeTransaction:
        return FakeTransaction(self.store, lock=self._tx_lock)


@pytest.fixture
def fake_db(monkeypatch: pytest.MonkeyPatch) -> Generator[FakeFirestore, None, None]:
    """Provide clean FakeFirestore instance."""
    monkeypatch.setenv("MISSED_GRACE_MINUTES", "30")
    monkeypatch.setenv("DOSE_EARLY_WINDOW_MINUTES", "60")
    monkeypatch.setenv("PRE_ALERT_MINUTES", "10")
    monkeypatch.setenv("EMERGENCY_ALERT_COOLDOWN_MINUTES", "10")
    monkeypatch.setenv("LLM_PROVIDER", "")
    monkeypatch.setenv("LLM_API_KEY", "")
    monkeypatch.setenv("LLM_MODEL", "")
    get_settings.cache_clear()
    db = FakeFirestore()
    set_firestore_client(db)
    yield db
    set_firestore_client(None)
    set_user_repository(None)
    set_fcm_token_repository(None)
    set_medicine_repository(None)
    set_medicine_service(None)
    set_guardian_repository(None)
    set_guardian_service(None)
    set_notification_service(None)
    set_reading_repository(None)
    set_reading_service(None)
    set_cron_service(None)
    set_guardian_alert_agent(None)
    set_llm_provider(None)
    set_orchestrator(None)
    set_tool_registry(None)
    set_interaction_entries_provider(None)
    set_triage_agent(None)
    set_chat_repository(None)
    set_chat_service(None)
    set_doctor_repository(None)
    set_doctor_service(None)
    set_doctor_match_service(None)
    set_appointment_repository(None)
    set_appointment_service(None)
    set_pdf_repository(None)
    set_pdf_renderer(None)
    set_pdf_service(None)
    set_prescription_repository(None)
    set_prescription_service(None)
    get_settings.cache_clear()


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
