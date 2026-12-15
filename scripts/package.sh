#!/bin/zsh
# Makes the release files in releases/: the Mac app (zip) and the Safari extension's web files (zip).
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION=$(python3 -c "import json;print(json.load(open('ios/SafariExt/Extension/Resources/manifest.json'))['version'])")
mkdir -p releases
scripts/build-app.sh
ditto -c -k --keepParent build/Undertitle.app "releases/Undertitle-mac-$VERSION.zip"
(cd ios/SafariExt/Extension && ditto -c -k Resources "../../../releases/Undertitle-safari-extension-$VERSION.zip")
shasum -a 256 releases/*-"$VERSION".zip | tee "releases/SHA256SUMS-$VERSION.txt"
