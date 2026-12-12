import json
from pathlib import Path

from scripts.check_indexes import (
    find_missing_indexes,
    find_unused_indexes,
    load_indexes,
    needs_composite_index,
    scan_backend_queries,
)

BACKEND_DIR = Path(__file__).resolve().parent.parent
REPO_ROOT = BACKEND_DIR.parent
APP_DIR = BACKEND_DIR / "app"
INDEXES_PATH = REPO_ROOT / "firestore.indexes.json"
FIREBASE_JSON_PATH = REPO_ROOT / "firebase.json"


def test_firestore_indexes_json_is_valid_structure() -> None:
    """firestore.indexes.json must be valid and contain only multi-field / collection-group indexes."""
    assert INDEXES_PATH.exists(), f"Missing {INDEXES_PATH}"
    data = load_indexes(INDEXES_PATH)

    assert isinstance(data.get("indexes"), list)
    assert isinstance(data.get("fieldOverrides"), list)
    assert len(data["indexes"]) > 0

    seen: set[tuple[str, str, tuple[tuple[str, str], ...]]] = set()
    for entry in data["indexes"]:
        col = entry.get("collectionGroup")
        scope = entry.get("queryScope")
        fields = entry.get("fields")

        assert isinstance(col, str) and col, f"Invalid collectionGroup: {entry}"
        assert scope in ("COLLECTION", "COLLECTION_GROUP"), f"Invalid queryScope: {entry}"
        assert isinstance(fields, list) and len(fields) >= 2, (
            f"Composite index must have >= 2 fields (Firestore rejects single-field entries): {entry}"
        )

        field_pairs: list[tuple[str, str]] = []
        for f in fields:
            fp = f.get("fieldPath")
            order = f.get("order")
            assert isinstance(fp, str) and fp, f"Invalid fieldPath in {entry}"
            assert order in ("ASCENDING", "DESCENDING"), f"Invalid order in {entry}"
            field_pairs.append((fp, order))

        sig = (col, scope, tuple(field_pairs))
        assert sig not in seen, f"Duplicate index definition: {entry}"
        seen.add(sig)


def test_all_repository_query_shapes_have_matching_indexes() -> None:
    """Every multi-field or collection-group query in backend/app/ must have a matching index."""
    shapes = scan_backend_queries(APP_DIR)
    composite_sigs = {s.signature() for s in shapes if needs_composite_index(s)}
    assert len(composite_sigs) >= 13, (
        f"Expected at least 13 unique composite/collection-group query shapes, found {len(composite_sigs)}"
    )

    indexes_data = load_indexes(INDEXES_PATH)
    missing = find_missing_indexes(shapes, indexes_data)
    assert missing == [], (
        "Missing Firestore indexes for repository queries:\n"
        + "\n".join(f"  - {m.format_summary()} ({m.source_file}:{m.line_no})" for m in missing)
    )


def test_no_unused_indexes_in_firestore_indexes_json() -> None:
    """firestore.indexes.json should not carry stale or unreferenced index entries."""
    shapes = scan_backend_queries(APP_DIR)
    indexes_data = load_indexes(INDEXES_PATH)
    unused = find_unused_indexes(shapes, indexes_data)
    assert unused == [], f"Unused index entries in firestore.indexes.json: {unused}"


def test_firebase_json_only_configures_firestore_indexes() -> None:
    """firebase.json must only configure firestore.indexes (never firestore.rules)."""
    assert FIREBASE_JSON_PATH.exists(), f"Missing {FIREBASE_JSON_PATH}"
    config = json.loads(FIREBASE_JSON_PATH.read_text(encoding="utf-8"))
    assert config == {"firestore": {"indexes": "firestore.indexes.json"}}
    assert "rules" not in config.get("firestore", {})
