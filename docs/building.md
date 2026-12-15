# Building Undertitle

## Requirements

- macOS 26 or later, **Xcode 27** (Swift 6.2+)
- For iPhone/iPad: a device on iOS/iPadOS 26+, with **Developer Mode** on, and an Apple ID added in
  Xcode → Settings → Accounts. A free Apple ID works (apps then expire after 7 days; reinstall to renew).
- Node.js 18+ only to run the extension's tests

## iPhone and iPad

The project is `ios/SafariExt/UndertitleWeb.xcodeproj`: the **UndertitleWeb** app with the
**UndertitleWebExtension** Safari web extension inside.

### Signing

Bundle identifiers must be unique per developer team. If you aren't the original developer, change these
before the first build (search the project for `mga42`):

| What | Default |
|---|---|
| App | `app.undertitle.web.mga42` |
| Extension | `app.undertitle.web.mga42.extension` (must start with the app's ID) |
| App Group | `group.app.undertitle.web.mga42` (in both `.entitlements` files and `Shared/WebShared.swift`) |
| Native messaging target | `app.undertitle.web.mga42` in `Extension/Resources/background.js` |

Then either open the project in Xcode and choose your team under **Signing & Capabilities** for both targets,
or use the script below.

### Build and install from the command line

```bash
echo YOURTEAMID > scripts/.team        # once; gitignored. Xcode → Settings → Accounts shows the team ID
scripts/build-ios.sh --install         # builds Release and installs on the connected iPhone/iPad
```

Then on the device: **Settings → Apps → Safari → Extensions → Undertitle → on**. After every reinstall,
**quit Safari** (swipe it away). Safari keeps running the previous extension until it's restarted.

### Build from Xcode

Open `ios/SafariExt/UndertitleWeb.xcodeproj`, select the **UndertitleWeb** scheme and your device, and Run.

## Mac

```bash
scripts/build-app.sh                   # → build/Undertitle.app (ad-hoc signed)
open build/Undertitle.app
```

The app is a Swift package target (`Sources/Undertitle`). `swift build` builds everything;
`swift run Undertitle` runs it without packaging, but Screen Recording permission then belongs to your terminal.

## Tests

```bash
swift test                                   # Mac: window matching, crop, OCR clean-up, change detection
node --test ios/SafariExt/tests/content.test.js   # Extension: caption normalisation, cue editing, placement
```

## Release packaging

```bash
scripts/package.sh
```

This writes to `releases/` (gitignored):

| File | What |
|---|---|
| `Undertitle.dmg` | The Mac app as a disk image (drag to Applications). No version in the name, so `releases/latest/download/Undertitle.dmg` always links to the newest one |
| `Undertitle-mac-<version>.zip` | The Mac app, ready to unzip and run |
| `Undertitle-safari-extension-<version>.zip` | The extension's web files (manifest, scripts, menu, locales) |
| `SHA256SUMS-<version>.txt` | Checksums |

Attach them to a GitHub Release with the matching `v<version>` tag. The iPhone/iPad app is distributed through
Xcode, TestFlight or the App Store, not as a file.

**Versions** live in `ios/SafariExt/Extension/Resources/manifest.json` (extension), `VERSION` at the top of
`content.js` (shown in the on-page label), `MARKETING_VERSION` in the Xcode project (iOS app) and
`scripts/build-app.sh` (Mac app). Keep them in step.

For a public Mac release, sign with a Developer ID and notarize (`xcrun notarytool`) so Gatekeeper doesn't warn.

## The capture probe (`subprobe`)

A command-line tool to check whether a video app's subtitles can be read from the screen:

```bash
swift build -c release
.build/release/subprobe --list                 # capturable windows; known players marked ▶
.build/release/subprobe --duration 60          # auto-detect the player, print each new subtitle
.build/release/subprobe --app netflix          # prime, netflix, disney, apple tv, youtube, vlc, iina…
.build/release/subprobe --region 0.25          # OCR only the bottom 25% of the window
.build/release/subprobe --image frame.png      # OCR a saved PNG
```

Known services live in `VideoSource.known` (`Sources/SubtitleCore/SubtitleCore.swift`).
