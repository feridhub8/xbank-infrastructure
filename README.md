# xbank-infrastructure

Docker setup of the infrastructure tools used by XBank.

## Requirements

Every machine that runs the containers needs the shared Docker network:

```
docker network create xbank_network
```

## Setup

Each tool folder has a `.env.example`. Copy it to `.env` and fill in every value:

```
cp postgres/.env.example postgres/.env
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
