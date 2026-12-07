# Sportsball for iOS (iPhone & iPad)

Native SwiftUI app for iPhone and iPad (iPhone-first experience; no macOS
target) talking directly to the shared Convex backend (`packages/backend`) via
[ConvexMobile](https://github.com/get-convex/convex-swift).

The Xcode project is generated from `project.yml` by
[XcodeGen](https://github.com/yonaskolb/XcodeGen) and is not committed: edit
`project.yml`, never `Sportsball.xcodeproj`.

## Setup (once)

1. Xcode installed and signed into Apple Developer Team `58S75P48NT`.
2. `brew install xcodegen`.
3. Convex preview deploy key saved at `~/.config/sportsball/convex-preview-deploy-key` (`chmod 600`).

## Run locally (Simulator)

```sh
pnpm dev     # local Convex backend + web in one terminal
pnpm apple   # writes Config/Local.xcconfig, generates + opens Sportsball.xcodeproj
```

Press **⌘R** targeting an iPhone Simulator (it reaches the Mac's local Convex
backend on `127.0.0.1` directly).

## Run on your iPhone (over Wi-Fi)

```sh
pnpm apple:phone
```

Deploys this worktree's `packages/backend` to a branch-named Convex preview
(seeding live league data via `bootstrap:fullBootstrap` on first deploy),
builds **Sportsball (dev)** (`live.sportsball.dev`), installs it wirelessly via
`xcrun devicectl`, and opens it.

In Debug builds, **Settings → Debug** lets you switch between **This worktree**
and **Staging** (`dashing-donkey-946`), never production.

## TestFlight

```sh
pnpm apple:testflight              # archive Release (production) + upload
NO_UPLOAD=1 pnpm apple:testflight  # archive + export only
```

Release builds (`live.sportsball.app`, App Store Connect app **Sportsball Live**)
always talk to production (`harmless-coyote-806`). Marketing version comes from
root `package.json`; build number is UTC `YYMMDD.HHMM`.
