#!/bin/zsh
# Builds build/Undertitle.app (menu bar app, no Dock icon) from the Swift package.
set -euo pipefail
cd "$(dirname "$0")/.."
# Universal binary: Apple silicon and Intel Macs.
swift build -c release --product Undertitle --arch arm64 --arch x86_64
BIN="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Undertitle"
APP=build/Undertitle.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Undertitle"
cp design/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"   # regenerate: see design/README.md
cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>CFBundleIdentifier</key><string>app.undertitle.mac</string>
  <key>CFBundleName</key><string>Undertitle</string>
  <key>CFBundleDisplayName</key><string>Undertitle</string>
  <key>CFBundleExecutable</key><string>Undertitle</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>26.0</string>
  <key>LSUIElement</key><true/>
  <key>NSScreenCaptureUsageDescription</key><string>Undertitle reads the subtitles of the video you are watching so it can translate them.</string>
</dict></plist>
PLIST
codesign --force --sign - "$APP"
echo "Built $APP"
