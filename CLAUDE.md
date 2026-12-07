# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) and agents when working in this repository.

## Layout

Monorepo managed with `pnpm` workspaces and Turborepo:

- `apps/web/` (`@sportsball/web`) — TanStack Start (React + Vite + Cloudflare Workers)
- `apps/apple/` — Native SwiftUI iPhone & iPad app (iPhone-first UX, no macOS target); generated from `apps/apple/project.yml` by XcodeGen (`Sportsball.xcodeproj` is never committed)
- `packages/backend/` (`@sportsball/backend`) — Convex backend (`convex/`, schema, crons, queries, mutations, actions) + unit tests (`tests/`)
- `workers/gateway/` — Independent OAuth callback gateway Worker (`gateway-dev.sportsball.live`, `gateway.sportsball.live`)

## Commands

```bash
# Development: this checkout's own local Convex backend + apps/web through Portless
# (https://sportsball.localhost:1355, or https://<worktree>.sportsball.localhost:1355).
# Several worktrees can run at once. See docs/local-dev.md.
pnpm dev

# Push Convex functions to the shared cloud dev deployment (brilliant-wren-578)
pnpm push:cloud-dev

# Build, lint, typecheck, test (all packages via Turborepo)
pnpm build
pnpm lint
pnpm typecheck      # alias: pnpm tsc
pnpm test

# Native iOS (see apps/apple/README.md)
pnpm apple                # generate + open Sportsball.xcodeproj pointed at local backend
pnpm apple:phone          # deploy branch Convex preview + build/install/launch on paired iPhone
pnpm apple:testflight     # archive Release build (production) + upload to App Store Connect

# Releases & staging (see docs/release.md, docs/deploy.md)
pnpm release <semver> [--push] [--hotfix]
pnpm staging:refresh      # league-only refresh from prod into staging (never copies user data)
pnpm deploy:env           # deploy main (prod) or staging
pnpm deploy:preview       # deploy branch preview
```

## Architecture & Conventions

### Stack
- **Web Framework**: TanStack Start (React meta-framework with file-based routing) + Tailwind CSS v4
- **Native iOS**: SwiftUI (iPhone + iPad, `iOS 26.2`, no macOS) talking to Convex via `ConvexMobile`
- **Backend**: Convex real-time database (`packages/backend/convex/`), exported as `@sportsball/backend` (`./api`, `./dataModel`, `./shared/*`)
- **Auth**: Convex Auth v2 (`@convex-dev/auth`, patched for configurable `CALLBACK_URL`) with Google OAuth (and Sign in with Apple next) through a per-tier gateway Worker (`workers/gateway`). Sign-in is optional for browsing; see `docs/auth-environments.md`
- **Deployment**: Cloudflare Workers via Workers Builds: `main` → prod (`sportsball.live`), `staging` → staging (`staging.sportsball.live`), other branches → Worker Previews (`<branch>.preview.sportsball.live`). See `docs/deploy.md`

### Branching & Releases
- Feature branches start from `staging` and PR into `staging` (never `main`), adding one `changes/*.md` file (format in `changes/README.md`) or the `skip-changelog` label.
- `main` only takes releases (`pnpm release <semver>`) and hotfixes. Never edit `CHANGELOG.md` by hand.
- **Expand-only backend API:** installed TestFlight/App Store builds lag production, so public Convex functions called by `apps/apple` only grow — never rename/remove a function or add a required argument while an installed build uses the old shape (widen → migrate → narrow across releases).

### Web Directory Structure (`apps/web/`)
- `src/routes/` — File-based routing (TanStack Router): `__root.tsx`, `_default/`, `api/` (logo/headshot/OG proxies)
- `src/lib/` — Business logic by league (`nba`, `wnba`, `gleague`) and `shared/`
- `src/components/` — React components
- Path aliases: `@/*` → `./src/*`, `~api` → `./src/lib/api.ts` (re-exports `@sportsball/backend/api`)

### Key Patterns
- **Logo Proxy**: External logo URLs route through `/api/{league}/logo/{slug}`
- **Data Health**: Daily jobs record heartbeats; daily Convex health check compares stored data with ESPN and repairs what it can, and `.github/workflows/data-health.yml` opens/updates an issue for unresolved problems (`docs/data-health.md`)
- **Injury Reports**: Stored in Convex (`packages/backend/convex/injuries.ts`); Worker never calls ESPN for injuries directly
- **Known Gaps**: Tracked in `docs/known-gaps.md` — check before changing stats code
- **Dark/Light Colors**: Teams have both `darkColor` and `lightColor` — web uses `useIsDarkMode`

### Environment Variables
- `VITE_CONVEX_URL`, `VITE_CONVEX_SITE_URL` — baked in at build (`pnpm dev` and deploy scripts set them)
- ESPN API endpoints (`{NBA,WNBA,GLEAGUE}_{SITE,CORE,COMMON}_API`, `NBA_PLAYER_API`, `NBA_HEADSHOT_CDN`, `GLEAGUE_STATS_API`) — set on Convex deployments and Worker secrets
- Auth settings live on Convex deployments, not in `.env` (`docs/auth-environments.md`)
