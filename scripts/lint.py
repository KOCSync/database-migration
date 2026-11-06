"""Kiểm tra changelog (Liquibase formatted SQL) trước khi merge.

- Mỗi changelog/<db>/ phải có db.changelog-master.yaml.
- Mỗi file changes/*.sql bắt đầu bằng  --liquibase formatted sql.
- Mỗi changeset: có  --changeset <author>:<id>, id không trùng trong cùng 1 database.
- Mỗi changeset BẮT BUỘC có  --rollback  (repo này là nguồn migration chạy trên server).
- CREATE TABLE / ALTER TABLE ... ADD COLUMN phải có precondition kiểm tra tồn tại
  (--precondition-sql-check ... nhắc tới tên bảng/cột) + --preconditions onFail:MARK_RAN,
  để chạy lại (hoặc chạy trùng với bản local trong service) không lỗi.
"""

import re
import sys
from pathlib import Path

ROOT = Path("changelog")
HEADER = "--liquibase formatted sql"
CHANGESET = re.compile(r"^--changeset\s+([^:\s]+):(\S+)", re.M)
CREATE_TABLE = re.compile(r"\bCREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?([\w.]+)", re.I)
ADD_COLUMN = re.compile(r"\bALTER\s+TABLE\s+([\w.]+)\s+ADD\s+(?:COLUMN\s+)?(?!CONSTRAINT\b)(\w+)", re.I)
errors: list[str] = []


def check_changeset(path, author, cs_id, body, seen_ids):
    where = f"{path} (changeset {cs_id})"
    if cs_id in seen_ids:
        errors.append(f"{where}: id trùng với {seen_ids[cs_id]}")
    seen_ids[cs_id] = path

    lines = body.splitlines()
    sql = "\n".join(l for l in lines if not l.lstrip().startswith("--"))
    checks = " ".join(l for l in lines if l.startswith("--precondition-sql-check")).lower()
    has_mark_ran = any(l.startswith("--preconditions") and "onfail:mark_ran" in l.lower() for l in lines)

    if not any(l.startswith("--rollback") for l in lines):
        errors.append(f"{where}: thiếu --rollback")

    targets = [(t, None) for t in CREATE_TABLE.findall(sql)] + ADD_COLUMN.findall(sql)
    for table, column in targets:
        name = table.split(".")[-1].lower()
        what = f"{name}.{column}" if column else name
        if not has_mark_ran:
            errors.append(f"{where}: {what} thiếu --preconditions onFail:MARK_RAN")
        if f"'{name}'" not in checks or (column and f"'{column.lower()}'" not in checks):
            errors.append(f"{where}: {what} thiếu --precondition-sql-check kiểm tra tồn tại")


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    dbs = [d for d in sorted(ROOT.iterdir()) if d.is_dir()] if ROOT.is_dir() else []
    if not dbs:
        errors.append("changelog/ chưa có database nào")

    for db in dbs:
        if not (db / "db.changelog-master.yaml").is_file():
            errors.append(f"{db}: thiếu db.changelog-master.yaml")
        seen_ids: dict[str, Path] = {}
        for path in sorted((db / "changes").glob("*")):
            if path.suffix != ".sql":
                errors.append(f"{path}: chỉ dùng file .sql (Liquibase formatted SQL)")
                continue
            text = path.read_text(encoding="utf-8")
            if not text.lstrip().startswith(HEADER):
                errors.append(f"{path}: dòng đầu phải là '{HEADER}'")
            marks = list(CHANGESET.finditer(text))
            if not marks:
                errors.append(f"{path}: không có --changeset nào")
            for i, m in enumerate(marks):
                end = marks[i + 1].start() if i + 1 < len(marks) else len(text)
                check_changeset(path, m.group(1), m.group(2), text[m.start():end], seen_ids)

    for e in errors:
        print(f"::error::{e}")
    print(f"lint: {len(dbs)} database, {len(errors)} lỗi")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
