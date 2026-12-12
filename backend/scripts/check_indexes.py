"""Static AST audit of Firestore query shapes in backend/app against firestore.indexes.json."""

from __future__ import annotations

import ast
from dataclasses import dataclass
import json
from pathlib import Path
import sys
from typing import Any

EQUALITY_OPS = {"==", "in"}
RANGE_OPS = {"<", "<=", ">", ">=", "!=", "not-in"}


@dataclass(frozen=True)
class QueryShape:
    """Normalized Firestore query shape extracted from Python AST."""

    collection: str
    scope: str  # "COLLECTION" or "COLLECTION_GROUP"
    eq_fields: frozenset[str]
    range_fields: frozenset[str]
    order_by: tuple[tuple[str, str], ...]
    source_file: str = ""
    func_name: str = ""
    line_no: int = 0

    def signature(self) -> tuple[Any, ...]:
        """Return canonical deduplication key ignoring source location."""
        return (
            self.collection,
            self.scope,
            self.eq_fields,
            self.range_fields,
            self.order_by,
        )

    def distinct_fields(self) -> set[str]:
        """All distinct field names participating in filters or ordering."""
        return set(self.eq_fields) | set(self.range_fields) | {f for f, _ in self.order_by}

    def format_summary(self) -> str:
        """Human-readable representation of this query shape."""
        parts: list[str] = []
        for f in sorted(self.eq_fields):
            parts.append(f"{f} == ?")
        for f in sorted(self.range_fields):
            parts.append(f"{f} <range>")
        for f, d in self.order_by:
            parts.append(f"order_by({f} {d})")
        detail = ", ".join(parts) if parts else "(unfiltered)"
        return f"{self.collection} [{self.scope}]: {detail}"


def _resolve_string_values(node: ast.AST, env: dict[str, set[str]]) -> set[str]:
    """Resolve an AST expression to possible string field names."""
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        return {node.value}
    if isinstance(node, ast.Name):
        return set(env.get(node.id, set()))
    if isinstance(node, ast.IfExp):
        return _resolve_string_values(node.body, env) | _resolve_string_values(node.orelse, env)
    return set()


def _resolve_direction(node: ast.AST | None) -> str:
    """Resolve Firestore order_by direction to 'ASCENDING' or 'DESCENDING'."""
    if node is None:
        return "ASCENDING"
    if isinstance(node, ast.Constant) and isinstance(node.value, str):
        upper = node.value.upper()
        return "DESCENDING" if "DESC" in upper else "ASCENDING"
    if isinstance(node, ast.Attribute):
        return "DESCENDING" if "DESC" in node.attr.upper() else "ASCENDING"
    if isinstance(node, ast.Name):
        return "DESCENDING" if "DESC" in node.id.upper() else "ASCENDING"
    return "ASCENDING"


def _extract_collection_chain(
    node: ast.AST,
    helper_cols: dict[str, tuple[str, str]],
) -> tuple[str, str] | None:
    """Extract (collection_name, scope) if node builds a Firestore collection/group ref."""
    if not isinstance(node, ast.Call):
        return None
    func = node.func
    if not isinstance(func, ast.Attribute):
        return None

    if func.attr == "collection" and node.args:
        vals = _resolve_string_values(node.args[0], {})
        if len(vals) == 1:
            return (next(iter(vals)), "COLLECTION")
    if func.attr == "collection_group" and node.args:
        vals = _resolve_string_values(node.args[0], {})
        if len(vals) == 1:
            return (next(iter(vals)), "COLLECTION_GROUP")
    if (
        isinstance(func.value, ast.Name)
        and func.value.id == "self"
        and func.attr in helper_cols
    ):
        return helper_cols[func.attr]
    return None


