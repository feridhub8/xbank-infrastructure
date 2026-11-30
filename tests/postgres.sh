#!/bin/sh
# PostgreSQL tests. Run while the stack is up:
#   docker compose -f tests/docker-compose.yml run --rm tests
# After a restart, run with EXPECT_MARKER=1 to check that data survived.
set -u

HOST=postgres
fail=0

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; fail=1; }

# Server accepts connections
if pg_isready -h "$HOST" -p 5432 -q; then
  pass "server accepts connections"
else
  fail "server accepts connections"
fi

# Wrong password is refused
out=$(PGPASSWORD="wrong-$POSTGRES_PASSWORD" psql -h "$HOST" -U postgres -d postgres -tAc "select 1" 2>&1)
if echo "$out" | grep -q "password authentication failed"; then
  pass "wrong password is refused"
else
  fail "wrong password is refused (got: $out)"
fi

# keycloak user connects to keycloak database
if PGPASSWORD="$KEYCLOAK_DB_PASSWORD" psql -h "$HOST" -U keycloak -d keycloak -tAc "select 1" >/dev/null 2>&1; then
  pass "keycloak user connects to keycloak database"
else
  fail "keycloak user connects to keycloak database"
fi

# keycloak user has no access to other databases
out=$(PGPASSWORD="$KEYCLOAK_DB_PASSWORD" psql -h "$HOST" -U keycloak -d postgres -tAc "select 1" 2>&1)
if echo "$out" | grep -q "permission denied"; then
  pass "keycloak user has no access to other databases"
else
  fail "keycloak user has no access to other databases (got: $out)"
fi

# Data survives restarts: a marker row in the postgres maintenance database
su_psql() { PGPASSWORD="$POSTGRES_PASSWORD" psql -h "$HOST" -U postgres -d postgres -tAc "$1"; }
marker=$(su_psql "select count(*) from pg_tables where tablename = 'restart_marker'" 2>/dev/null)
if [ "$EXPECT_MARKER" = "1" ]; then
  if [ "$marker" = "1" ] && [ "$(su_psql 'select count(*) from restart_marker')" = "1" ]; then
    pass "data survives restart"
  else
    fail "data survives restart (marker missing)"
  fi
elif [ "$marker" != "1" ]; then
  if su_psql "create table restart_marker (created_at timestamptz default now()); insert into restart_marker default values" >/dev/null; then
    echo "INFO: restart marker created"
  else
    fail "create restart marker"
  fi
fi

exit $fail
