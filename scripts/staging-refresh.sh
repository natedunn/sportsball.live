#!/usr/bin/env sh
# `pnpm staging:refresh`: seed staging's Convex deployment with league-only data
# from production (harmless-coyote-806), never copying user accounts, sessions,
# favorites, or private lists.
#
# Staging runs its own ESPN sync crons day-to-day, so you only need to run this
# during initial staging setup, at season boundaries, or when rehearsing a
# league-table schema migration. See docs/release.md.
set -eu
cd "$(dirname "$0")/../packages/backend"

PRODUCTION=harmless-coyote-806
STAGING=nate-dunn:sportsball-live:staging

umask 077
dir="$(mktemp -d)"
trap 'rm -rf "$dir"' EXIT

echo "staging-refresh: exporting snapshot from $PRODUCTION..."
npx convex export --deployment "$PRODUCTION" --path "$dir/snapshot.zip" > /dev/null

# League tables only: keep every app table directory so table numbers in IDs
# stay consistent, but zero out user/auth/cache tables before importing.
tables="seasons seasonSync bootstrapStatus injuries injuryLog gameAbsences"
for league in nba wnba gleague; do
	for kind in Team Player GameEvent TeamEvent PlayerEvent; do
		tables="$tables $league$kind"
	done
done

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
echo "staging-refresh: importing league data into $STAGING..."
npx convex import --deployment "$STAGING" --replace-all -y "$dir/league.zip"
echo "Staging league data refreshed: https://staging.sportsball.live"