def _extract_where_args(
    call: ast.Call, str_env: dict[str, set[str]]
) -> tuple[set[str], str] | None:
    """Extract (possible_fields, operator) from .where(...) call."""
    # Pattern 1: .where("field", "op", value)
    if len(call.args) >= 2 and not (
        isinstance(call.args[0], ast.Call)
        and isinstance(call.args[0].func, ast.Name)
        and call.args[0].func.id == "FieldFilter"
    ):
        fields = _resolve_string_values(call.args[0], str_env)
        ops = _resolve_string_values(call.args[1], str_env)
        if fields and len(ops) == 1:
            return fields, next(iter(ops))
        return None

    # Pattern 2: .where(filter=FieldFilter(...)) or .where(FieldFilter(...))
    filter_node: ast.AST | None = None
    if call.args:
        filter_node = call.args[0]
    else:
        for kw in call.keywords:
            if kw.arg == "filter":
                filter_node = kw.value
                break

    if (
        isinstance(filter_node, ast.Call)
        and isinstance(filter_node.func, ast.Name)
        and filter_node.func.id == "FieldFilter"
        and len(filter_node.args) >= 2
    ):
        fields = _resolve_string_values(filter_node.args[0], str_env)
        ops = _resolve_string_values(filter_node.args[1], str_env)
        if fields and len(ops) == 1:
            return fields, next(iter(ops))

    return None


def _extract_order_by_args(
    call: ast.Call, str_env: dict[str, set[str]]
) -> tuple[set[str], str] | None:
    """Extract (possible_fields, direction) from .order_by(...) call."""
    if not call.args:
        return None
    fields = _resolve_string_values(call.args[0], str_env)
    if not fields:
        return None
    dir_node: ast.AST | None = call.args[1] if len(call.args) >= 2 else None
    if dir_node is None:
        for kw in call.keywords:
            if kw.arg == "direction":
                dir_node = kw.value
                break
    return fields, _resolve_direction(dir_node)


def _dedup_shapes(shapes: set[QueryShape]) -> set[QueryShape]:
    """Deduplicate QueryShape instances in a variable state set by signature."""
    by_sig: dict[tuple[Any, ...], QueryShape] = {}
    for s in shapes:
        by_sig.setdefault(s.signature(), s)
    return set(by_sig.values())


