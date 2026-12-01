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
docker compose up -d --wait                  # start the tools
docker compose run --rm keycloak-config      # apply the Keycloak realm config (see Keycloak below)
docker compose down
```

Never use `--remove-orphans`: all XBank compose files share the project name `xbank`, so it would stop the other repos' containers.

`docker compose down -v` also deletes the data volumes.

## Tests

Run while the stack is up:

```
docker compose -f tests/docker-compose.yml run --rm tests
```

Run them after `docker compose run --rm keycloak-config`. The realm tests create `test-*@example.com` users and delete them at the end; each realm keeps one `restart-marker@example.com` user.

To check that data survives a restart:

```
docker compose -f tests/docker-compose.yml run --rm tests
docker compose down
docker compose up -d --wait
docker compose run --rm keycloak-config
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

Realm settings live in `keycloak/config/<realm>.yaml` and are applied by `docker compose run --rm keycloak-config` ([keycloak-config-cli](https://github.com/adorsys/keycloak-config-cli)). Run it after every start and after changing a file: it creates missing realms and updates existing ones without touching their users. Settings changed by hand in the admin console are overwritten the next time it runs.

The two realm files must stay identical except `realm` and the client secret; a test checks this.

Each realm has:

- email as username, one account per email;
- password policy: at least 8 characters, one upper case, one lower case, one digit, not equal to the email;
- access token 5 minutes, session idle 30 minutes, session max 8 hours, refresh token rotation;
- confidential client `xbank-auth` (used by xbank-ms-auth): password grant and refresh, service account that can manage users.

Client secrets come from `keycloak/.env`: `XBANK_AUTH_CLIENT_SECRET` (realm `xbank`) and `XBANK_DEV_AUTH_CLIENT_SECRET` (realm `xbankDev`). xbank-ms-auth needs the same value.
