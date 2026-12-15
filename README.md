<p align="center">
  <img src="docs/images/icon.png" width="128" alt="Undertitle icon">
</p>

<h1 align="center">Undertitle</h1>

<p align="center">
  <b>Learn a language from the shows you already watch.</b><br>
  Undertitle puts a live translation right under the original subtitles: on iPhone and iPad in Safari, and on the Mac in any video app.
</p>

<p align="center">
  <img alt="iOS 26+" src="https://img.shields.io/badge/iOS%20%2F%20iPadOS-26%2B-black">
  <img alt="macOS 26+" src="https://img.shields.io/badge/macOS-26%2B-black">
  <img alt="On-device translation" src="https://img.shields.io/badge/translation-on--device-2ea44f">
  <img alt="Version" src="https://img.shields.io/badge/version-1.0.0-blue">
  <img alt="MIT License" src="https://img.shields.io/badge/license-MIT-lightgrey">
</p>

<p align="center">
  <a href="https://github.com/BlakeHu0930/UnderTitle/releases/latest/download/Undertitle.dmg"><img alt="Download for Mac" src="https://img.shields.io/badge/Download%20for%20Mac-Undertitle.dmg-0a84ff?style=for-the-badge&logo=apple&logoColor=white" height="40"></a>
  &nbsp;
  <a href="docs/user-guide.md#iphone-and-ipad"><img alt="iPhone and iPad setup" src="https://img.shields.io/badge/iPhone%20%26%20iPad-setup%20guide-333333?style=for-the-badge&logo=safari&logoColor=white" height="40"></a>
</p>

---

Streaming services let you pick **one** subtitle language. Undertitle shows two lines: the original
(say, English) and, right under it, its translation (say, Chinese) in the same caption box, so you can follow
the story and pick up the language at the same time.

```
            You're not going anywhere tonight.
            你今晚哪儿也别想去。
```

## Features

- **Two lines, one caption box.** The translation sits right under the original line, in the same font and
  size, in light yellow (or white).
- **Works where you watch.** Prime Video and YouTube in Safari on iPhone and iPad, plus other sites whose captions
  are text tracks or caption elements. On the Mac, any app: the Prime Video app, Netflix, Disney+, Apple TV,
  YouTube, VLC, IINA…
- **Any language pair Apple Translation offers.** About 20 languages, including English, Chinese (Simplified
  and Traditional), Japanese, Korean, Spanish, French, German, Italian, Portuguese, Russian, Arabic, Hindi,
  Vietnamese, Thai, Indonesian, Turkish, Polish, Dutch and Ukrainian. The subtitle language is detected
  automatically.
- **Private and offline by default.** Translation runs on your device with Apple's Translation framework.
  No account, no server, no tracking.
- **Optional AI translation on the Mac.** Plug in a DeepSeek key (or any OpenAI-compatible API) for more
  natural, context-aware translations. The key is stored in the Keychain.
- **Speaks your language.** The app and the extension follow the device language: English, 简体中文, 繁體中文,
  日本語, 한국어, Español, Français, Deutsch.
- **Clear language-pack status.** Every language shows whether it's downloaded. If one is missing, one tap
  downloads it.

<p align="center">
  <img src="docs/images/guide/youtube-page-player.jpg" width="520" alt="Japanese subtitle with its Chinese translation"><br>
  <img src="docs/images/guide/prime-video-safari.jpg" width="520" alt="Prime Video in Safari: English subtitle with Chinese translation">
</p>

<p align="center">
  <img src="docs/images/guide/extension-menu.jpg" width="380" alt="The Undertitle menu in Safari">
  &nbsp;
  <img src="docs/images/guide/app-home.jpg" width="300" alt="The Undertitle Web app">
  <br><sub>Left: the extension menu in Safari. Right: the Undertitle Web app.</sub>
</p>

## Get started

