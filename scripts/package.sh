#!/bin/zsh
# Makes the release files in releases/: the Mac app (zip) and the Safari extension's web files (zip).
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(python3 -c "import json;print(json.load(open('ios/SafariExt/Extension/Resources/manifest.json'))['version'])")
mkdir -p releases
scripts/build-app.sh
ditto -c -k --keepParent build/Undertitle.app "releases/Undertitle-mac-$VERSION.zip"
# Disk image: drag Undertitle onto Applications. Named without a version so
# https://github.com/BlakeHu0930/UnderTitle/releases/latest/download/Undertitle.dmg always works.
DMG_DIR=$(mktemp -d)
cp -R build/Undertitle.app "$DMG_DIR/"
ln -s /Applications "$DMG_DIR/Applications"
rm -f releases/Undertitle.dmg
hdiutil create -volname "Undertitle $VERSION" -srcfolder "$DMG_DIR" -fs HFS+ -format UDZO -ov releases/Undertitle.dmg >/dev/null
rm -rf "$DMG_DIR"
(cd ios/SafariExt/Extension && ditto -c -k Resources "../../../releases/Undertitle-safari-extension-$VERSION.zip")
(cd releases && shasum -a 256 Undertitle.dmg *-"$VERSION".zip)  | tee "releases/SHA256SUMS-$VERSION.txt"
