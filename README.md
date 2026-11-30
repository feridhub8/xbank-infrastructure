# xbank-infrastructure

Docker setup of the infrastructure tools used by XBank.

## Requirements

Every machine that runs the containers needs the shared Docker network:

```
docker network create xbank_network
```

## Setup

Each tool folder has a `.env.example`. Copy it to `.env` and fill in every value. `KC_DB_PASSWORD` in `keycloak/.env` must equal `KEYCLOAK_DB_PASSWORD` in `postgres/.env`.

```
cp postgres/.env.example postgres/.env
cp keycloak/.env.example keycloak/.env
```

## Start and stop

```
docker compose up -d --wait
docker compose down
```

`docker compose down -v` also deletes the data volumes.

## Tests

Run while the stack is up:

```
docker compose -f tests/docker-compose.yml run --rm tests
```

To check that data survives a restart:

```
docker compose -f tests/docker-compose.yml run --rm tests
docker compose down
docker compose up -d --wait
EXPECT_MARKER=1 docker compose -f tests/docker-compose.yml run --rm tests
```

## PostgreSQL

One server for all XBank databases, on port 5432. The port must be free on the host (stop any local PostgreSQL).

Users and databases are created by the one-shot `postgres-init` service, which runs `postgres/init/*.sh` on every start and creates only what is missing. Each application user can connect only to its own database.

| Database | Owner | Used by |
|---|---|---|
| `keycloak` | `keycloak` | Keycloak |

Changing a database password in `.env` later does not update the existing user: run `ALTER USER <user> WITH PASSWORD '...'`.

## Keycloak

Runs on port 8080 (admin console: http://localhost:8080). Admin credentials come from `keycloak/.env`.

| Realm | Environment |
|---|---|
| `xbank` | prod |
| `xbankDev` | dev and local |

Realms are imported from `keycloak/realms/` on the first start only. Once a realm exists, changes to its file are not applied.
