#!/bin/zsh
# Builds Undertitle Web (iPhone/iPad app + Safari extension) and, with --install, puts it on a connected device.
#
#   scripts/build-ios.sh                 # build for a device
#   scripts/build-ios.sh --install       # build and install on the connected iPhone/iPad
#
# Signing: set your Apple team ID once, either as DEVELOPMENT_TEAM in the environment or in scripts/.team
# (gitignored). A free Apple ID's "Personal Team" works. Find it in Xcode → Settings → Accounts.
set -euo pipefail
cd "$(dirname "$0")/.."
TEAM="${DEVELOPMENT_TEAM:-$(cat scripts/.team 2>/dev/null || true)}"
if [[ -z "$TEAM" ]]; then
  echo "Set your team ID: echo YOURTEAMID > scripts/.team   (or export DEVELOPMENT_TEAM=...)" >&2; exit 1
fi
cd ios/SafariExt
DEVICE=$(xcrun devicectl list devices 2>/dev/null | awk '/connected|available \(paired\)/ && /iPhone|iPad/ {for(i=1;i<=NF;i++) if ($i ~ /^[0-9A-F-]{25,}$/) {print $i; exit}}')
DEST=${DEVICE:+id=$DEVICE}
xcodebuild -project UndertitleWeb.xcodeproj -scheme UndertitleWeb -configuration Release \
  -destination "${DEST:-generic/platform=iOS}" -allowProvisioningUpdates \
  DEVELOPMENT_TEAM="$TEAM" SYMROOT="$PWD/build" build | grep -E "error:|warning: .*signing|BUILD" || true
APP="$PWD/build/Release-iphoneos/UndertitleWeb.app"
[[ -d "$APP" ]] || { echo "Build failed" >&2; exit 1; }
echo "Built $APP"
if [[ "${1:-}" == "--install" ]]; then
  [[ -n "$DEVICE" ]] || { echo "No iPhone/iPad connected" >&2; exit 1; }
  xcrun devicectl device install app --device "$DEVICE" "$APP"
  echo "Installed. On the device: Settings → Apps → Safari → Extensions → Undertitle → on. Quit Safari once."
fi
