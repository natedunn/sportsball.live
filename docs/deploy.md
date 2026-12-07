# Deploying

Cloudflare Workers Builds deploys every push to `natedunn/sportsball.live`.
`main` and `staging` run `scripts/cloudflare-deploy.sh`. Every other branch runs
`scripts/preview-build.sh` and then `wrangler preview` inside `apps/web`.
See [release.md](release.md) for the branch and release flow.

| Branch | Convex | Worker | URL |
| --- | --- | --- | --- |
| `main` | prod, `harmless-coyote-806` | `sportsball`, `wrangler deploy` | `https://sportsball.live` |
| `staging` | staging, `dashing-donkey-946` | `sportsball-staging`, `wrangler deploy` (`env.staging`) | `https://staging.sportsball.live` |
| anything else | a preview named after the branch | `sportsball`, `wrangler preview --name <branch>` | `https://<branch>.preview.sportsball.live` |

The branch name becomes one DNS label: lowercased, anything outside
`[a-z0-9-]` turned into `-`, and cut to 40 characters (`feat/Lists` →
`feat-lists`). See `scripts/preview-name.sh`.

## How it works

- **Convex URLs are baked in at build.** `convex deploy --cmd` runs
  `scripts/build-web.sh`, which sets `VITE_CONVEX_URL` and
  `VITE_CONVEX_SITE_URL` for `apps/web`. Workers Builds needs no `VITE_*`
  variables.
- **The Worker reads the ESPN endpoints at runtime:** `{NBA,WNBA,GLEAGUE}_
  {SITE,CORE,COMMON}_API` (in `apps/web/src/lib/shared/league.ts`),
  `NBA_PLAYER_API`, `NBA_HEADSHOT_CDN` and `GLEAGUE_STATS_API`. They are stored
  as secrets on `sportsball` (prod), `sportsball-staging`, and in the Previews
  Base secrets for previews.
- **The gateway needs no per-preview registration.** A deployment signs its own
  address into the OAuth `state`, and the dev gateway accepts any
  `*.convex.site`. Production and staging use `gateway.sportsball.live`
  (`harmless-coyote-806` and `dashing-donkey-946`).
- **Convex previews start from defaults.** Every new preview copies the
  project's preview defaults (`scripts/preview-defaults.sh`, from cloud dev
  `brilliant-wren-578`). The build script then sets `SITE_URL`.
- **Previews fetch their own data.** On a preview's first deploy,
  `--preview-run bootstrap:fullBootstrap` loads teams, today's games and
  rosters from ESPN, and the crons keep it current.
- **Cleanup is automatic.** When a pull request closes or a branch is deleted,
  `.github/workflows/preview-cleanup.yml` runs `scripts/preview-delete.sh`.

## Workers Builds settings

### Production & Previews (`sportsball`)

Workers & Pages → `sportsball` → Settings → Builds:

- Git repository: `natedunn/sportsball.live`, production branch `main`
- Root directory: *(repository root)*
- Build command: *(empty)*
- Deploy command: `sh scripts/cloudflare-deploy.sh`
- Preview builds: **on**, excluding `staging`, with preview command:
  `sh scripts/preview-build.sh && cd apps/web && npx wrangler preview --config dist/server/wrangler.json --name "$(sh ../../scripts/preview-name.sh)"`
- Build secret `CONVEX_DEPLOY_KEY`:
  - Production: prod deploy key (`harmless-coyote-806`)
  - Previews Base: preview deploy key (`sportsball-live` → Settings → Preview deploy keys)

### Staging (`sportsball-staging`)

Workers & Pages → `sportsball-staging` → Settings → Builds:

- Git repository: `natedunn/sportsball.live`, production branch `staging`
- Root directory: *(repository root)*
- Build command: *(empty)*
- Deploy command: `sh scripts/cloudflare-deploy.sh`
- Builds for non-production branches: **off**
- Build secret `CONVEX_DEPLOY_KEY`: staging deploy key (`dashing-donkey-946`)
- Runtime Worker secrets: same ESPN endpoint secrets as `sportsball`

## Deploying by hand

`pnpm deploy:env` deploys production from `main` or staging from `staging`, and
`pnpm deploy:preview` previews the current branch. Each needs the matching key
in `CONVEX_DEPLOY_KEY`.

The gateways deploy separately from `workers/gateway`: see
`docs/auth-environments.md`.
