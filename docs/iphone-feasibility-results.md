# iPhone feasibility results — 2026-12-15

Setup: iPhone 16 Pro, Prime Video app, Undertitle Probe (ReplayKit broadcast upload extension + Vision OCR),
installed with a free Personal Team (App Groups worked).

## Finding

**Prime Video refuses to play while the screen is being broadcast.** As soon as the broadcast was running
(red recording indicator), Prime Video showed: "This video can't play on your device because it doesn't meet
HDCP content protection standards". So there are no subtitles on screen to read: the screen-capture approach
cannot work for Prime Video on iOS. (On macOS the same app keeps playing and only the picture is blanked,
which is why Undertitle works there.)

Other DRM streaming apps on iOS (Netflix, Disney+, Max…) are expected to behave the same way; apps without
this check (YouTube, VLC, Infuse with local files) would likely work.

## Options that remain for iPhone/iPad

1. Watch Prime Video on the Mac with Undertitle (works today).
2. An iOS Undertitle for players that allow capture (YouTube, local files) — the probe already covers the
   reading part.
3. Camera mode: point the iPhone at a TV/laptop and OCR the subtitles through the camera (no DRM involved,
   but needs a stand and gives a weaker picture).

## Update — Safari web extension works (2026-12-15)

Prime Video plays at primevideo.com in iPhone Safari (Amazon's own web player). Its subtitles are a
**video text track** (WebVTT cues) that Safari renders itself, not page elements.

Undertitle Web (ios/SafariExt) v4 works on iPhone 16 Pro / iOS 27.3: the content script reads the cues of
the showing track, sends each upcoming line (current position → +2 min) through the background script to the
app's native handler, which translates it on the device with Apple Translation (`TranslationSession`), and
appends the translation to the cue's own text (`<c.undertitle>` styled yellow via `::cue`). Prime keeps
control of which track shows, so nothing flashes.

Lessons:
- Changing which track is showing fights Prime's player (flashing) — edit the cues in place instead.
- Safari's background listener must return a Promise (sendResponse + `return true` never answered).
- Safari keeps the old extension code until Safari is quit; reloading the page is not enough.
- The extension's diagnostic file in the App Group never appeared; to investigate later.
