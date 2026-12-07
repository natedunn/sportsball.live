# Changelog

All notable user-facing changes to Sportsball are documented here.
Unshipped changes live as per-PR fragments in `changes/`; `pnpm release <semver>`
folds them into a dated section here.

## 1.14.0

Released 2026-12-06

### New

- **iOS:** Added starter SwiftUI iPhone & iPad app (`apps/apple`) with live Convex connectivity, league switcher, and Debug backend selector.

### Improvements

- **Web, Backend:** Migrated repository to a `pnpm` + Turborepo monorepo with a `staging` → `main` release workflow and league-only staging data refresh.

## 1.13.0

Released 2026-12-01

### Improvements

- **Web:** Migrated sign-in to Convex Auth 2.0.
