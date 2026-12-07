#!/bin/sh
# `pnpm apple`: write Config/Local.xcconfig for this machine, generate
# Sportsball.xcodeproj from project.yml, and open it. See apps/apple/README.md.
#
#   pnpm apple                 the backend `pnpm dev` runs in this checkout
#   pnpm apple <convex url>    any other (a preview's, say)
set -eu

root="$(git rev-parse --show-toplevel)"
apple="$root/apps/apple"

command -v xcodegen > /dev/null || {
	echo "xcodegen is missing: brew install xcodegen" >&2
	exit 1
}

url="${1:-}"
if [ -z "$url" ] && [ -f "$root/apps/web/.env.local" ]; then
	url="$(sed -n 's/^VITE_CONVEX_URL=//p' "$root/apps/web/.env.local" | tr -d '"')"
fi

local_config="$apple/Config/Local.xcconfig"
if [ -z "${APPLE_TEAM_ID:-}" ] && [ -f "$local_config" ]; then
	APPLE_TEAM_ID="$(sed -n 's/^DEVELOPMENT_TEAM = //p' "$local_config")"
fi

{
	echo "// Written by scripts/apple.sh; not committed."
	if [ -n "$url" ]; then
		echo "SPORTSBALL_CONVEX_URL = $(printf '%s' "$url" | sed 's#//#/$()/#')"
	fi
	if [ -n "${APPLE_TEAM_ID:-}" ]; then
		echo "DEVELOPMENT_TEAM = $APPLE_TEAM_ID"
	fi
} > "$local_config"

echo "Backend: ${url:-production (no apps/web/.env.local: run pnpm dev first for a local one)}"
(cd "$apple" && xcodegen generate --quiet)
[ "${NO_OPEN:-}" = 1 ] || open "$apple/Sportsball.xcodeproj"
