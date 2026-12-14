# Prime Subtitles

Goal: show a live Chinese translation under English subtitles while watching video on a Mac —
Prime Video, Netflix, Disney+, Apple TV, YouTube, VLC, IINA… native app or browser tab.

## Step 1 — feasibility probe (`subprobe`)

Question: can a Mac app *see* a video app's subtitles? It captures the player window with ScreenCaptureKit,
crops the bottom part (default: bottom third), OCRs it with Vision (accurate, en-US) and prints each new subtitle with a timestamp.
If the service's DRM blanks the captured video, the frames come back black and the probe says so.

### Run it

```bash
swift build -c release
.build/release/subprobe --list                 # capturable windows; known players marked ▶
.build/release/subprobe --duration 60          # auto-detects the largest known player (native apps first)
.build/release/subprobe --app netflix          # pick a service: prime, netflix, disney, apple tv, youtube, vlc, iina…
.build/release/subprobe --app "Some Player"    # any other window: matches app name or window title
.build/release/subprobe --region 0.25          # OCR only the bottom 25% of the window
.build/release/subprobe --image some-frame.png # OCR a saved PNG without capturing
```

1. Grant Screen Recording to the app you run it from (Terminal, iTerm…):
   System Settings → Privacy & Security → Screen & System Audio Recording. Quit and reopen that app.
2. Open a video app (or a browser tab on netflix.com etc.), play a show with **English subtitles** on, not full-screen at first.
3. Run the probe. It saves `probe-output/frame.png` and `frame-bottom-third.png`.

### What the output means

- `WORKS — subtitles were read from the screen` → approach is viable.
- `⚠️ FRAME IS BLACK` / `BLOCKED` → DRM hides the video. Check `frame.png`: subtitles are sometimes drawn
  as a separate layer and still visible even when the video is black — OCR still works in that case.
- Frames visible but no text → subtitles off, or outside the OCR region (try `--region 0.5`).

Known services live in `VideoSource.known` (`Sources/SubtitleCore/SubtitleCore.swift`): add an entry with
bundle IDs (native app) and/or title keywords (browser tab) to support a new one.

`swift test` runs the unit tests for the pure logic (window matching, crop, black-frame detection, subtitle change detection).
