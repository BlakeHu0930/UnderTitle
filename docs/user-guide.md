# User guide

- [iPhone and iPad](#iphone-and-ipad): Undertitle Web, the Safari extension
- [Mac](#mac): Undertitle for Mac, the menu bar app
- [Troubleshooting](#troubleshooting)

---

## iPhone and iPad

Undertitle Web is an app with a Safari extension inside. The app manages language packs; the extension does the
work in Safari.

**Requirements:** iOS / iPadOS 26 or later, Safari.

### 1. Turn on the extension

1. Install **Undertitle Web** ([how to build and install](building.md#iphone-and-ipad)).
2. Open **Settings → Apps → Safari → Extensions → Undertitle**.
3. Turn it **on** and set **Permissions** to *Allow* for the websites you watch on (or *All Websites*).

### 2. Watch something

1. In Safari, open a video site: **primevideo.com**, **youtube.com**, or another site with subtitles.
2. Start a video and turn on the site's subtitles in the language you're learning, for example English.
3. The translation appears under each subtitle line, in the same caption box.

It works in the page player and in full screen. A small label at the top of the page confirms Undertitle
found the subtitles. It hides itself after a few lines.

### 3. Choose languages and color

Tap the **extensions menu** (the icon left of the address bar) → **Undertitle**:

| Setting | What it does |
|---|---|
| **Subtitles** | The language of the site's subtitles. *Automatic* detects it and shows what it found. |
| **Translate to** | The language of the line underneath. Each entry shows its pack status (✓ / ↓ / ✕). |
| **Color** | Light yellow (default) or white, for the translated line. |

The status light next to **UNDERTITLE** is green when the chosen pair is ready, amber when its language pack
still needs downloading.

### 4. Language packs

Apple Translation needs a language pack for each pair, once. After that it works offline.

- **From Safari:** if a pack is missing, the menu shows **Download [language]**. Tap it. Undertitle Web opens
  and starts the download. Apple shows a confirmation sheet. Go back to Safari when it's done, and translation
  starts by itself.
- **From the app:** open **Undertitle Web** → **Translate into**. Every language shows its status:
  - ✓ green: **Downloaded**
  - ↓ blue: **Not downloaded · tap to download**. Tap it, and a ring shows the download in progress.
  - — grey: **Not available** for this pair
- Packs are shared with Apple's Translate app and system translation. **Settings → Apps → Translate →
  Downloaded Languages** lists and removes them.

### 5. Language of the app

The app and the extension follow the device language: English, Simplified Chinese, Traditional Chinese,
Japanese, Korean, Spanish, French or German. Other languages show English. Change it in **Settings → General →
Language & Region**.

---

## Mac

Undertitle for Mac reads the subtitles from the screen and draws the translation just under them. It works with
any player: the Prime Video app, Netflix, Disney+ or Apple TV in a browser or app, YouTube, VLC, IINA…, in a
window, in Picture in Picture or in full screen.

**Requirements:** macOS 26 or later.

### Install

1. Download `Undertitle-mac-1.0.0.zip` from the [Releases](../../../releases) page and unzip it.
2. Move **Undertitle.app** to **Applications** and open it.
   The first time, macOS may say it can't check the developer: open **System Settings → Privacy & Security** and
   click **Open Anyway**.
3. Undertitle lives in the **menu bar** (no Dock icon).
4. Allow **Screen Recording** when asked: **System Settings → Privacy & Security → Screen & System Audio
   Recording → Undertitle**. Then quit and reopen Undertitle.

### Use

Play a show with subtitles on. Undertitle finds the player, reads each new subtitle and shows its translation
right underneath. The menu bar icon shows what it's doing. **Stop** / **Start** pauses it.

### Settings (menu bar → Settings…)

| Section | Options |
|---|---|
| **Languages** | *Subtitles are in* and *Translate to*. *Language packs* shows each pack, with **Download…** for missing ones. |
| **Translation** | *Translate with*: **Apple Translation** (free, on-device) or **DeepSeek / OpenAI-compatible API**. For the API: base URL (DeepSeek: `https://api.deepseek.com`, model `deepseek-chat`), your API key (saved in the Keychain) and the model. |
| **Display** | Automatic text size (follows the video size) or a fixed size. Translate sound captions like `[DOG WHIMPERING]` or skip them. |
| **Only watch this app or window** | Leave empty to detect the player automatically, or type an app name or window title. |

Subtitles below the player's progress bar, cast names and player controls are ignored.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| **Nothing appears in Safari** | Check the extension is on and allowed for the site (Settings → Apps → Safari → Extensions). Make sure the site's subtitles are on. Reload the page. |
| **Still the old behavior after an update** | Safari keeps the old extension until it's restarted. Swipe Safari away in the app switcher and open it again. |
| **"Language pack isn't downloaded"** on the video | Extensions menu → Undertitle → **Download**, or download it in the Undertitle Web app. |
| **No translation, but the subtitles are already in my language** | That's on purpose: a line already in the target language isn't repeated. |
| **"Apple's translation doesn't offer X → Y"** | Apple Translation has no model for that pair. Pick another target language. |
| **Prime Video app on iPhone/iPad** | Not possible: iOS doesn't let apps draw over other apps, and Prime blocks screen capture. Use primevideo.com in Safari. |
| **Mac: black frames / nothing read** | Check Screen Recording permission and reopen the app. DRM may blank the picture, but the subtitles are usually still readable. |
| **Mac: API translation fails** | Check the key, base URL and model in Settings. The menu shows the HTTP error. |
