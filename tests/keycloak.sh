#!/bin/sh
# Keycloak tests. Run while the stack is up:
#   docker compose -f tests/docker-compose.yml run --rm tests
set -u

BASE=http://keycloak:8080
fail=0

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; fail=1; }
status() { curl -s -o /dev/null -w '%{http_code}' "$1"; }

# Health ready
if curl -s http://keycloak:9000/health/ready | jq -e '.status == "UP"' >/dev/null; then
  pass "keycloak is ready"
else
  fail "keycloak is ready"
fi

# Both realms are available
for realm in xbank xbankDev; do
  issuer=$(curl -s "$BASE/realms/$realm/.well-known/openid-configuration" | jq -r '.issuer // empty')
  if [ "$issuer" = "$BASE/realms/$realm" ]; then
    pass "realm $realm is served"
  else
    fail "realm $realm is served (issuer: $issuer)"
  fi
done

# Unknown realm is not served
code=$(status "$BASE/realms/no-such-realm/.well-known/openid-configuration")
if [ "$code" = "404" ]; then
  pass "unknown realm returns 404"
else
  fail "unknown realm returns 404 (got $code)"
fi

# Admin can log in with credentials from .env
token=$(curl -s "$BASE/realms/master/protocol/openid-connect/token" \
  --data-urlencode grant_type=password \
  --data-urlencode client_id=admin-cli \
  --data-urlencode "username=$KC_BOOTSTRAP_ADMIN_USERNAME" \
  --data-urlencode "password=$KC_BOOTSTRAP_ADMIN_PASSWORD" | jq -r '.access_token // empty')
if [ -n "$token" ]; then
  pass "admin gets an access token"
else
  fail "admin gets an access token"
fi

exit $fail
