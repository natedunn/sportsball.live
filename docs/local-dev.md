# Local development

`pnpm dev` runs one checkout: its own local Convex backend (`packages/backend`)
and the web app (`apps/web`), served through
[Portless](https://github.com/vercel-labs/portless):

| Checkout | App | Convex backend |
| --- | --- | --- |
| main (`~/Code/sportsball.live`) | `https://sportsball.localhost:1355` | `127.0.0.1:3250` / `3251` |
| any other worktree | `https://<folder>.sportsball.localhost:1355` | a pair in `20000`–`31999`, stable per worktree |

Each checkout keeps its own data in `packages/backend/.convex/local/default/`,
so worktrees never share a database or fight over which code is deployed. Run as
many as you like at once.

## A new worktree

```sh
git worktree add ../sportsball-lists -b lists
cd ../sportsball-lists && pnpm dev
```

On the first run `scripts/dev.sh` installs dependencies and starts the local
Convex backend. Then `scripts/dev-seed.sh` copies from cloud dev
(`brilliant-wren-578`):

- **Settings:** OAuth clients, dev gateway, ESPN endpoints, `SUPER_ADMIN`.
- **League data:** teams, players, games, box scores, and seasons (~10 MB).
  Users, favorites, and cached images are not copied.

Every run copies the backend's ESPN endpoints into `apps/web/.env.local` and
sets the backend's `SITE_URL` to the checkout's Portless URL.

## Native iOS alongside `pnpm dev`

- **Simulator:** run `pnpm dev` in one terminal, then `pnpm apple` to generate
  `apps/apple/Sportsball.xcodeproj` pointed at the local backend (`127.0.0.1`)
  and open Xcode.
- **Physical iPhone:** the phone can't reach the Mac's `127.0.0.1`, so run
  `pnpm apple:phone` to deploy this branch's backend to a branch-named Convex
  preview and install `Sportsball (dev)` over Wi-Fi. See `apps/apple/README.md`.

## Notes

- Portless's proxy runs on port 1355. If the browser warns about the
  certificate, run `portless trust` once.
- `npx convex …` inside `packages/backend/` targets this checkout's local
  backend. Pass `--deployment harmless-coyote-806`,
  `--deployment nate-dunn:sportsball-live:staging`, or
  `--deployment brilliant-wren-578` for cloud deployments.
- Removing a worktree (`git worktree remove`) removes its local data with it.
