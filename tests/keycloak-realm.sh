#!/bin/sh
# Realm config tests for xbank and xbankDev. Run after `docker compose run --rm keycloak-config`:
#   docker compose -f tests/docker-compose.yml run --rm tests
# Creates users named test-<random>@example.com and deletes them at the end.
# Keeps one restart-marker@example.com user per realm; with EXPECT_MARKER=1 it must already exist.
set -u

BASE=http://keycloak:8080
fail=0

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; fail=1; }

admin_token() {
  curl -s "$BASE/realms/master/protocol/openid-connect/token" \
    --data-urlencode grant_type=password --data-urlencode client_id=admin-cli \
    --data-urlencode "username=$KC_BOOTSTRAP_ADMIN_USERNAME" \
    --data-urlencode "password=$KC_BOOTSTRAP_ADMIN_PASSWORD" | jq -r '.access_token'
}

# admin METHOD PATH [JSON]: prints HTTP status, body goes to /tmp/body
admin() {
  if [ $# -ge 3 ]; then
    curl -s -o /tmp/body -w '%{http_code}' -X "$1" "$BASE/admin/realms$2" \
      -H "Authorization: Bearer $TOKEN" -H 'Content-Type: application/json' -d "$3"
  else
    curl -s -o /tmp/body -w '%{http_code}' -X "$1" "$BASE/admin/realms$2" -H "Authorization: Bearer $TOKEN"
  fi
}

user_id() { admin GET "/$1/users?exact=true&email=$2" >/dev/null; jq -r '.[0].id // empty' /tmp/body; }

create_user() { # realm email -> prints status
  admin POST "/$1/users" "{\"email\":\"$2\",\"firstName\":\"Test\",\"lastName\":\"User\",\"enabled\":true}"
}

set_password() { # realm id password -> prints status
  admin PUT "/$1/users/$2/reset-password" "{\"type\":\"password\",\"value\":\"$3\",\"temporary\":false}"
}

delete_test_users() {
  admin GET "/$1/users?search=test-&max=100" >/dev/null
  for id in $(jq -r '.[] | select(.email != null and (.email | test("^test-.*@example\\.com$"))) | .id' /tmp/body); do
    admin DELETE "/$1/users/$id" >/dev/null
  done
}

jwt_payload() {
  p=$(echo "$1" | cut -d. -f2 | tr '_-' '/+')
  while [ $(( ${#p} % 4 )) -ne 0 ]; do p="$p="; done
  echo "$p" | base64 -d 2>/dev/null
}

token_request() { # realm secret field=value... -> response body
  realm=$1; secret=$2; shift 2
  set -- --data-urlencode client_id=xbank-auth --data-urlencode "client_secret=$secret" "$@"
  curl -s -w '\n%{http_code}' "$BASE/realms/$realm/protocol/openid-connect/token" "$@"
}

TOKEN=$(admin_token)

for realm in xbank xbankDev; do
  if [ "$realm" = xbank ]; then secret=$XBANK_AUTH_CLIENT_SECRET; else secret=$XBANK_DEV_AUTH_CLIENT_SECRET; fi
  delete_test_users "$realm"
  run=$(head -c 6 /dev/urandom | od -An -tx1 | tr -d ' \n')
  email="test-$run@example.com"

  # Email is the username
  create_user "$realm" "$email" >/dev/null
  id=$(user_id "$realm" "$email")
  admin GET "/$realm/users/$id" >/dev/null
  if [ "$(jq -r '.username' /tmp/body)" = "$email" ]; then pass "$realm: username is the email"; else fail "$realm: username is the email"; fi

  # Duplicate email in other letter case is rejected
  upper=$(echo "$email" | tr 'a-z' 'A-Z')
  code=$(create_user "$realm" "$upper")
  if [ "$code" = 409 ]; then pass "$realm: duplicate email returns 409"; else fail "$realm: duplicate email returns 409 (got $code)"; fi

  # Password policy
  code=$(set_password "$realm" "$id" "abcdefgh")
  if [ "$code" = 400 ]; then pass "$realm: weak password rejected"; else fail "$realm: weak password rejected (got $code)"; fi
  code=$(set_password "$realm" "$id" "Abcdefg1")
  if [ "$code" = 204 ]; then pass "$realm: valid password accepted"; else fail "$realm: valid password accepted (got $code)"; fi

  # Password grant with the client secret
  resp=$(token_request "$realm" "$secret" --data-urlencode grant_type=password \
    --data-urlencode "username=$email" --data-urlencode password=Abcdefg1)
  body=$(echo "$resp" | sed '$d')
  access=$(echo "$body" | jq -r '.access_token // empty')
  refresh=$(echo "$body" | jq -r '.refresh_token // empty')
  if [ -n "$access" ] && [ -n "$refresh" ]; then pass "$realm: password grant returns tokens"; else fail "$realm: password grant returns tokens ($body)"; fi

  # Wrong client secret
  code=$(token_request "$realm" "wrong-$secret" --data-urlencode grant_type=password \
    --data-urlencode "username=$email" --data-urlencode password=Abcdefg1 | tail -1)
  if [ "$code" = 401 ]; then pass "$realm: wrong client secret returns 401"; else fail "$realm: wrong client secret returns 401 (got $code)"; fi

  # Access token lifetime
  life=$(jwt_payload "$access" | jq -r '.exp - .iat')
  if [ "$life" = 300 ]; then pass "$realm: access token lives 300 s"; else fail "$realm: access token lives 300 s (got $life)"; fi

  # Refresh token rotation: second use of the same refresh token is rejected
  first=$(token_request "$realm" "$secret" --data-urlencode grant_type=refresh_token --data-urlencode "refresh_token=$refresh" | tail -1)
  second=$(token_request "$realm" "$secret" --data-urlencode grant_type=refresh_token --data-urlencode "refresh_token=$refresh" | tail -1)
  if [ "$first" = 200 ] && [ "$second" = 400 ]; then pass "$realm: used refresh token is rejected"; else fail "$realm: used refresh token is rejected (first $first, second $second)"; fi

  # Service account can create users
  sa=$(token_request "$realm" "$secret" --data-urlencode grant_type=client_credentials | sed '$d' | jq -r '.access_token // empty')
  sa_email="test-$run-sa@example.com"
  code=$(curl -s -o /dev/null -w '%{http_code}' -X POST "$BASE/admin/realms/$realm/users" \
    -H "Authorization: Bearer $sa" -H 'Content-Type: application/json' \
    -d "{\"email\":\"$sa_email\",\"firstName\":\"Test\",\"lastName\":\"User\",\"enabled\":true}")
  if [ "$code" = 201 ]; then pass "$realm: service account creates a user"; else fail "$realm: service account creates a user (got $code)"; fi

  # Session limits
  admin GET "/$realm" >/dev/null
  if [ "$(jq -r '.ssoSessionIdleTimeout' /tmp/body)" = 1800 ] && [ "$(jq -r '.ssoSessionMaxLifespan' /tmp/body)" = 28800 ]; then
    pass "$realm: session idle 30 min, max 8 h"
  else
    fail "$realm: session idle 30 min, max 8 h"
  fi

  # Restart marker
  marker=$(user_id "$realm" restart-marker@example.com)
  if [ "${EXPECT_MARKER:-0}" = 1 ]; then
    if [ -n "$marker" ]; then pass "$realm: users survive restart"; else fail "$realm: users survive restart (marker missing)"; fi
  elif [ -z "$marker" ]; then
    create_user "$realm" restart-marker@example.com >/dev/null
    echo "INFO: $realm restart marker created"
  fi

  delete_test_users "$realm"
done

# Dev and prod realms have the same settings
settings() {
  admin GET "/$1" >/dev/null
  jq -S '{registrationEmailAsUsername, loginWithEmailAllowed, duplicateEmailsAllowed, passwordPolicy,
          accessTokenLifespan, ssoSessionIdleTimeout, ssoSessionMaxLifespan, revokeRefreshToken, refreshTokenMaxReuse}' /tmp/body > "/tmp/realm-$1.json"
  admin GET "/$1/clients?clientId=xbank-auth" >/dev/null
  jq -S '.[0] | {publicClient, clientAuthenticatorType, standardFlowEnabled, implicitFlowEnabled, directAccessGrantsEnabled, serviceAccountsEnabled}' /tmp/body > "/tmp/client-$1.json"
}
settings xbank
settings xbankDev
if cmp -s /tmp/realm-xbank.json /tmp/realm-xbankDev.json && cmp -s /tmp/client-xbank.json /tmp/client-xbankDev.json; then
  pass "xbank and xbankDev have the same settings"
else
  fail "xbank and xbankDev have the same settings"
  diff /tmp/realm-xbank.json /tmp/realm-xbankDev.json
  diff /tmp/client-xbank.json /tmp/client-xbankDev.json
fi

exit $fail
