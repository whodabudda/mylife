# Plan: keeping mylife dev (host) and Docker mylife in step

*Drafted 2026-12-10. Nothing in this plan has been run yet; each phase needs Paul's go-ahead.*

## The two environments today

| | Host dev (`bin/dev`) | Docker (`docker/compose.yml`) |
|---|---|---|
| URL | http://10.0.0.72:3000 (https :3001) | http://10.0.0.72:3100 |
| Code | whatever branch `~/sites/mylife` has checked out (now `wearables-dexcom-save`) | the same folder, copied into the image at build time |
| Database | `mylife_development`: **real data, the stable one** | `mylife_docker_test`: a copy made by `docker/seed-db.sh` |
| Migrations | `…120000`, `…130000` of today's five (catalog tables, empty; `metrics.catalog_metric_id`). Values still integers | all five |
| Secrets | none set | `docker/app.env`, `docker/dexcom.env`, `docker/dexcom.dev.key` |
| Tests | `mylife_test` | `mylife_docker_unittest` (scratch) |

**Problems this causes:**
1. **One working folder serves both.** Checking out a feature branch for Docker work also changes the code the host server runs. That is how `mylife_development` got two of today's migrations: the host app showed "pending migrations" and its **Run pending migrations** button applied them.
2. **Data has drifted.** Docker has 616 entries, including test edits (decimal values, clones), plus sandbox Dexcom tracking. Dev has 611 real entries. Neither copy is a superset of the other.
3. **The host app can't use the new features.** It has no encryption keys or Dexcom settings, and the Dexcom redirect URL is registered for port 3100 only.

## Rules going forward

- **Real data lives only in `mylife_development`.** Docker data is disposable. It is refreshed **from** dev and never copied back.
- **Code reaches the host app only through `master`.** Branches are built and tested in Docker, then reviewed and merged. The host folder stays on `master`.
- **Migrations run on `mylife_development` deliberately**, after a backup, from the command line. Never use the **Run pending migrations** button.

## Phase 0: make it safe (small, do first)

1. **Back up `mylife_development`:**
   `mysqldump --single-transaction --no-tablespaces mylife_development | gzip > ~/sites/backup/mylife_development-YYYY-MM-DD.sql.gz`
2. **Separate the two working folders** with a git worktree, so Docker work no longer moves the host app's code:
   - `git worktree add ../mylife-work wearables-dexcom-save` gives Docker branches their own folder. Run `docker compose` from there; its paths are relative, so they still work.
   - Copy the three ignored secret files into `../mylife-work/docker/`, since worktrees don't share ignored files.
   - Switch `~/sites/mylife` back to `master` for the host app.
   - With the worktree in place, a running `bin/dev` is never on a branch with migrations that dev doesn't have.
3. **Keep the two migrations already applied to dev.** They only added empty tables and a nullable column, and they'll match `master` once Phase 1 merges them. Rolling them back would gain nothing.

## Phase 1: merge the finished work into `master`

The branches form one straight line, so `master` can fast-forward:

`master → docker-dev-test → wearables-kardia → wearables-dexcom → story/1.3 → story/1.4 → wearables-dexcom-save`

1. Review the combined diff (`git diff master..wearables-dexcom-save`), or merge in stages at the branch points above.
2. Fast-forward `master` and push. The `docker/` folder and `tools/kardia/` come along. That's intended: Docker is now the test environment, not a removable trial.
3. Before merging, run the full test suite once more in Docker.

## Phase 2: bring `mylife_development` up to date

1. Take a new backup (as in Phase 0).
2. Capture a **before** snapshot: entry count, value sum, every chart series and every review's statistics input. This is the script used for story 1.3; keep it in `tools/` so it's reusable.
3. In the host folder on `master`, stop `bin/dev`, then run:
   - `bin/rails db:migrate` (applies `…140000` device_connections, `…150000` decimal value and `…160000` source/external_id)
   - `bin/rails catalog:seed`
4. Capture an **after** snapshot and compare it with the before one. Expected: identical, with all entries `manual`.
5. **Set up the host app's settings:**
   - Add `.env` to `.gitignore` **first**; it isn't ignored yet.
   - Then create `.env` in the repo root, with permissions 600. foreman loads it for `bin/dev`.
   - It needs `ACTIVE_RECORD_ENCRYPTION_*`. Use new keys: the host app has its own database, so it doesn't need Docker's.
   - For Dexcom, it needs `DEXCOM_CLIENT_ID`, `DEXCOM_ENV=sandbox`, `DEXCOM_CLIENT_SECRET_FILE=docker/dexcom.dev.key` and `DEXCOM_REDIRECT_URI=http://10.0.0.72:3000/oauth/dexcom/callback`.
6. **Dexcom portal (Paul):** add `http://10.0.0.72:3000/oauth/dexcom/callback` as a second redirect URL, if the portal allows more than one. If it doesn't, decide which environment gets Dexcom: one app registration per environment is the usual answer.
7. Start `bin/dev` and check the home page, charts, one review and Settings > Devices.

## Phase 3: refresh Docker from dev

1. `docker/seed-db.sh` replaces `mylife_docker_test` with a copy of the migrated dev database. That **discards** Docker's test edits, its sandbox Dexcom connection and its tracked glucose metrics. Reconnect the sandbox afterwards if needed.
2. `docker compose up -d --build` from the worktree. The entrypoint's `db:prepare` finds nothing to migrate.

## The routine after that

| Step | Where |
|---|---|
| Start a feature or story branch | worktree `../mylife-work` |
| Build and test (`bin/rails test` against `mylife_docker_unittest`) | Docker |
| Browser check | Docker, http://10.0.0.72:3100 |
| Review, merge to `master`, push | git |
| Pull `master` in `~/sites/mylife`, back up dev, `db:migrate` (plus `catalog:seed` if seeds changed), restart `bin/dev` | host |
| Refresh Docker data when it has drifted too far | `docker/seed-db.sh` |

## Decisions for Paul

1. **Use a worktree (Phase 0.2)?** The alternative is never running `bin/dev` while a feature branch is checked out. That's easy to forget, which is how today's partial migration happened.
2. **Merge now or later?** Merge the whole chain now (Dexcom saving included), or hold `wearables-dexcom-save` until the Kardia import is done too.
3. **Dexcom on the host app at all?** Or keep vendor connections Docker-only until production.
4. **Long term:** does the host `bin/dev` setup stay, or does Docker become the only dev environment? If Docker becomes the only one, Phase 2.5 and 2.6 shrink to "point Docker at `mylife_development`".
