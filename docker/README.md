# mylife Docker test (development env)

A test of running mylife in containers on the dev VM (10.0.0.72). It doesn't touch the app code, the host's `mylife_development` DB, or `bin/dev`.

| Piece | Where it runs |
|---|---|
| Rails (development env, Puma) | `web` container, http://10.0.0.72:3100 |
| Rserve (R + ggplot2 + lmtest) | `rserve` container, sharing web's network (Rails reaches it on `localhost:6311`) |
| MySQL | the **host** MySQL, schema `mylife_docker_test` (a copy of `mylife_development`) |
| Chart JPEGs | named volume `r_img`, mounted at `/rails/app/assets/images/tmp` in both containers |

## Run
From the mylife repo root:

```bash
docker/seed-db.sh                                  # (re)copy dev data into mylife_docker_test
docker compose -f docker/compose.yml up -d --build
docker compose -f docker/compose.yml logs -f web
```

The source is copied into the image, so after a code change run `up -d --build` again.

Load or refresh the measurement catalog (safe to rerun):

```bash
docker compose -f docker/compose.yml exec web bin/rails catalog:seed
```

After a migration, copy the dumped schema out of the container:
`docker compose -f docker/compose.yml cp web:/rails/db/schema.rb db/schema.rb`

## Local secret files (git- and Docker-ignored)

| File | Holds | Needed for |
|---|---|---|
| `docker/app.env` | `ACTIVE_RECORD_ENCRYPTION_*` keys (`openssl rand -hex 32` each) | stored device tokens; losing it means users reconnect |
| `docker/dexcom.env` | `DEXCOM_CLIENT_ID`, `DEXCOM_REDIRECT_URI`, `DEXCOM_ENV=sandbox` | the Dexcom connection |
| `docker/dexcom.dev.key` | the Dexcom Client Secret only, mounted at `/run/secrets/dexcom_client_secret` | the Dexcom connection |

The two `.env` files are optional. Compose refuses to start without `dexcom.dev.key` (secrets can't be optional), so
create an empty one if you don't use Dexcom: `install -m 600 /dev/null docker/dexcom.dev.key`.

## Tests

The test helper **empties its tables**, so always point tests at their own scratch schema, never at `mylife_docker_test`:

```bash
docker compose -f docker/compose.yml build web
docker compose -f docker/compose.yml run --rm -e RAILS_ENV=test \
  -e DATABASE_URL=mysql2://mylife:mylife@host.docker.internal:3306/mylife_docker_unittest \
  web bin/rails test
```

## Remove everything

```bash
docker compose -f docker/compose.yml down -v --rmi local
MYSQL_PWD=mylife mysql -umylife -h127.0.0.1 -e "DROP DATABASE mylife_docker_test; DROP DATABASE IF EXISTS mylife_docker_unittest"
docker image rm rocker/r-ver:4.4 ruby:3.2.6-slim node:24-slim   # optional: base images
git checkout master && git branch -D docker-dev-test
```