| You want to… | Use | Guide |
|---|---|---|
| Watch Prime Video, YouTube… on **iPhone / iPad** | **Undertitle Web**: app + Safari extension | [User guide → iPhone & iPad](docs/user-guide.md#iphone-and-ipad) |
| Watch in **any app on the Mac** (incl. the Prime Video app) | **Undertitle for Mac**: menu bar app | [User guide → Mac](docs/user-guide.md#mac) |
| Build it yourself | Xcode 27 / Swift 6 | [Building](docs/building.md) |

### iPhone and iPad in 60 seconds

1. Install **Undertitle Web** (see [Building](docs/building.md#iphone-and-ipad) until it's on the App Store).
2. **Settings → Apps → Safari → Extensions → Undertitle**: turn it on and allow it on the websites you watch on.
3. Open primevideo.com or youtube.com in Safari, start a video and turn on subtitles.
4. The translation appears under each line. Tap the **extensions menu** (left of the address bar) → **Undertitle**
   to choose the languages and the color.

> **Why Safari and not the Prime Video app?** iOS doesn't let any app draw over another app's video. Prime Video
> also stops playback while the screen is shared or recorded (HDCP). A Safari extension can work inside the
> web player instead. See [the research notes](docs/research/iphone-approaches.md).

### Mac in 60 seconds

1. [Download **Undertitle.dmg**](https://github.com/BlakeHu0930/UnderTitle/releases/latest/download/Undertitle.dmg), open it and drag **Undertitle** to **Applications**.
2. Open it. It lives in the menu bar. Allow **Screen Recording** when asked, then quit and reopen it.
3. Play a show with subtitles on. The translation appears right under them, even in full screen.

## How it works

| | iPhone / iPad (Safari extension) | Mac (menu bar app) |
|---|---|---|
| **Reads subtitles from** | The web player's text-track cues, or its caption elements | The player window, with ScreenCaptureKit + Vision OCR |
| **Translates with** | Apple Translation in the containing app, via native messaging | Apple Translation, or DeepSeek / OpenAI-compatible API |
| **Shows the translation** | Inside the player's own caption box | A transparent overlay window just under the subtitles |

More detail in [Architecture](docs/architecture.md).

## Repository layout

```
ios/SafariExt/          Undertitle Web: iPhone/iPad app + Safari web extension (the product)
  App/                  SwiftUI app: language packs, downloads, onboarding
  Extension/            Native handler (Apple Translation) + Resources/ (content script, menu, locales)
  tests/                Node tests for the content script's pure logic
Sources/Undertitle/     Undertitle for Mac: menu bar app (capture → OCR → translate → overlay)
Sources/SubtitleCore/   Shared, tested logic for the Mac app (window matching, crop, change detection)
Sources/subprobe/       Command-line probe used to test screen capture + OCR on a video app
Tests/                  Swift tests (swift test)
ios/PiPProbe, ios/UndertitleProbe.xcodeproj, ios/Broadcast
                        Research prototypes for iPhone (screen broadcast, PiP); not shipped
design/                 Icon, drawn in code
docs/                   User guide, building, architecture, privacy, research notes
scripts/                build-app.sh (Mac), build-ios.sh (iPhone/iPad), package.sh (release files)
```

## Documentation

- [User guide](docs/user-guide.md): illustrated setup, permissions, settings, language packs, troubleshooting
- [Release notes 1.0.0](docs/releases/v1.0.0.md)
- [Building](docs/building.md): requirements, signing, build and install, tests, release packaging
- [Architecture](docs/architecture.md): how subtitles are found, translated and drawn
- [Privacy](docs/privacy.md): what stays on your device (everything, by default)
- [Changelog](CHANGELOG.md)
- Research notes: [Mac screen capture](docs/research/mac-screen-capture.md) ·
  [iPhone approaches](docs/research/iphone-approaches.md) · [iOS broadcast probe](docs/research/ios-broadcast-probe.md)

## Roadmap

- Safari on the Mac (the same extension, packaged for macOS)
- Chrome and Edge versions of the extension
- Optional AI translation (DeepSeek and others) on iPhone and iPad
- Tap a word to look it up; save lines to review later

## License

[MIT](LICENSE) © 2026 Xiang

## Acknowledgements

Built on Apple's [Translation](https://developer.apple.com/documentation/translation),
[Vision](https://developer.apple.com/documentation/vision),
[ScreenCaptureKit](https://developer.apple.com/documentation/screencapturekit) and
[Safari Web Extensions](https://developer.apple.com/documentation/safariservices/safari-web-extensions).
Undertitle is an independent project and isn't affiliated with Amazon, YouTube, Netflix or any streaming service.