class _FunctionQueryTracer:
    """Tracks per-variable query shapes across branches within a single function."""

    def __init__(
        self,
        rel_file: str,
        func_name: str,
        helper_cols: dict[str, tuple[str, str]],
    ) -> None:
        self.rel_file = rel_file
        self.func_name = func_name
        self.helper_cols = helper_cols
        self.emitted: list[QueryShape] = []

    def _eval_expr(
        self,
        node: ast.AST,
        q_env: dict[str, set[QueryShape]],
        s_env: dict[str, set[str]],
    ) -> set[QueryShape]:
        # Variable reference
        if isinstance(node, ast.Name):
            return set(q_env.get(node.id, set()))

        if not isinstance(node, ast.Call):
            return set()

        # Base collection / collection_group / helper method
        col_info = _extract_collection_chain(node, self.helper_cols)
        if col_info is not None:
            col_name, scope = col_info
            return {
                QueryShape(
                    collection=col_name,
                    scope=scope,
                    eq_fields=frozenset(),
                    range_fields=frozenset(),
                    order_by=(),
                    source_file=self.rel_file,
                    func_name=self.func_name,
                    line_no=node.lineno,
                )
            }

        func = node.func
        if not isinstance(func, ast.Attribute):
            return set()

        base_shapes = self._eval_expr(func.value, q_env, s_env)
        if not base_shapes:
            return set()

        method = func.attr
        if method == "document":
            # Single-document reference, not a collection query.
            return set()

        if method == "where":
            parsed = _extract_where_args(node, s_env)
            if not parsed:
                return base_shapes
            fields, op = parsed
            out: set[QueryShape] = set()
            for base in base_shapes:
                for field in fields:
                    eq = set(base.eq_fields)
                    rng = set(base.range_fields)
                    if op in EQUALITY_OPS:
                        eq.add(field)
                    elif op in RANGE_OPS:
                        rng.add(field)
                    out.add(
                        QueryShape(
                            collection=base.collection,
                            scope=base.scope,
                            eq_fields=frozenset(eq),
                            range_fields=frozenset(rng),
                            order_by=base.order_by,
                            source_file=self.rel_file,
                            func_name=self.func_name,
                            line_no=node.lineno,
                        )
                    )
            return _dedup_shapes(out)

        if method == "order_by":
            parsed = _extract_order_by_args(node, s_env)
            if not parsed:
                return base_shapes
            fields, direction = parsed
            out = set()
            for base in base_shapes:
                for field in fields:
                    out.add(
                        QueryShape(
                            collection=base.collection,
                            scope=base.scope,
                            eq_fields=base.eq_fields,
                            range_fields=base.range_fields,
                            order_by=base.order_by + ((field, direction),),
                            source_file=self.rel_file,
                            func_name=self.func_name,
                            line_no=node.lineno,
                        )
                    )
            return _dedup_shapes(out)

        if method in ("limit", "offset", "select", "start_after", "start_at", "end_at", "end_before"):
            return base_shapes

        if method in ("get", "stream"):
            self.emitted.extend(base_shapes)
            return set()

        return set()

    def _scan_expr_calls(
        self,
        node: ast.AST,
        q_env: dict[str, set[QueryShape]],
        s_env: dict[str, set[str]],
    ) -> None:
        """Scan an expression (e.g. a bare .get()/.stream() call) for executed queries."""
        self._eval_expr(node, q_env, s_env)

    def _visit_stmts(
        self,
        stmts: list[ast.stmt],
        q_env: dict[str, set[QueryShape]],
        s_env: dict[str, set[str]],
    ) -> tuple[dict[str, set[QueryShape]], dict[str, set[str]]]:
        for stmt in stmts:
            if isinstance(stmt, (ast.FunctionDef, ast.AsyncFunctionDef)):
                # Nested helper (e.g. _tx transaction callback) starts its own tracer,
                # inheriting local string bindings from outer scope.
                nested = _FunctionQueryTracer(
                    self.rel_file,
                    f"{self.func_name}.{stmt.name}",
                    self.helper_cols,
                )
                nested.run(stmt.body, dict(s_env))
                self.emitted.extend(nested.emitted)
                continue

            if isinstance(stmt, ast.Assign):
                for tgt in stmt.targets:
                    if isinstance(tgt, ast.Name):
                        str_vals = _resolve_string_values(stmt.value, s_env)
                        if str_vals:
                            s_env[tgt.id] = str_vals
                        shapes = self._eval_expr(stmt.value, q_env, s_env)
                        if shapes:
                            q_env[tgt.id] = shapes
                continue

            if isinstance(stmt, ast.AnnAssign) and isinstance(stmt.target, ast.Name) and stmt.value:
                str_vals = _resolve_string_values(stmt.value, s_env)
                if str_vals:
                    s_env[stmt.target.id] = str_vals
                shapes = self._eval_expr(stmt.value, q_env, s_env)
                if shapes:
                    q_env[stmt.target.id] = shapes
                continue

            if isinstance(stmt, ast.Expr):
                self._scan_expr_calls(stmt.value, q_env, s_env)
                continue

            if isinstance(stmt, ast.Return) and stmt.value is not None:
                self._scan_expr_calls(stmt.value, q_env, s_env)
                continue

            if isinstance(stmt, ast.If):
                q_true = {k: set(v) for k, v in q_env.items()}
                s_true = {k: set(v) for k, v in s_env.items()}
                q_true, s_true = self._visit_stmts(stmt.body, q_true, s_true)

                q_false = {k: set(v) for k, v in q_env.items()}
                s_false = {k: set(v) for k, v in s_env.items()}
                if stmt.orelse:
                    q_false, s_false = self._visit_stmts(stmt.orelse, q_false, s_false)

                # Merge states across true/false branches
                merged_q: dict[str, set[QueryShape]] = {}
                for k in set(q_true) | set(q_false):
                    merged_q[k] = _dedup_shapes(q_true.get(k, set()) | q_false.get(k, set()))
                q_env = merged_q

                merged_s: dict[str, set[str]] = {}
                for k in set(s_true) | set(s_false):
                    merged_s[k] = s_true.get(k, set()) | s_false.get(k, set())
                s_env = merged_s
                continue

            if isinstance(stmt, (ast.For, ast.AsyncFor, ast.While, ast.With, ast.AsyncWith)):
                q_env, s_env = self._visit_stmts(stmt.body, q_env, s_env)
                if hasattr(stmt, "orelse") and getattr(stmt, "orelse"):
                    q_env, s_env = self._visit_stmts(stmt.orelse, q_env, s_env)
                continue

            if isinstance(stmt, ast.Try):
                q_env, s_env = self._visit_stmts(stmt.body, q_env, s_env)
                for handler in stmt.handlers:
                    q_env, s_env = self._visit_stmts(handler.body, q_env, s_env)
                if stmt.orelse:
                    q_env, s_env = self._visit_stmts(stmt.orelse, q_env, s_env)
                if stmt.finalbody:
                    q_env, s_env = self._visit_stmts(stmt.finalbody, q_env, s_env)
                continue

        return q_env, s_env

    def run(
        self,
        stmts: list[ast.stmt],
        initial_strings: dict[str, set[str]] | None = None,
    ) -> list[QueryShape]:
        self._visit_stmts(stmts, {}, initial_strings or {})
        return self.emitted


