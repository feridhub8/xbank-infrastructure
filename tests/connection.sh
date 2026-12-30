#!/usr/bin/env bash
# Checks the running server over the network.
set -uo pipefail

failed=0

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1: $2"; failed=1; }

query() {
  PGPASSWORD="$3" PGCONNECT_TIMEOUT=5 psql -h "$1" -p "$2" -U "$POSTGRES_USER" -At -c "SELECT 1" 2>&1
}

expect_connection() {
  local output
  output="$(query "$2" "$3" "$POSTGRES_PASSWORD")"
  if [ "$output" = "1" ]; then pass "$1"; else fail "$1" "$output"; fi
}

expect_connection "Container connects with the admin credentials" postgres 5432
expect_connection "Connection through the host port" host.docker.internal 5433

output="$(query postgres 5432 "wrong-$POSTGRES_PASSWORD")"
case "$output" in
  *"password authentication failed"*) pass "Wrong password" ;;
  *) fail "Wrong password" "$output" ;;
esac

exit "$failed"
