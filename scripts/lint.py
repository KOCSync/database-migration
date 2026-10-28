"""Kiểm tra changelog trước khi merge.

- Mỗi changelog/<db>/ phải có db.changelog-master.yaml.
- id changeSet không trùng trong cùng 1 database.
- createTable phải có precondition  not: tableExists  (cùng tableName).
- addColumn   phải có precondition  not: columnExists (cùng tableName + columnName).
- Có precondition thì phải khai onFail (MARK_RAN/CONTINUE) để lần chạy lại không lỗi.
"""

import sys
from pathlib import Path

import yaml

ROOT = Path("changelog")
errors: list[str] = []


def negated(preconditions, kind):
    """Các điều kiện `kind` nằm bên trong `not:`."""
    found = []
    for item in preconditions:
        for cond in (item or {}).get("not", []) or []:
            if kind in (cond or {}):
                found.append(cond[kind])
    return found


def check_changeset(path, cs, seen_ids):
    cs_id = cs.get("id")
    where = f"{path} (changeSet {cs_id})"
    if not cs_id or not cs.get("author"):
        errors.append(f"{where}: thiếu id hoặc author")
    if cs_id in seen_ids:
        errors.append(f"{where}: id trùng với {seen_ids[cs_id]}")
    seen_ids[cs_id] = path

    pre = cs.get("preConditions") or []
    if pre and not any("onFail" in (p or {}) for p in pre):
        errors.append(f"{where}: preConditions thiếu onFail (nên dùng MARK_RAN)")

    for change in cs.get("changes") or []:
        if "createTable" in change:
            table = change["createTable"].get("tableName")
            if not any(c.get("tableName") == table for c in negated(pre, "tableExists")):
                errors.append(f"{where}: createTable {table} thiếu precondition not tableExists")
        if "addColumn" in change:
            table = change["addColumn"].get("tableName")
            for col in change["addColumn"].get("columns") or []:
                name = (col.get("column") or {}).get("name")
                if not any(
                    c.get("tableName") == table and c.get("columnName") == name
                    for c in negated(pre, "columnExists")
                ):
                    errors.append(f"{where}: addColumn {table}.{name} thiếu precondition not columnExists")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    dbs = [d for d in sorted(ROOT.iterdir()) if d.is_dir()] if ROOT.is_dir() else []
    if not dbs:
        errors.append("changelog/ chưa có database nào")

    for db in dbs:
        if not (db / "db.changelog-master.yaml").is_file():
            errors.append(f"{db}: thiếu db.changelog-master.yaml")
        seen_ids: dict[str, Path] = {}
        for path in sorted((db / "changes").glob("*.y*ml")):
            doc = yaml.safe_load(path.read_text(encoding="utf-8")) or {}
            for entry in doc.get("databaseChangeLog") or []:
                if "changeSet" in entry:
                    check_changeset(path, entry["changeSet"], seen_ids)

    for e in errors:
        print(f"::error::{e}")
    print(f"lint: {len(dbs)} database, {len(errors)} lỗi")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