def _collect_class_collection_helpers(cls_node: ast.ClassDef) -> dict[str, tuple[str, str]]:
    """Find helper methods on a class that return a bare collection/collection_group chain."""
    helpers: dict[str, tuple[str, str]] = {}
    for item in cls_node.body:
        if isinstance(item, (ast.FunctionDef, ast.AsyncFunctionDef)) and len(item.body) == 1:
            stmt = item.body[0]
            if isinstance(stmt, ast.Return) and stmt.value is not None:
                info = _extract_collection_chain(stmt.value, {})
                if info is not None:
                    helpers[item.name] = info
    return helpers


def scan_backend_queries(app_dir: Path) -> list[QueryShape]:
    """Scan all Python files under backend/app/ and return discovered Firestore QueryShapes."""
    shapes: list[QueryShape] = []
    for py_file in sorted(app_dir.rglob("*.py")):
        source = py_file.read_text(encoding="utf-8")
        tree = ast.parse(source, filename=str(py_file))
        rel_path = py_file.relative_to(app_dir.parent).as_posix()

        for node in tree.body:
            if isinstance(node, ast.ClassDef):
                helpers = _collect_class_collection_helpers(node)
                for item in node.body:
                    if isinstance(item, (ast.FunctionDef, ast.AsyncFunctionDef)):
                        tracer = _FunctionQueryTracer(
                            rel_path, f"{node.name}.{item.name}", helpers
                        )
                        shapes.extend(tracer.run(item.body))
            elif isinstance(node, (ast.FunctionDef, ast.AsyncFunctionDef)):
                tracer = _FunctionQueryTracer(rel_path, node.name, {})
                shapes.extend(tracer.run(node.body))

    return shapes


def needs_composite_index(shape: QueryShape) -> bool:
    """
    Return True if real Cloud Firestore requires (or recommends for multi-equality)
    an entry in firestore.indexes.json for this query shape.
    """
    if shape.scope == "COLLECTION_GROUP":
        return bool(shape.eq_fields or shape.range_fields or shape.order_by)
    return len(shape.distinct_fields()) >= 2


def shape_matches_index(shape: QueryShape, index_entry: dict[str, Any]) -> bool:
    """Check whether a QueryShape is satisfied by an entry in firestore.indexes.json."""
    if index_entry.get("collectionGroup") != shape.collection:
        return False
    if index_entry.get("queryScope") != shape.scope:
        return False

    raw_fields = index_entry.get("fields", [])
    index_fields = [
        (str(f.get("fieldPath", "")), str(f.get("order", "")))
        for f in raw_fields
    ]

    eq_set = set(shape.eq_fields)
    ordered_suffix: list[tuple[str, str | None]] = list(shape.order_by)
    ordered_names = {f for f, _ in ordered_suffix}
    for rf in sorted(shape.range_fields):
        if rf not in ordered_names:
            ordered_suffix.append((rf, None))

    expected_len = len(eq_set) + len(ordered_suffix)
    if len(index_fields) != expected_len:
        return False

    prefix_names = {name for name, _ in index_fields[: len(eq_set)]}
    if prefix_names != eq_set:
        return False

    for (_, idx_order) in index_fields[: len(eq_set)]:
        if idx_order not in ("ASCENDING", "DESCENDING"):
            return False

    actual_suffix = index_fields[len(eq_set) :]
    for (exp_name, exp_order), (act_name, act_order) in zip(ordered_suffix, actual_suffix):
        if exp_name != act_name:
            return False
        if exp_order is not None and exp_order != act_order:
            return False
        if act_order not in ("ASCENDING", "DESCENDING"):
            return False

    return True


