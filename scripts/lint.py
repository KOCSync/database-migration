"""Kiểm tra changelog (Liquibase XML, SQL thuần trong <sql>) trước khi merge.

- Mỗi changelog/<db>/ phải có db.changelog-master.xml.
- Mỗi file changes/*.xml parse được, có ít nhất 1 <changeSet id author>, id không trùng trong 1 database.
- Mỗi <changeSet> BẮT BUỘC có <rollback> không rỗng (repo này là nguồn migration chạy trên server).
- SQL có CREATE TABLE x        → <preConditions onFail="MARK_RAN"><not><tableExists tableName="x"/>
  SQL có ALTER TABLE x ADD c   → <preConditions onFail="MARK_RAN"><not><columnExists tableName="x" columnName="c"/>
  để chạy lại (hoặc chạy trùng với bản local trong service) không lỗi.
"""

import re
import sys
import xml.etree.ElementTree as ET
from pathlib import Path

ROOT = Path("changelog")
NS = {"lb": "http://www.liquibase.org/xml/ns/dbchangelog"}
CREATE_TABLE = re.compile(r"\bCREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?([\w.]+)", re.I)
ADD_COLUMN = re.compile(r"\bALTER\s+TABLE\s+([\w.]+)\s+ADD\s+(?:COLUMN\s+)?(?!CONSTRAINT\b)(\w+)", re.I)
errors: list[str] = []


def text_of(elements):
    return "\n".join("".join(e.itertext()) for e in elements)


def check_changeset(path, cs, seen_ids):
    cs_id, author = cs.get("id"), cs.get("author")
    where = f"{path} (changeSet {cs_id})"
    if not cs_id or not author:
        errors.append(f"{where}: thiếu id hoặc author")
    if cs_id in seen_ids:
        errors.append(f"{where}: id trùng với {seen_ids[cs_id]}")
    seen_ids[cs_id] = path

    # XSD của Liquibase: validCheckSum → preConditions → tagDatabase → comment → các change.
    # Sai thứ tự thì Liquibase từ chối parse cả file ("Invalid content ... preConditions").
    tags = [c.tag.split("}")[-1] for c in cs if isinstance(c.tag, str)]
    if "preConditions" in tags and "comment" in tags and tags.index("preConditions") > tags.index("comment"):
        errors.append(f"{where}: <preConditions> phải đứng TRƯỚC <comment> (XSD Liquibase)")

    rollback = cs.find("lb:rollback", NS)
    if rollback is None or (not text_of([rollback]).strip() and len(rollback) == 0):
        errors.append(f"{where}: thiếu <rollback>")

    pre = cs.find("lb:preConditions", NS)
    mark_ran = pre is not None and pre.get("onFail") == "MARK_RAN"
    not_tables = {e.get("tableName", "").lower() for e in cs.findall("lb:preConditions/lb:not/lb:tableExists", NS)}
    not_columns = {(e.get("tableName", "").lower(), e.get("columnName", "").lower())
                   for e in cs.findall("lb:preConditions/lb:not/lb:columnExists", NS)}

    sql = re.sub(r"--[^\n]*", "", text_of(cs.findall("lb:sql", NS)))
    for table in CREATE_TABLE.findall(sql):
        name = table.split(".")[-1].lower()
        if not mark_ran or name not in not_tables:
            errors.append(f'{where}: CREATE TABLE {name} thiếu <preConditions onFail="MARK_RAN">'
                          f'<not><tableExists tableName="{name}"/>')
    for table, column in ADD_COLUMN.findall(sql):
        key = (table.split(".")[-1].lower(), column.lower())
        if not mark_ran or key not in not_columns:
            errors.append(f'{where}: ADD COLUMN {key[0]}.{key[1]} thiếu <preConditions onFail="MARK_RAN">'
                          f'<not><columnExists .../>')


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    dbs = [d for d in sorted(ROOT.iterdir()) if d.is_dir()] if ROOT.is_dir() else []
    if not dbs:
        errors.append("changelog/ chưa có database nào")

    for db in dbs:
        if not (db / "db.changelog-master.xml").is_file():
            errors.append(f"{db}: thiếu db.changelog-master.xml")
        seen_ids: dict[str, Path] = {}
        for path in sorted((db / "changes").glob("*")):
            if path.suffix != ".xml":
                errors.append(f"{path}: chỉ dùng file .xml (Liquibase XML changelog)")
                continue
            try:
                root = ET.parse(path).getroot()
            except ET.ParseError as e:
                errors.append(f"{path}: XML lỗi — {e}")
                continue
            changesets = root.findall("lb:changeSet", NS)
            if not changesets:
                errors.append(f"{path}: không có <changeSet> nào (thiếu namespace dbchangelog?)")
            for cs in changesets:
                check_changeset(path, cs, seen_ids)

    for e in errors:
        print(f"::error::{e}")
    print(f"lint: {len(dbs)} database, {len(errors)} lỗi")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
