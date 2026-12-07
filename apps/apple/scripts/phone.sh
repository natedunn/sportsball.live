#!/bin/sh
# `pnpm apple:phone`: deploy this worktree's backend to a branch Convex preview,
# build Sportsball (dev) pointed at it, install on the paired iPhone over Wi-Fi,
# and open it. See apps/apple/README.md.
#
# Needs:
# - Convex preview deploy key at ~/.config/sportsball/convex-preview-deploy-key (mode 600)
# - iPhone paired in Xcode → Devices, Developer Mode on, same Wi-Fi, unlocked
#   (set PHONE=<udid> if several iPhones are paired)
set -eu

root="$(git rev-parse --show-toplevel)"
apple="$root/apps/apple"
scheme=Sportsball
bundle=live.sportsball.dev

command -v xcodegen > /dev/null || {
	echo "xcodegen is missing: brew install xcodegen" >&2
	exit 1
}

# Pick the paired iPhone: PHONE env var, or the single reachable paired physical iOS device.
phone="${PHONE:-}"
if [ -z "$phone" ]; then
	devices="$(mktemp)"
	trap 'rm -f "$devices"' EXIT
	xcrun devicectl list devices --json-output "$devices" > /dev/null
	phone="$(node -e '
		const d = JSON.parse(require("fs").readFileSync(process.argv[1], "utf8")).result.devices
		const ok = d.filter((x) => x.hardwareProperties?.platform === "iOS"
			&& x.hardwareProperties?.reality === "physical"
			&& x.connectionProperties?.pairingState === "paired"
			&& x.connectionProperties?.tunnelState !== "unavailable")
		if (ok.length === 1) console.log(ok[0].hardwareProperties.udid)
		else console.error(ok.length ? "Several iPhones: set PHONE=<udid>" : "No paired iPhone in reach: unlock it, same Wi-Fi as this Mac.")
	' "$devices")"
	rm -f "$devices"
	[ -n "$phone" ] || exit 1
fi

key_file="$HOME/.config/sportsball/convex-preview-deploy-key"
[ -f "$key_file" ] || {
	echo "apple:phone: missing preview deploy key at $key_file (Convex → sportsball-live → Settings → Preview deploy keys)" >&2
	exit 1
}
key="$(tr -d '\n' < "$key_file")"
case "$key" in
preview:*) ;;
*) echo "apple:phone: $key_file is not a preview deploy key (expected preview:…); refusing" >&2; exit 1 ;;
esac

name="$(sh "$root/scripts/preview-name.sh")"
case "$name" in
"" | main | staging)
	echo "apple:phone: on $name — using staging backend (branch has no preview)"
	url=""
	;;
*)
	echo "Deploying Convex preview '$name'…"
	out="$(mktemp)"
	(cd "$root/packages/backend" && CONVEX_DEPLOY_KEY="$key" npx convex deploy \
		--preview-name "$name" --preview-run bootstrap:fullBootstrap \
		--cmd "printf %s \"\$CONVEX_URL\" > '$out'" --cmd-url-env-var-name CONVEX_URL)
	url="$(cat "$out")"
	rm -f "$out"
	[ -n "$url" ] || {
		echo "apple:phone: the deploy didn't report the preview's URL" >&2
		exit 1
	}
	(cd "$root/packages/backend" && CONVEX_DEPLOY_KEY="$key" npx convex env --preview-name "$name" \
		set SITE_URL "https://$name.preview.sportsball.live" > /dev/null)
	echo "Backend: $url"
	;;
esac

(cd "$apple" && xcodegen generate --quiet)

derived="$apple/build/phone"
mkdir -p "$derived"
log="$derived/build.log"
echo "Building ${scheme} (dev) for iPhone ($phone)…"
xcodebuild build \
	-project "$apple/Sportsball.xcodeproj" -scheme "$scheme" -configuration Debug \
	-destination "id=$phone" -derivedDataPath "$derived" -allowProvisioningUpdates \
	${url:+SPORTSBALL_CONVEX_URL="$(printf '%s' "$url" | sed 's#//#/$()/#')"} > "$log" 2>&1 || {
	grep -E "error:" "$log" | grep -v "exit code 0" | head -20 >&2
	echo "Build failed; full log: $log" >&2
	exit 1
}

app="$derived/Build/Products/Debug-iphoneos/$scheme.app"
xcrun devicectl device install app --device "$phone" "$app" > /dev/null
echo "Installed Sportsball (dev) ($bundle)."
if ! xcrun devicectl device process launch --device "$phone" "$bundle" > /dev/null 2>&1; then
	echo "Couldn't open it (is the iPhone locked?): open Sportsball (dev) on the phone."
fi
