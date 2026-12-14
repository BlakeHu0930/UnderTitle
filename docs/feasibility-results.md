# Step 1 feasibility results — 2026-12-14

Setup: macOS 26.6.2, Xcode 27.2, native Prime Video app, *Teen Wolf* S1E1 with English (SDH) subtitles,
playing in macOS Picture in Picture. Probe run from Terminal with Screen Recording allowed.

## Findings

1. **DRM blanks the video, not the subtitles.** Captured PiP frames show a flat dark-grey picture
   (luma ≈ 29 everywhere), but Prime Video draws subtitles as a separate layer that *is* captured.
2. **OCR reads them well.** Vision (accurate, en-US) read 30+ distinct subtitle lines over ~2 minutes, e.g.
   "It was too dark to see much, / but I'm pretty / sure it was a wolf.", in **~100–160 ms** per frame
   (first frame ~400 ms while Vision warms up). Sound captions like `[GROWLING]` come through too.
3. **Picture in Picture matters.** When the show plays in PiP, the Prime Video main window only shows the
   details page; the subtitles are in the system PiP window (`com.apple.PIPAgent`). The matcher now prefers it.
4. **OCR quirks to handle in the MVP:** `l've` / `l am` (lowercase L for I), two subtitle cues merged
   when they overlap (`...you know.Uh-huh.`), sound captions mixed with speech (`[GRUNTS]Ooh!`).
5. **Full screen works too.** In full screen the captured video is pure black (luma 0) and the subtitles are
   still readable: "My mom was / a buyer for a boutique / back in San Francisco." in ~130–200 ms.
   A full-screen app lives on its own Space, so windows must be listed with `onScreenWindowsOnly: false`.
6. **The window changes under us** (leaving full screen, PiP on/off): capture then fails with
   "Failed to start stream". The probe now re-finds the player after 3 failed captures.
7. A browser tab on the App Store page for Prime Video was mistaken for a player; store/sign-in pages are now ignored.
8. Not yet tested: Netflix in a browser.

## Conclusion

Screen capture + OCR is viable for Prime Video on Mac. Proceed to step 2 (overlay + translation).
