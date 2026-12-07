# Releasing

Sportsball is a pnpm + Turborepo monorepo (`apps/web`, `apps/apple`,
`packages/backend`, `workers/gateway`). One version number in the root
`package.json` covers web, backend, and iOS.

| Branch | What it is | Convex | Web |
| --- | --- | --- | --- |
| feature branches | one PR's preview | branch preview (`bootstrap:fullBootstrap`) | `<branch>.preview.sportsball.live` |
| `staging` | everything merged since the last release | `nate-dunn:sportsball-live:staging` (`dashing-donkey-946`) | `https://staging.sportsball.live` |
| `main` | production, only ever releases | `harmless-coyote-806` | `https://sportsball.live` |

Deploys are in [deploy.md](deploy.md); this is the flow on top of them.

## Day to day

1. Branch off `staging` and open the pull request **into `staging`**.
2. Add a file to `changes/` saying what changed (`changes/README.md`), or label
   the PR `skip-changelog` when nobody using Sportsball would notice. CI checks it.
3. Squash-merge. Workers Builds deploys `staging` to `https://staging.sportsball.live`.

## Staging data strategy (league-only, cron-maintained)

Sportsball stores high-volume league tables (`nba*`, `wnba*`, `gleague*`,
`seasons`, `injuries`, `injuryLog`, `gameAbsences`). Staging runs the same
ESPN sync crons as production, so scores, standings, rosters, and injuries
stay current day-to-day without copying production before every release.

Run `pnpm staging:refresh` when setting up staging, at season boundaries, or
when rehearsing a league-table schema migration. It exports from production
(`harmless-coyote-806`), empties all user/auth/cache tables (`profile`,
`sessions`, `accounts`, `favoriteTeams`, `cachedImages`, and future user lists),
and imports only league tables into staging.

## Cutting a release

In any checkout or worktree at exactly `origin/staging` (`staging` itself, or
`git switch -c release origin/staging`):

1. `pnpm release 1.14.0 --push`. Folds every file in `changes/` into a
   `## 1.14.0` section of `CHANGELOG.md` and deletes them, sets `version` in
   root `package.json`, commits `Release 1.14.0`, pushes `staging`, and opens
   the pull request `staging → main`.
2. If this release changes league-table schemas, run `pnpm staging:refresh` as
   a dress rehearsal against real league data.
3. Verify the changes on `https://staging.sportsball.live` and on the iPhone
   (`pnpm apple:phone`, Backend → Staging).
4. Merge the release PR with a **merge commit** (never a squash), so `main`
   and `staging` keep the same history:
   - Workers Builds deploys production (`harmless-coyote-806` + `sportsball.live`).
   - `.github/workflows/release.yml` tags `v1.14.0`, publishes the GitHub
     Release from `CHANGELOG.md`, and brings `staging` up to `main`.
5. Once production runs the release, upload the iOS build to TestFlight from
   `main`:
   ```sh
   git fetch origin main && git switch --detach origin/main
   pnpm apple:testflight
   ```

Pre-launch, cutting a release means deploying production web/backend plus a
matching TestFlight build. After App Store launch, App Store review is a
separate step on an already-tested TestFlight build.

## Hotfixes

Branch off `main`, fix, add a `changes/` file, run
`pnpm release <patch> --hotfix --push`, and merge into `main`. `release.yml`
merges `main` back into `staging` (or opens a PR if there is a conflict).

## Installed iOS builds (expand-only API)

The web updates the moment production deploys; an installed TestFlight/App Store
build stays on its version until updated, so production serves several builds at
once. For any public Convex function `apps/apple` calls:

- **Only add:** new functions, optional arguments, and new return fields are safe.
- **Never** rename/remove a function, add a required argument, or retype/remove
  a return field while an installed build still calls the old shape. Use
  widen → migrate → narrow across releases.
- **Escape hatch:** set `MINIMUM_SPORTSBALL_IOS_BUILD` on a Convex deployment
  (`packages/backend/convex/app.ts`) to require older builds to update. Build
  numbers are UTC `YYMMDD.HHMM`.
- **Debug screen:** Debug builds always show Settings → Debug; Release builds
  show it only to user IDs listed in `DEVELOPER_USER_IDS`.
