#!/bin/sh
# Sinh file changeset mới, đã kèm sẵn precondition kiểm tra tồn tại.
#
#   scripts/new-changeset.sh <database> create-table <table>
#   scripts/new-changeset.sh <database> add-column   <table> <column> <type>
#
# <database> = name trong postgres/databases.yaml của repo terraform-platform (vd: business).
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
    cat > "$dir/changes/$id.yaml" <<EOF
databaseChangeLog:
  - changeSet:
      id: $id
      author: $author
      preConditions:
        - onFail: MARK_RAN
        - not:
            - tableExists:
                tableName: $table
      changes:
        - createTable:
            tableName: $table
            columns:
              - column:
                  name: id
                  type: bigint
                  autoIncrement: true
                  constraints:
                    primaryKey: true
                    nullable: false
              - column:
                  name: created_at
                  type: timestamptz
                  defaultValueComputed: now()
                  constraints:
                    nullable: false
EOF
    ;;
  add-column)
    [ $# -eq 5 ] || usage
    column=$4 type=$5
    cat > "$dir/changes/$id-$column.yaml" <<EOF
databaseChangeLog:
  - changeSet:
      id: $id-$column
      author: $author
      preConditions:
        - onFail: MARK_RAN
        - tableExists:
            tableName: $table
        - not:
            - columnExists:
                tableName: $table
                columnName: $column
      changes:
        - addColumn:
            tableName: $table
            columns:
              - column:
                  name: $column
                  type: $type
EOF
    id="$id-$column"
    ;;
  *) usage ;;
esac

echo "Đã tạo $dir/changes/$id.yaml"
