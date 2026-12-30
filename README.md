# xbank-infrastructure

Shared infrastructure tools for the XBank project, run with Docker Compose. Tools are added one at a time.

Specs and changes for this repository live in the `xbank-specs` repository.

## Docker network

Every machine that runs the containers needs the shared Docker network. Create it once:

```bash
docker network create xbank_network
```

## Graphify

[Graphify](https://pypi.org/project/graphifyy/) builds a knowledge graph of this repo in `graphify-out/`, which is not committed. The `graphify` command must be on your `PATH`.

After cloning the repo:

1. Run `graphify hook install`.
2. Remove the `graphify-out/graph.json` rule it adds to `.gitattributes`, and delete the file if nothing else is left in it.
3. Run `/graphify` in Claude Code to build the graph.

The git hooks skip Markdown files. After changing them, run `/graphify --update`.
