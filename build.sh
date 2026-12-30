#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
swift build -c release
bin="$(swift build -c release --show-bin-path)"
# Sign outside cloud-synced directories, which may attach Finder metadata.
stage="$(mktemp -d)"
trap 'rm -rf "$stage"' EXIT
app="$stage/IP Bar.app"
icons="$stage/IPBar.iconset"
mkdir -p "$icons" "$app/Contents/MacOS" "$app/Contents/Resources"
swift Scripts/Icon.swift "$icons"
iconutil -c icns "$icons" -o "$app/Contents/Resources/IPBar.icns"
install -m 755 "$bin/IPBar" "$app/Contents/MacOS/IPBar"
install -m 644 Resources/Info.plist "$app/Contents/Info.plist"
if [[ -n "${IPBAR_BUNDLE_ID:-}" ]]; then
    plutil -replace CFBundleIdentifier -string "$IPBAR_BUNDLE_ID" "$app/Contents/Info.plist"
fi
bundleID="$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")"
# Local Radar integration is opt-in. No credentials are packaged.
install -m 644 Scripts/Radar.mjs "$app/Contents/Resources/Radar.mjs"
if [[ "${IPBAR_RADAR:-0}" == 1 ]]; then
    nodePath="$(command -v node || true)"
    wranglerPath="$(command -v wrangler || npx --offline --package wrangler -c 'command -v wrangler' 2>/dev/null || true)"
    if [[ ! -x "$nodePath" || ! -x "$wranglerPath" ]]; then
        echo "Radar requires Node.js and Wrangler. Install both or omit IPBAR_RADAR=1." >&2
        exit 1
    fi
    plutil -insert RadarNode -string "$nodePath" "$app/Contents/Info.plist"
    plutil -insert RadarWrangler -string "$wranglerPath" "$app/Contents/Info.plist"
fi
codesign --force --sign - "$app"
codesign --verify --strict "$app"
destination="${1:-$PWD/.build}/IP Bar.app"
if [[ -e "$destination" ]] && [[ "$(plutil -extract CFBundleIdentifier raw "$destination/Contents/Info.plist")" != "$bundleID" ]]; then
    echo "An app with a different bundle ID already exists at $destination. Nothing was replaced." >&2
    exit 1
fi
ditto --noextattr "$app" "$destination"
echo "$destination"
