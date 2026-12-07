#!/usr/bin/env sh
# Workers Builds deploy command for the two long-lived environments: Convex,
# then the Worker. Previews: scripts/preview-build.sh. See docs/deploy.md and
# docs/release.md.
#
#   main      production  Convex harmless-coyote-806   Worker sportsball          sportsball.live
#   staging   staging     Convex dashing-donkey-946    Worker sportsball-staging  staging.sportsball.live
set -eu
cd "$(dirname "$0")/.."

PRODUCTION=harmless-coyote-806

branch="${WORKERS_CI_BRANCH:-$(git rev-parse --abbrev-ref HEAD)}"
: "${CONVEX_DEPLOY_KEY:?CONVEX_DEPLOY_KEY (the deploy key for this branch) is not set}"
# Keys look like prod:<deployment>|<secret>. Each branch takes only its own
# deployment's key: any other would point this site at someone else's data.
deployment="$(printf '%s' "$CONVEX_DEPLOY_KEY" | sed -n 's/^prod:\([^|]*\)|.*/\1/p')"
[ -n "$deployment" ] || { echo "cloudflare-deploy: CONVEX_DEPLOY_KEY is not a production-type key (prod:…); refusing to deploy" >&2; exit 1; }

case "$branch" in
main)
	[ "$deployment" = "$PRODUCTION" ] || { echo "cloudflare-deploy: main deploys only to $PRODUCTION (key is for $deployment)" >&2; exit 1; }
	env=""
	check=""
	;;
staging)
	[ "$deployment" != "$PRODUCTION" ] || { echo "cloudflare-deploy: staging got the production key; refusing to deploy" >&2; exit 1; }
	env=staging
	# Convex refuses a production-type key on any branch Workers Builds
	# doesn't call production. Staging's key is one on purpose, checked above.
	check="--check-build-environment disable"
	;;
*) echo "cloudflare-deploy: deploys only from main or staging (on $branch)" >&2; exit 1 ;;
esac

# The Cloudflare Vite plugin builds the Worker config for this environment
# (wrangler.jsonc "env"); empty means the top level, production.
export CLOUDFLARE_ENV="$env"
# shellcheck disable=SC2086 # $check is empty or two words
(cd packages/backend && npx convex deploy $check \
	--cmd "sh ../../scripts/build-web.sh" --cmd-url-env-var-name VITE_CONVEX_URL)
cd apps/web && npx wrangler deploy
