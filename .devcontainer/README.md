# Dockerized claude for workspace or project folders bundling ruby, rails and claude

## Building the container image

The image is built by Docker Compose (the `app` service in
`.devcontainer/docker-compose.yml` builds `Dockerfile` and tags it
`claude-isolated-env:local`). Run all commands from the **project root**, not from
`.devcontainer/`.

Opening the folder in a devcontainer client builds everything automatically and
writes `.devcontainer/.env` for you (its `initializeCommand` stores the project
folder name as `PROJECT_DIR`, which the compose file uses for the workspace mount;
the file is gitignored). When you call Docker Compose by hand, create that file
first:

```bash
echo "PROJECT_DIR=$(basename "$PWD")" > .devcontainer/.env
docker compose -f .devcontainer/docker-compose.yml build --progress=plain app
```

Add `--no-cache` to force a full rebuild. To start everything (app, postgres,
redis) by hand:

```bash
docker compose -f .devcontainer/docker-compose.yml up -d
docker compose -f .devcontainer/docker-compose.yml exec app bash
docker compose -f .devcontainer/docker-compose.yml down   # stop; add -v to also drop the postgres volume
```

Plain `docker build -t claude-isolated-env:local -f .devcontainer/Dockerfile .devcontainer`
still works too (the build context is the `.devcontainer` folder).

## Purging everything and rebuilding from scratch

Use this when the image, the build cache or the database volume look stale (e.g.
after changing the Dockerfile's Ruby/Node versions or the postgres/redis images).
Run from the project root, outside the container (on the host), and close the
devcontainer window first:

```bash
# 1. Stop and remove the containers, the compose network and the postgres volume
docker compose -f .devcontainer/docker-compose.yml down -v --remove-orphans

# 2. Remove the locally built image and the build cache
docker image rm claude-isolated-env:local
docker builder prune -f

# 3. Rebuild without cache, re-pulling the base images (postgres, redis, node, ...)
echo "PROJECT_DIR=$(basename "$PWD")" > .devcontainer/.env
docker compose -f .devcontainer/docker-compose.yml build --no-cache --pull app
docker compose -f .devcontainer/docker-compose.yml pull postgres redis
```

Notes:

- `down -v` deletes the postgres data; that is fine, `post-create.sh` recreates and
  loads the test database on the next start.
- `docker builder prune -f` clears the build cache of *all* projects on your Docker
  host. Skip it if that matters to you; `--no-cache` already ignores the cache for
  this build.
- Avoid `docker compose down --rmi all` here: it would also delete the shared
  `postgres` and `redis` images other projects may use.
- The workspace is a bind mount, so gitignored files in the project folder survive
  a purge. To regenerate them delete `config/database.yml`, `config/secrets.yml`
  and `.devcontainer/.env` too; `post-create.sh` writes them again.
- With a devcontainer client use *Dev Containers: Rebuild Container Without Cache*
  after steps 1 and 2, or on the command line
  `devcontainer up --workspace-folder . --remove-existing-container --build-no-cache`.
- Rebuild the container (not just restart) after any change to `Dockerfile`,
  `docker-compose.yml` or `devcontainer.json`.

## Testing the image

```bash
docker compose -f .devcontainer/docker-compose.yml run --rm --no-deps app bash -c \
'whoami && ruby -v && rails -v && npm -v && claude -v'
```

```bash
node
ruby 3.3.7 (2025-01-15 revision be31f993d7) [aarch64-linux]
Rails 8.1.4.1
10.9.9
2.1.334 (Claude Code)
```

## Running the specs inside the devcontainer

`devcontainer.json` now uses `docker-compose.yml`, which starts the workspace
(`app`) next to `postgres` (17.2, as in the project compose file) and `redis`.
After the container is (re)built, `post-create.sh` installs the Ruby from
`.ruby-version`, writes a test-only `config/database.yml` and `config/secrets.yml`
(both gitignored, never overwritten if present), runs `bundle install` and loads
the schema. Afterwards an agent can simply run:

```bash
bundle exec rspec
```

The env vars `REDIS_URL`, `DB_HOST`, `DB_USERNAME` and `DB_PASSWORD` point at the
sidecar services. Rebuild the container (not just restart) to pick up changes.
