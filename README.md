# Prime Subtitles

Goal: show a live Chinese translation under English subtitles while watching the native Prime Video app on Mac.

## Step 1 — feasibility probe (`subprobe`)

Question: can a Mac app *see* Prime Video's subtitles? It captures the Prime Video window with ScreenCaptureKit,
crops the bottom third, OCRs it with Vision (accurate, en-US) and prints each new subtitle with a timestamp.
If Prime Video's DRM blanks the captured video, the frames come back black and the probe says so.

### Run it

```bash
swift build -c release
.build/release/subprobe --list                 # see capturable windows
.build/release/subprobe --duration 60          # finds the Prime Video app window automatically
.build/release/subprobe --app safari           # or target a browser window playing primevideo.com
.build/release/subprobe --image some-frame.png # OCR a saved PNG without capturing
```

1. Grant Screen Recording to the app you run it from (Terminal, iTerm…):
   System Settings → Privacy & Security → Screen & System Audio Recording. Quit and reopen that app.
2. Open Prime Video, play a show with **English subtitles** on, not full-screen at first.
3. Run the probe. It saves `probe-output/frame.png` and `frame-bottom-third.png`.

### What the output means

- `WORKS — subtitles were read from the screen` → approach is viable.
- `⚠️ FRAME IS BLACK` / `BLOCKED` → DRM hides the video. Check `frame.png`: subtitles are sometimes drawn
  as a separate layer and still visible even when the video is black — OCR still works in that case.
- Frames visible but no text → subtitles off, or not in the bottom third.

`swift test` runs the unit tests for the pure logic (window matching, crop, black-frame detection, subtitle change detection).
