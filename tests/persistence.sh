#!/usr/bin/env bash
# Scenario: Container is replaced
# "write" stores a marker and stops the server; "read" finds it from a new container.
set -euo pipefail

export PGPASSWORD="$POSTGRES_PASSWORD"

docker-entrypoint.sh postgres &
server=$!

until pg_isready -q -h 127.0.0.1 -U "$POSTGRES_USER"; do
  kill -0 "$server" || { echo "FAIL: the server stopped during startup"; exit 1; }
  sleep 1
done

sql() {
  psql -h 127.0.0.1 -U "$POSTGRES_USER" -v ON_ERROR_STOP=1 -qAt -c "$1"
}

case "$1" in
  write)
    sql "DROP TABLE IF EXISTS marker"
    sql "CREATE TABLE marker AS SELECT 'kept' AS value"
    ;;
  read)
    [ "$(sql "SELECT value FROM marker")" = "kept" ] || { echo "FAIL: Container is replaced"; exit 1; }
    echo "PASS: Container is replaced"
    ;;
esac

kill -INT "$server"
wait "$server"
