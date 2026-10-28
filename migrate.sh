#!/bin/sh
# Chạy "liquibase update" cho từng thư mục changelog/<name>/ vào database <name>_<ENV>,
# đăng nhập bằng role <name>_<ENV> (password lấy từ Secret db-passwords, key = <name>).
#
# Env bắt buộc: ENV, PGHOST. Tuỳ chọn: PGPORT (5432), LIQUIBASE_COMMAND (update).
set -eu

: "${ENV:?}" "${PGHOST:?}"
PGPORT=${PGPORT:-5432}
SECRETS_DIR=${SECRETS_DIR:-/secrets/db-passwords}
COMMAND=${LIQUIBASE_COMMAND:-update}

cd /liquibase/changelog
for dir in */; do
  name=${dir%/}
  db="${name}_${ENV}"
  [ -s "$SECRETS_DIR/$name" ] || { echo "Thiếu password cho $name ($SECRETS_DIR/$name)"; exit 1; }

  echo "===== $db: liquibase $COMMAND"
  liquibase \
    --search-path=/liquibase/changelog \
    --changelog-file="$name/db.changelog-master.yaml" \
    --url="jdbc:postgresql://$PGHOST:$PGPORT/$db" \
    --username="$db" \
    --password="$(cat "$SECRETS_DIR/$name")" \
    "$COMMAND"
done
