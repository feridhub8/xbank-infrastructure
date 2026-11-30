#!/bin/sh
# Creates the keycloak user and database if they do not exist yet.
set -e

psql -v ON_ERROR_STOP=1 -v pw="$KEYCLOAK_DB_PASSWORD" <<'SQL'
SELECT format('CREATE USER keycloak WITH PASSWORD %L', :'pw')
WHERE NOT EXISTS (SELECT FROM pg_roles WHERE rolname = 'keycloak') \gexec

SELECT 'CREATE DATABASE keycloak OWNER keycloak'
WHERE NOT EXISTS (SELECT FROM pg_database WHERE datname = 'keycloak') \gexec

REVOKE ALL ON DATABASE keycloak FROM PUBLIC;
SQL
