# Stories — Epic 1: Loose ends before machine data

Source: [2026-11-28-next-phase.md](../2026-11-28-next-phase.md) §1 and §2.

Each story is sized for one fresh Claude session (roughly ≤500 changed lines, excluding tests),
on its own branch, followed by a separate review session against the acceptance criteria.

**Status:** `draft` → `ready` (you've read it and agree) → `built` (code + tests pass) → `done` (you reviewed and merged).
Only you mark a story `done`.

## Order

| # | Story | Status | Depends on |
|---|---|---|---|
| 1.1 | [Scope record lookups to the signed-in user](1.1-scope-records-to-user.md) | draft | — |
| 1.2 | [Remove the unused `users` table and code](1.2-remove-legacy-users.md) | draft | — |
| 1.3 | [Decimal `duser_metrics.value`](1.3-decimal-value.md) | draft | — |
| 1.4 | [Record entry `source` and `external_id`](1.4-entry-source.md) | draft | 1.3 (both migrate `duser_metrics`; avoid parallel migrations) |
| 1.5 | [Tidy `config/routes.rb`](1.5-tidy-routes.md) | draft | 1.1, 1.2 |
| 1.6 | [Background job backend](1.6-job-backend.md) | draft | — |

1.1, 1.2 and 1.6 touch separate files and can run in parallel. 1.3 → 1.4 must be sequential.
1.5 goes last because it touches every controller's routes.

Next epic (not yet drafted): **Epic 2 — JSON API + API tokens** (§2 of the planning notes).

## How to run a story

1. Read the story, change status to `ready` (edit anything you disagree with first).
2. New session: "Implement docs/planning/stories/1.x-…md on a branch named `story/1.x-…`. Stop when all acceptance criteria pass."
3. New session: "/code-review, then check the diff against the acceptance criteria in docs/planning/stories/1.x-…md."
4. Merge, set status `done`.

## Shared notes for every story

- Rails 7.2.3, MySQL (`latin1` tables), Devise on `dusers`. Tests are Minitest with factories in `test/factories/`.
- Run tests in the Docker dev env (`docker/README.md`) so nothing touches the real database.
- `db/schema.rb` is the source of truth; `db/structure.sql` is stale (last changed at the Rails 7 migration) — don't edit it.
- Don't reformat unrelated code; the controllers have commented-out blocks — leave them unless the story says otherwise.
