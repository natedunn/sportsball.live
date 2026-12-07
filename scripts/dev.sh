#!/usr/bin/env sh
# `pnpm dev`: this checkout's own local Convex backend, plus apps/web through
# Portless at https://sportsball.localhost:1355 (main checkout) or
# https://<worktree>.sportsball.localhost:1355 (any other worktree). Each checkout
# has its own URL, ports and data (packages/backend/.convex), so several can run
# at once. See docs/local-dev.md.
set -eu

root="$(git rev-parse --show-toplevel)"
main="$(git worktree list --porcelain | head -1 | cut -d' ' -f2-)"
cd "$root"

if [ "$root" = "$main" ]; then
	name=sportsball
	# Clear of the default 3210, which Onda's main checkout uses.
	cloud=3250
else
	label="$(basename "$root" | tr '[:upper:]' '[:lower:]' | sed 's/[^a-z0-9-]/-/g; s/--*/-/g; s/^-//; s/-$//; s/^sportsball[.-]live-//; s/^sportsball-//')"
	name="$label.sportsball"
	# Stable per worktree, in a band clear of Portless (4000-4999) and the
	# OS's ephemeral ports.
	cloud=$((20000 + $(printf '%s' "$root" | cksum | cut -d' ' -f1) % 6000 * 2))
fi
site=$((cloud + 1))

export PORTLESS_PORT="${PORTLESS_PORT:-1355}"
url="https://$name.localhost:$PORTLESS_PORT"

[ -d node_modules ] || pnpm install --frozen-lockfile

# Give .env.local files their final values up front. Convex would otherwise write
# them once its backend is up, which restarts Vite, and the Cloudflare plugin
# can crash on that restart.
backend_env="$root/packages/backend/.env.local"
touch "$backend_env"
grep -vE '^CONVEX_DEPLOYMENT=' "$backend_env" > "$backend_env.tmp" || true
printf 'CONVEX_DEPLOYMENT=anonymous:anonymous-agent\n' >> "$backend_env.tmp"
if cmp -s "$backend_env.tmp" "$backend_env"; then rm "$backend_env.tmp"; else mv "$backend_env.tmp" "$backend_env"; fi

web_env="$root/apps/web/.env.local"
touch "$web_env"
grep -vE '^(VITE_CONVEX_URL|VITE_CONVEX_SITE_URL)=' "$web_env" > "$web_env.tmp" || true
printf 'VITE_CONVEX_URL=http://127.0.0.1:%s\nVITE_CONVEX_SITE_URL=http://127.0.0.1:%s\n' \
	"$cloud" "$site" >> "$web_env.tmp"
if cmp -s "$web_env.tmp" "$web_env"; then rm "$web_env.tmp"; else mv "$web_env.tmp" "$web_env"; fi

# This checkout's backends, found by the data folder in their command line.
backend_pids() { pgrep -f "convex-local-backend .*--local-storage $root/packages/backend/\.convex/local/default/" || true; }

# A backend whose parent is gone (pid 1) was left behind by a run that crashed:
# stop it. One with a live parent is another `pnpm dev` of this checkout.
for pid in $(backend_pids); do
	if [ "$(ps -o ppid= -p "$pid" | tr -d ' ')" != 1 ]; then
		echo "dev: this checkout is already running (Convex backend pid $pid). Stop that pnpm dev first." >&2
		exit 1
	fi
	kill "$pid"
	echo "dev: stopped a Convex backend left over from an earlier run (pid $pid)"
done
i=0
while [ -n "$(backend_pids)" ] && [ "$i" -lt 20 ]; do i=$((i + 1)); sleep 0.5; done

export CONVEX_AGENT_MODE=anonymous
(cd "$root/packages/backend" && npx convex dev --local-cloud-port "$cloud" --local-site-port "$site") &
convex_pid=$!
# Stop the backend too: if `convex dev` dies first, its backend outlives it.
trap 'kill "$convex_pid" 2>/dev/null; for pid in $(backend_pids); do kill "$pid" 2>/dev/null; done' EXIT
trap 'exit 130' INT TERM

# Settings first, then the app.
sh "$root/scripts/dev-seed.sh" "$cloud" "$url"

cd "$root/apps/web"
portless "$name" --force vite dev
