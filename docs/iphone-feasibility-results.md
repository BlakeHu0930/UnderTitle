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
