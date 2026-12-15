# Changelog

## 1.0.0 (2026-12-15)

First release.

### Undertitle Web (iPhone / iPad, Safari extension)
- Translation under the original subtitles on Prime Video and YouTube in Safari, in the page player and in
  full screen, and on other sites with text-track or caption-element subtitles.
- Any language pair Apple Translation offers; automatic subtitle-language detection.
- One rounded caption box for both lines, pinned near the bottom of the player, with no jumping between lines.
- Full-screen subtitles lifted slightly off the bottom edge.
- Translated line in light yellow (default) or white.
- Extension menu: subtitle language, target language with pack status (✓ / ↓ / ✕), color, status light, and a
  one-tap language-pack download through the app.
- App: language packs with a status list and App Store-style download progress.
- App and extension follow the device language: en, zh-Hans, zh-Hant, ja, ko, es, fr, de.

### Undertitle for Mac
- Menu bar app: reads subtitles from any player window (including Picture in Picture and full screen) with
  ScreenCaptureKit + Vision and shows the translation right under them.
- Apple Translation (on-device) or DeepSeek / any OpenAI-compatible API, key in the Keychain.
- Ignores player controls, the progress bar area and cast names; optional sound-caption translation; automatic
  text size.

Development history (Safari extension v1–v14, Mac 0.x) is in the git log; tags `mac-v1.0` and
`iphone-safari-v4` mark earlier milestones.
