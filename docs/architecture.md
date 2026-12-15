# Architecture

## Undertitle Web (iPhone / iPad)

```
 Safari page (primevideo.com, youtube.com, …)
 ┌───────────────────────────────────────────┐
 │ content.js                                 │      background.js        UndertitleWebExtension (Swift)
 │  1. find subtitles ───────────────────────┼──▶ runtime.sendMessage ──▶ sendNativeMessage ──▶ SafariWebExtensionHandler
 │  2. show "original + translation"  ◀──────┼──  { translation }    ◀──                    ◀──  Apple Translation
 └───────────────────────────────────────────┘                                                (TranslationSession)
            popup.html / popup.js: languages, color, pack status        UndertitleWeb app: downloads language packs
```

### Finding the subtitles: two paths

1. **Text tracks** (Prime Video, YouTube in full screen). The player exposes subtitles as `video.textTracks`
   with WebVTT cues. Undertitle edits each upcoming cue in place: the text becomes
   `original + "\n" + <c.undertitle>translation</c>`, styled with `::cue(.undertitle)`.
   - Cues are translated ahead of time (from 1 s ago to 2 min ahead), so the translation is ready when the cue
     shows.
   - The site's original text is remembered per cue, and the cue text is always *set* from it, never appended
     to. That keeps translations from stacking when the player rewrites cues.
   - Track modes are never changed, because switching them makes subtitles flash.
   - In full screen, Safari draws the cues itself. Translated cues get `line = 91%` so they don't sit on the edge.
2. **Caption elements** (YouTube in the page, other sites). The content script looks for known caption
   selectors (`.ytp-caption-segment`, Prime's `.atvwebplayersdk-captions-text`, then generic `captions-text`
   classes). It clones the site's last caption line inside the site's own caption box and puts the
   translation in it, so it inherits the same font and size.
   - When the site draws a separate bar per text run, the box becomes one rounded box around both lines.
   - In the page player the box is pinned near the bottom of the video, and the translated line keeps its space
     between captions, so nothing jumps.

### Translating

- `background.js` relays `translate`, `status` and `statuses` messages to the containing app's extension with
  `browser.runtime.sendNativeMessage`. It returns the Promise; `sendResponse` doesn't work there on iOS.
- `SafariWebExtensionHandler` runs `TranslationSession(installedSource:target:)`, one cached session per pair,
  with a 6 s timeout.
  - The source language comes from the track's language tag, the menu, or `NLLanguageRecognizer`.
  - Lines already in the target language return `same` and aren't repeated.
- Language packs can't be downloaded from an extension: Apple's download sheet needs app UI. When a pack is
  missing, the handler answers `missing`. The page shows a prompt, and the menu's **Download** button opens
  `undertitle-web://download?source=…&target=…`. The app then runs `.translationTask` + `prepareTranslation()`.
- `LanguageAvailability().status(from:to:)` gives each pair's state (installed / supported / unsupported) to the
  menu and the app.

### Settings and localization

- Settings live in `browser.storage.local`: `source` ("" = automatic), `target`, `color` and `lastSource` (detected).
  The content script listens for changes and re-translates.
- The extension UI uses `_locales/*/messages.json` (8 languages). Language names come from `Intl.DisplayNames` in
  the device language. The app uses a String Catalog (`App/Localizable.xcstrings`).

## Undertitle for Mac

```
 ScreenCaptureKit ──▶ crop bottom of player ──▶ Vision OCR ──▶ clean-up & change detection ──▶ translator ──▶ overlay
 (player window,       (above the progress      (accurate)     (SubtitleCore: merge lines,     (Apple or     (borderless window
  PiP or full screen)   bar, ignores controls)                  skip cast names, sound caps)   chat API)      under the subtitles)
```

- **Finding the player:** `VideoSource.known` matches native apps by bundle ID and browser tabs by title. It
  prefers the Picture in Picture window and re-finds the player when the window changes (full screen, PiP on/off).
- **DRM:** protected video is captured as a black or grey picture, but subtitles are drawn as a separate layer and
  stay readable. Black frames are detected and reported.
- **Translators:** `AppleTranslator` (Translation framework) or `ChatAPITranslator` (any OpenAI-compatible
  `/chat/completions` API, DeepSeek by default), with nearby lines as context. The API key is kept in the Keychain.
- **Overlay:** a transparent, click-through window placed right under the detected subtitle lines. Text size
  follows the video size.

Pure logic lives in `Sources/SubtitleCore` and is covered by `swift test`.

## Research prototypes

`ios/UndertitleProbe.xcodeproj` (screen broadcast + OCR) and `ios/PiPProbe` (floating PiP window + listening)
were built to test other ways of reaching the Prime Video app on iOS. Both hit platform limits; see
[research/iphone-approaches.md](research/iphone-approaches.md).
