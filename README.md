# xbank-infrastructure

Shared infrastructure tools for the XBank project, run with Docker Compose. Tools are added one at a time.

Specs and changes for this repository live in the `xbank-specs` repository.

## Docker network

Every machine that runs the containers needs the shared Docker network. Create it once:

```bash
docker network create xbank_network
```

## Setup

Create `postgres/.env` from `postgres/.env.example` and fill in the admin user and password.

The password is applied only on the first start, when the data volume is empty. Changing it in `.env` later does not change it in the database.

## Start and stop

```bash
docker compose up -d --wait
docker compose down
```

`docker compose down` keeps the data. `docker compose down -v` deletes it permanently.

## PostgreSQL

| From | Address |
|---|---|
| A container on `xbank_network` | `postgres:5432` |
| The host machine | `localhost:5433` |

The host port accepts connections only from the machine itself.

Open a SQL prompt as the admin user:

```bash
docker compose exec postgres sh -c 'psql -U "$POSTGRES_USER"'
```

## Tests

The tests run in containers against the running server. The data test uses its own volume, so the real data is never touched.

```bash
docker compose -f tests/docker-compose.yml run --rm tests
docker compose -f tests/docker-compose.yml down -v
```

The first command runs the tests and exits with an error if one fails. The second removes the test containers and the test volume. Do not add `--remove-orphans` to either: it would also remove the running tools.

## Graphify

[Graphify](https://pypi.org/project/graphifyy/) builds a knowledge graph of this repo in `graphify-out/`, which is not committed. The `graphify` command must be on your `PATH`.

After cloning the repo:

1. Run `graphify hook install`.
2. Remove the `graphify-out/graph.json` rule it adds to `.gitattributes`, and delete the file if nothing else is left in it.
3. Run `/graphify` in Claude Code to build the graph.

The git hooks skip Markdown files. After changing them, run `/graphify --update`.
