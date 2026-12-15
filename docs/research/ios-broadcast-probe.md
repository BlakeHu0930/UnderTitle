# Undertitle Probe (iPhone / iPad feasibility test)

Question: on iOS, can an app read Prime Video's subtitles? iOS doesn't let apps capture other apps,
except through a **screen broadcast** (ReplayKit Broadcast Upload Extension) that the user starts from
Control Center or the in-app button. This probe receives the broadcast, OCRs the bottom 40% of the picture
twice a second with Vision, and shows in the app: frames seen, whether they're black (DRM), the subtitle
lines read, and the latest frame.

- `App/` — the app: start button (`RPSystemBroadcastPickerView`), results screen.
- `Broadcast/` — the broadcast extension (`SampleHandler`). ~50 MB memory limit: OCR runs on the pixel buffer
  directly with a region of interest, snapshots are 480 px JPEGs.
- `Shared/` — App Group folder the two share (`group.app.undertitle.probe.mga42`).

Install on your own iPhone with a free Apple ID: Xcode → Settings → Accounts → add Apple ID; connect the
iPhone, enable Developer Mode; open `UndertitleProbe.xcodeproj`, pick your Personal Team for both targets
under Signing & Capabilities, select the iPhone and Run. Free-account apps expire after 7 days.
