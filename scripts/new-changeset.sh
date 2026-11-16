#!/bin/sh
# Sinh file changeset mới (Liquibase XML, SQL thuần trong <sql>), kèm sẵn precondition + rollback.
#
#   scripts/new-changeset.sh <database> create-table <table>
#   scripts/new-changeset.sh <database> add-column   <table> <column> <type>
#
# <database> = name trong postgres/databases.yaml của repo terraform-platform (vd: campaign).
# Sửa phần SQL cho đúng, nhưng giữ <preConditions> và <rollback> (scripts/lint.py bắt buộc).
#
# Quy ước SQL trong <sql>:
#   - SQL thuần, KHÔNG bọc <![CDATA[ ]]>. Chỉ "<" và "&" phải viết &lt; / &amp; (hiếm khi cần trong DDL).
#   - KHÔNG constraint: không PRIMARY KEY / FOREIGN KEY / CHECK / UNIQUE / DEFAULT. Tra cứu → CREATE INDEX thường.
#   - Kiểu cột theo annotation của entity: String (kể cả enum lưu String) → varchar(<length>, mặc định 255),
#     NOT NULL khi @Column(nullable = false), BigDecimal → numeric(38,2), Instant → timestamptz, LocalDate → date.
set -eu

usage() { sed -n '4,5p' "$0" | sed 's/^# *//'; exit 1; }
[ $# -ge 3 ] || usage

db=$1 kind=$2 table=$3
dir="changelog/$db"
id="$(date -u +%Y%m%d%H%M%S)-$kind-$table"
author=$(git config user.name 2>/dev/null || echo unknown)

head='<?xml version="1.0" encoding="UTF-8"?>
<databaseChangeLog
        xmlns="http://www.liquibase.org/xml/ns/dbchangelog"
        xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance"
        xsi:schemaLocation="http://www.liquibase.org/xml/ns/dbchangelog
            https://www.liquibase.org/xml/ns/dbchangelog/dbchangelog-latest.xsd">'

if [ ! -f "$dir/db.changelog-master.xml" ]; then
  mkdir -p "$dir/changes"
  cat > "$dir/db.changelog-master.xml" <<EOF
$head

    <!-- Chạy mọi file trong changes/ theo thứ tự tên file (prefix timestamp). -->
    <includeAll path="changes/" relativeToChangelogFile="true"/>
</databaseChangeLog>
EOF
  echo "Đã tạo $dir/db.changelog-master.xml"
fi

case "$kind" in
  create-table)
    file="$dir/changes/$id.xml"
    cat > "$file" <<EOF
$head

    <changeSet id="$id" author="$author">
        <comment>TODO mô tả bảng $table</comment>
        <preConditions onFail="MARK_RAN">
            <not><tableExists tableName="$table"/></not>
        </preConditions>

        <sql>
            CREATE TABLE $table (
                id         uuid        NOT NULL,
                -- TODO cột nghiệp vụ (theo @Column của entity)
                created_at timestamptz NOT NULL,
                created_by uuid,
                updated_at timestamptz NOT NULL,
                updated_by uuid
            );
            CREATE INDEX idx_${table}_id ON $table (id);
        </sql>

        <rollback>
            <sql>DROP TABLE $table;</sql>
        </rollback>
    </changeSet>
</databaseChangeLog>
EOF
    ;;
  add-column)
    [ $# -eq 5 ] || usage
    column=$4 type=$5
    id="$id-$column"
    file="$dir/changes/$id.xml"
    cat > "$file" <<EOF
$head

    <changeSet id="$id" author="$author">
        <preConditions onFail="MARK_RAN">
            <not><columnExists tableName="$table" columnName="$column"/></not>
        </preConditions>

        <sql>
            ALTER TABLE $table ADD COLUMN $column $type;
        </sql>

        <rollback>
            <sql>ALTER TABLE $table DROP COLUMN $column;</sql>
        </rollback>
    </changeSet>
</databaseChangeLog>
EOF
    ;;
  *) usage ;;
esac

echo "Đã tạo $file"
