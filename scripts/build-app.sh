#!/bin/zsh
# Builds build/DualSub.app (menu bar app, no Dock icon) from the Swift package.
set -euo pipefail
cd "$(dirname "$0")/.."
swift build -c release --product DualSub
BIN="$(swift build -c release --show-bin-path)/DualSub"
APP=build/DualSub.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp "$BIN" "$APP/Contents/MacOS/DualSub"
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.dualsub.mac</string>
  <key>CFBundleName</key><string>DualSub</string>
  <key>CFBundleDisplayName</key><string>DualSub</string>
  <key>CFBundleExecutable</key><string>DualSub</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>NSScreenCaptureUsageDescription</key><string>DualSub reads the subtitles of the video you are watching so it can translate them.</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