def load_indexes(indexes_path: Path) -> dict[str, Any]:
    """Load and parse firestore.indexes.json."""
    return json.loads(indexes_path.read_text(encoding="utf-8"))


def find_missing_indexes(
    shapes: list[QueryShape], indexes_data: dict[str, Any]
) -> list[QueryShape]:
    """Return unique composite/collection-group QueryShapes lacking a matching index."""
    index_entries = indexes_data.get("indexes", [])
    seen_sigs: set[tuple[Any, ...]] = set()
    missing: list[QueryShape] = []
    for shape in shapes:
        if not needs_composite_index(shape):
            continue
        sig = shape.signature()
        if sig in seen_sigs:
            continue
        seen_sigs.add(sig)
        if not any(shape_matches_index(shape, idx) for idx in index_entries):
            missing.append(shape)
    return missing


def find_unused_indexes(
    shapes: list[QueryShape], indexes_data: dict[str, Any]
) -> list[dict[str, Any]]:
    """Return index entries in firestore.indexes.json not matched by any discovered query shape."""
    composite_shapes = [s for s in shapes if needs_composite_index(s)]
    unused: list[dict[str, Any]] = []
    for idx in indexes_data.get("indexes", []):
        if not any(shape_matches_index(s, idx) for s in composite_shapes):
            unused.append(idx)
    return unused


def main() -> int:
    backend_dir = Path(__file__).resolve().parent.parent
    repo_root = backend_dir.parent
    app_dir = backend_dir / "app"
    indexes_path = repo_root / "firestore.indexes.json"

    shapes = scan_backend_queries(app_dir)
    indexes_data = load_indexes(indexes_path)

    print(f"Scanned {app_dir}")
    print(f"Found {len(shapes)} Firestore query executions/branches:\n")

    single_field: dict[tuple[Any, ...], QueryShape] = {}
    composite: dict[tuple[Any, ...], list[QueryShape]] = {}
    for s in shapes:
        sig = s.signature()
        if needs_composite_index(s):
            composite.setdefault(sig, []).append(s)
        else:
            single_field.setdefault(sig, s)

    print("1) Single-field / unfiltered queries (automatic single-field indexes):")
    for s in sorted(single_field.values(), key=lambda x: (x.collection, x.format_summary())):
        print(f"   - {s.format_summary()}  [{s.source_file}:{s.line_no} {s.func_name}]")

    print("\n2) Composite & collection-group query shapes (must match firestore.indexes.json):")
    for sig in sorted(composite, key=lambda k: (k[0], k[1], str(k[2]), str(k[4]))):
        group = composite[sig]
        rep = group[0]
        matched = any(shape_matches_index(rep, idx) for idx in indexes_data.get("indexes", []))
        status = "OK" if matched else "MISSING"
        locs = ", ".join(f"{g.source_file}:{g.line_no}" for g in group)
        print(f"   [{status}] {rep.format_summary()}  ({locs})")

    missing = find_missing_indexes(shapes, indexes_data)
    unused = find_unused_indexes(shapes, indexes_data)

    print(
        f"\nSummary: {len(composite)} unique composite/collection-group shapes, "
        f"{len(indexes_data.get('indexes', []))} entries in firestore.indexes.json, "
        f"{len(missing)} missing, {len(unused)} unused."
    )

    if unused:
        print("\nUnused index entries in firestore.indexes.json:")
        for idx in unused:
            print(f"   - {idx}")

    if missing:
        print("\nMissing index entries:")
        for m in missing:
            print(f"   - {m.format_summary()} ({m.source_file}:{m.line_no})")
        return 1

    return 0


if __name__ == "__main__":
    sys.exit(main())
