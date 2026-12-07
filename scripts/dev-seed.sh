#!/usr/bin/env sh
# Run by scripts/dev.sh once the local backend is up. A new backend gets the
# dev settings (OAuth clients, dev gateway, ESPN endpoints) and the league data
# copied from cloud dev, brilliant-wren-578; every run sets SITE_URL to this
# checkout's URL, the one origin sign-in may return to. Until the settings are
# in, Convex holds the first push and retries it by itself.
#   usage: dev-seed.sh <cloud port> <app url>
set -eu
cloud="$1"
url="$2"
source_deployment=brilliant-wren-578

root="$(git rev-parse --show-toplevel)"
backend="$root/packages/backend"
web_env="$root/apps/web/.env.local"

i=0
until curl -s -o /dev/null --max-time 1 "http://127.0.0.1:$cloud/version"; do
	i=$((i + 1))
	[ "$i" -lt 60 ] || { echo "dev-seed: backend on :$cloud never came up" >&2; exit 1; }
	sleep 1
done

umask 077
dir="$(mktemp -d)"
trap '/bin/rm -rf "$dir"' EXIT

cd "$backend"

# `env get` rather than `env list`: the CLI lists names only when it detects an agent.
if [ -z "$(npx convex env get AUTH_GOOGLE_CLIENT_ID 2>/dev/null)" ]; then
	npx convex env list --include-values --deployment "$source_deployment" | grep -vE '^(SITE_URL|AUTH_PRIVATE_KEY|AUTH_JWKS|VITE_CONVEX_URL|VITE_CONVEX_SITE_URL|BETTER_AUTH_SECRET|CONVEX_ZEN_SECRET|GOOGLE_CLIENT_ID|GOOGLE_CLIENT_SECRET)=' > "$dir/env"
	npx convex env set --from-file "$dir/env" > /dev/null
	echo "dev-seed: copied dev settings from $source_deployment"
fi

# League data only: no users, favorites, auth tables or cached images. Once per
# backend; delete packages/backend/.convex/local to start over.
marker="$backend/.convex/local/league-data-seeded"
if [ ! -f "$marker" ]; then
	echo "dev-seed: importing league data from $source_deployment (about 10 MB)"
	npx convex export --deployment "$source_deployment" --path "$dir/snapshot.zip" > /dev/null
	tables="seasons bootstrapStatus"
	for league in nba wnba gleague; do
		for kind in Team Player GameEvent TeamEvent PlayerEvent; do
			tables="$tables $league$kind"
		done
	done
	# Every app table comes along so the snapshot's table numbers (which its
	# ids encode) stay consistent, but only league tables keep their rows.
	mkdir "$dir/league"
	unzip -q "$dir/snapshot.zip" -x '_components/*' -d "$dir/league"
	for documents in "$dir"/league/*/documents.jsonl; do
		table="$(basename "$(dirname "$documents")")"
		case " _tables $tables " in
			*" $table "*) ;;
			*) : > "$documents" ;;
		esac
	done
	(cd "$dir/league" && zip -qr ../league.zip .)
	npx convex import --replace-all -y "$dir/league.zip" > /dev/null
	touch "$marker"
	echo "dev-seed: imported league data"
fi

# The Worker reads the ESPN endpoints from process.env too (apps/web/src/lib/shared/
# league.ts and friends). Worktrees have no .env (it is gitignored), so copy
# them from this backend into apps/web/.env.local. Vite has not started yet, so
# the write does not restart it.
espn='^((NBA|WNBA|GLEAGUE)_(SITE|CORE|COMMON)_API|NBA_PLAYER_API|NBA_HEADSHOT_CDN|GLEAGUE_STATS_API)='
npx convex env list --include-values | grep -E "$espn" > "$dir/espn" || true
[ -s "$dir/espn" ] || { echo "dev-seed: this backend has no ESPN endpoints; see docs/local-dev.md" >&2; exit 1; }
grep -vE "$espn" "$web_env" > "$dir/env.local" || true
cat "$dir/espn" >> "$dir/env.local"
if ! cmp -s "$dir/env.local" "$web_env"; then
	cat "$dir/env.local" > "$web_env"
	echo "dev-seed: wrote ESPN endpoints to apps/web/.env.local"
fi

if [ "$(npx convex env get SITE_URL 2>/dev/null)" != "$url" ]; then
	npx convex env set SITE_URL "$url" > /dev/null
	echo "dev-seed: SITE_URL=$url"
fi
