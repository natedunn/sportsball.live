#!/bin/sh
# `pnpm apple:testflight`: archive Sportsball as a Release build (production
# backend, live.sportsball.app) and upload to App Store Connect / TestFlight.
#
#   pnpm apple:testflight                archive and upload
#   NO_UPLOAD=1 pnpm apple:testflight    archive and export only
set -eu

root="$(git rev-parse --show-toplevel)"
apple="$root/apps/apple"
scheme=Sportsball

command -v xcodegen > /dev/null || {
	echo "xcodegen is missing: brew install xcodegen" >&2
	exit 1
}

version="$(node -p "require('$root/package.json').version")"
build="$(date -u +%y%m%d.%H%M)"
team="$(sed -n 's/^DEVELOPMENT_TEAM = //p' "$apple/Config/Shared.xcconfig")"
out="$apple/build/testflight/$scheme-$version-$build"
mkdir -p "$out"

auth=""
if [ -n "${ASC_KEY_PATH:-}" ]; then
	auth="-authenticationKeyPath $ASC_KEY_PATH -authenticationKeyID ${ASC_KEY_ID:?} -authenticationKeyIssuerID ${ASC_ISSUER_ID:?}"
fi

(cd "$apple" && xcodegen generate --quiet)

echo "Archiving $scheme $version ($build) for production…"
# shellcheck disable=SC2086
xcodebuild archive -quiet \
	-project "$apple/Sportsball.xcodeproj" -scheme "$scheme" -configuration Release \
	-destination "generic/platform=iOS" -archivePath "$out/$scheme.xcarchive" \
	-allowProvisioningUpdates $auth \
	MARKETING_VERSION="$version" CURRENT_PROJECT_VERSION="$build"

destination=upload
[ "${NO_UPLOAD:-}" = 1 ] && destination=export
cat > "$out/ExportOptions.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>method</key><string>app-store-connect</string>
	<key>destination</key><string>$destination</string>
	<key>teamID</key><string>$team</string>
	<key>signingStyle</key><string>automatic</string>
	<key>manageAppVersionAndBuildNumber</key><false/>
	<key>uploadSymbols</key><true/>
</dict>
</plist>
EOF

echo "Exporting$([ "$destination" = upload ] && echo " and uploading")…"
# shellcheck disable=SC2086
xcodebuild -exportArchive -quiet \
	-archivePath "$out/$scheme.xcarchive" -exportPath "$out" \
	-exportOptionsPlist "$out/ExportOptions.plist" \
	-allowProvisioningUpdates $auth

if [ "$destination" = upload ]; then
	echo "Uploaded $scheme $version ($build). Check App Store Connect → TestFlight in 5–15 minutes."
else
	echo "Exported to $out"
fi
