#!/usr/bin/env sh
# The build that `convex deploy --cmd` runs: apps/web against the deployment it
# names in VITE_CONVEX_URL. Both URLs are set here, so a checkout's .env.local
# (pointing at its local backend) never leaks into a deployed build.
set -eu
: "${VITE_CONVEX_URL:?VITE_CONVEX_URL is not set (run through convex deploy --cmd)}"
VITE_CONVEX_SITE_URL="$(printf '%s' "$VITE_CONVEX_URL" | sed 's#\.convex\.cloud/*$#.convex.site#')"
export VITE_CONVEX_SITE_URL
echo "build-web: $VITE_CONVEX_URL"
pnpm --filter @sportsball/web build
