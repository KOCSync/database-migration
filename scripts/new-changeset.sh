#!/bin/sh
# Sinh file changeset SQL mới (Liquibase formatted SQL), kèm sẵn precondition + rollback.
#
#   scripts/new-changeset.sh <database> create-table <table>
#   scripts/new-changeset.sh <database> add-column   <table> <column> <type>
#
# <database> = name trong postgres/databases.yaml của repo terraform-platform (vd: campaign).
# Sửa phần SQL cho đúng, nhưng giữ --precondition và --rollback (scripts/lint.py bắt buộc).
set -eu

usage() { sed -n '4,5p' "$0" | sed 's/^# *//'; exit 1; }
[ $# -ge 3 ] || usage

db=$1 kind=$2 table=$3
dir="changelog/$db"
id="$(date -u +%Y%m%d%H%M%S)-$kind-$table"
author=$(git config user.name 2>/dev/null || echo unknown)

if [ ! -f "$dir/db.changelog-master.yaml" ]; then
  mkdir -p "$dir/changes"
  cat > "$dir/db.changelog-master.yaml" <<'EOF'
databaseChangeLog:
  - includeAll:
      path: changes/
      relativeToChangelogFile: true
EOF
  echo "Đã tạo $dir/db.changelog-master.yaml"
fi

case "$kind" in
  create-table)
    file="$dir/changes/$id.sql"
    cat > "$file" <<EOF
--liquibase formatted sql

--changeset $author:$id
--comment: TODO mô tả bảng $table
--preconditions onFail:MARK_RAN
--precondition-sql-check expectedResult:0 SELECT count(*) FROM information_schema.tables WHERE table_schema = current_schema() AND table_name = '$table'
CREATE TABLE $table (
    id          uuid        NOT NULL,
    -- TODO cột nghiệp vụ
    created_at  timestamptz NOT NULL DEFAULT now(),
    created_by  uuid,
    updated_at  timestamptz NOT NULL DEFAULT now(),
    updated_by  uuid,
    CONSTRAINT pk_$table PRIMARY KEY (id)
);
--rollback DROP TABLE $table;
EOF
    ;;
  add-column)
    [ $# -eq 5 ] || usage
    column=$4 type=$5
    id="$id-$column"
    file="$dir/changes/$id.sql"
    cat > "$file" <<EOF
--liquibase formatted sql

--changeset $author:$id
--preconditions onFail:MARK_RAN
--precondition-sql-check expectedResult:0 SELECT count(*) FROM information_schema.columns WHERE table_schema = current_schema() AND table_name = '$table' AND column_name = '$column'
ALTER TABLE $table ADD COLUMN $column $type;
--rollback ALTER TABLE $table DROP COLUMN $column;
EOF
    ;;
  *) usage ;;
esac

echo "Đã tạo $file"
