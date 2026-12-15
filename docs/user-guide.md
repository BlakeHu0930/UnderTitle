# Undertitle user guide

Undertitle shows a translation right under the original subtitles of the video you're watching, so you can follow
the story and learn the language at the same time.

<p align="center">
  <img src="images/guide/youtube-page-player.jpg" width="560" alt="Japanese subtitle with its Chinese translation underneath, in one caption box">
</p>

**Contents**

- [iPhone and iPad](#iphone-and-ipad)
  1. [Install the app](#1-install-the-app)
  2. [Turn on the Safari extension (permissions)](#2-turn-on-the-safari-extension-permissions)
  3. [Watch a video](#3-watch-a-video)
  4. [Choose languages and color](#4-choose-languages-and-color)
  5. [Download language packs](#5-download-language-packs)
  6. [After an update](#6-after-an-update)
- [Mac](#mac)
  1. [Install and open](#1-install-and-open)
  2. [Allow Screen Recording (permission)](#2-allow-screen-recording-permission)
  3. [Watch a video](#3-watch-a-video-1)
  4. [Settings](#4-settings)
  5. [Translation languages](#5-translation-languages)
- [Permissions at a glance](#permissions-at-a-glance)
- [Troubleshooting](#troubleshooting)

---

## iPhone and iPad

On iPhone and iPad, Undertitle works in **Safari**: on primevideo.com, youtube.com and other video sites with
subtitles. It comes as an app, **Undertitle Web**, with the Safari extension **Undertitle** inside.

**You need:** iOS or iPadOS 26 or later.

### 1. Install the app

Install **Undertitle Web** on your iPhone or iPad. Until it's on the App Store, it's installed from a Mac with Xcode:
see [Building → iPhone and iPad](building.md#iphone-and-ipad).

Open the app once. Its home screen shows your language packs and how to turn on the extension:

<p align="center">
  <img src="images/guide/app-home.jpg" width="360" alt="Undertitle Web home screen">
</p>

| Row | What it does |
|---|---|
| **Subtitles in** | The language of the subtitles you usually watch, for example English or Japanese. |
| **Translate into** | Your translation language. The icon shows its pack: ✓ green = downloaded, ↓ blue = tap to download. Tap the row for the full list of languages. |

### 2. Turn on the Safari extension (permissions)

Safari extensions are off until you turn them on. Undertitle needs permission to run on the video sites you use.

1. Open the **Settings** app.
2. Go to **Apps → Safari → Extensions**.
3. Tap **Undertitle** and turn on **Allow Extension**.
4. Under **Permissions**, tap the website setting and choose **Allow**. Pick *All Websites*, or allow only
   primevideo.com, youtube.com and the other sites you watch on.

> **Why does it need website access?** To read a page's subtitle text and put the translation under it. It reads
> nothing else on the page and sends nothing anywhere. See [Privacy](privacy.md).

You can also do this from Safari: tap the **extensions menu** (the icon left of the address bar) →
**Manage Extensions** → turn on **Undertitle**. Then, on a video site, tap the extensions menu → **Undertitle** →
**Always Allow on This Website**.

### 3. Watch a video

1. In **Safari**, open a video site, for example **primevideo.com** or **youtube.com**.
2. Start a video and turn on the site's subtitles in the language you're learning.
3. The translation appears under each subtitle line, in light yellow.

**In the page player**, both lines share one rounded caption box near the bottom of the video:

<p align="center">
  <img src="images/guide/youtube-page-player-english.jpg" width="620" alt="Japanese subtitle with English translation in the page player">
</p>

**In full screen**, Safari draws the subtitles. The translation is the next line, a little above the bottom edge:

<p align="center">
  <img src="images/guide/youtube-full-screen.jpg" width="620" alt="Full-screen YouTube with Japanese subtitle and Chinese translation"><br><br>
  <img src="images/guide/prime-video-safari.jpg" width="620" alt="Prime Video in Safari with English subtitle and Chinese translation">
</p>

A small blue label at the top of the page confirms that Undertitle found the subtitles. It hides itself after a
few lines.

### 4. Choose languages and color

In Safari, tap the **extensions menu** (left of the address bar) → **Undertitle**:

<p align="center">
  <img src="images/guide/extension-menu.jpg" width="480" alt="The Undertitle menu in Safari">
</p>

| Setting | What it does |
|---|---|
| **● UNDERTITLE** | Status light: **green** = ready, **amber** = the language pack for this pair still needs downloading. |
| **SUBTITLES** | The language of the video's subtitles. **Automatic** detects it and shows what it found, e.g. *Automatic (Japanese)*. |
| **TRANSLATE TO** | The language of the line underneath. Each language in the list is marked **✓** downloaded, **↓** one-time download, or **✕** not offered by Apple for this pair. |
| **COLOR** | The translated line's color: **yellow** (default) or **white**. |

Changes apply immediately to the video that's playing.

### 5. Download language packs

Translation runs on your device with Apple Translation. Each language pair needs a pack, downloaded once. After that
it works offline.

**From Safari:** when a pack is missing, the status light turns amber and the menu shows **Download [language]**.

1. Tap **Download**. **Undertitle Web** opens and starts the download.
2. Confirm in Apple's download sheet.
3. When the app shows *✓ downloaded*, go back to Safari. Translation starts by itself.

**From the app:** **Undertitle Web → Translate into**. Tap any language marked ↓. A ring shows the progress, then a
green ✓.

Packs are shared with Apple's Translate app. To see or remove them: **Settings → Apps → Translate →
Downloaded Languages**.

### 6. After an update

Safari keeps running the previous version of an extension until Safari restarts. After installing an update,
**open the app switcher, swipe Safari away, and open it again.** The blue label on the page shows the version
(e.g. *Undertitle v1.0*).

### Language of the app

The app and the extension use your device language: English, 简体中文, 繁體中文, 日本語, 한국어, Español, Français or
Deutsch. Other languages show English. Change it in **Settings → General → Language & Region**.

---

## Mac

On the Mac, Undertitle is a menu bar app. It reads the subtitles from the screen and draws the translation just
under them. It works in **any** player: the Prime Video app, Netflix, Disney+ and Apple TV in a browser or app,
YouTube, VLC, IINA… in a window, in Picture in Picture or in full screen.

**You need:** macOS 26 or later, on an Apple silicon or Intel Mac.

### 1. Install and open

1. [Download **Undertitle.dmg**](https://github.com/BlakeHu0930/UnderTitle/releases/latest/download/Undertitle.dmg) (also on the [Releases page](../../../releases)) and double-click it.
2. In the window that opens, drag **Undertitle** onto the **Applications** folder. Then eject the disk image.
3. Open it. This version isn't notarized by Apple yet, so the first time macOS says it can't verify the developer:
   - Click **Done** (not *Move to Trash*).
   - Open **System Settings → Privacy & Security**, scroll to **Security**, and click **Open Anyway** next to
     *"Undertitle" was blocked*. Confirm with your password or Touch ID.
   - Or, in Finder, **Control-click** Undertitle → **Open** → **Open**.
4. Undertitle appears in the **menu bar** at the top right. It has no Dock icon.

### 2. Allow Screen Recording (permission)

Undertitle needs **Screen Recording** to see the subtitles in the player window. Frames are read in memory and never
saved or sent.

1. The first time it starts, macOS asks for permission. Click **Open System Settings**.
   (Or use the Undertitle menu → **Open Screen Recording Settings…**)
2. In **System Settings → Privacy & Security → Screen & System Audio Recording**, turn on **Undertitle**.
3. macOS asks to quit and reopen the app: click **Quit & Reopen**.

If Undertitle isn't in the list, click **+**, choose **Applications → Undertitle**, and turn it on.

### 3. Watch a video

Play a show with subtitles on. Undertitle finds the player, reads each new subtitle and shows the translation right
under it. Use the menu bar icon → **Stop** / **Start** to pause it, and **Quit Undertitle** to quit.

### 4. Settings

Menu bar icon → **Settings…**

| Section | Options |
|---|---|
| **Languages** | **Subtitles are in**: the subtitle language. **Translate to**: your language. **Language packs** shows whether the pair is downloaded, with **Download…** if not. |
| **Translation** | **Translate with**: **Apple Translation** (free, on-device, private) or **DeepSeek / OpenAI-compatible API**. For an API, enter the **API base URL** (DeepSeek: `https://api.deepseek.com`), the **Model** (`deepseek-chat`) and your **API key**, then **Save key**. The key is stored in the macOS Keychain. |
| **Display** | **Automatic text size** (follows the video size) or a fixed size. **Translate sound captions** like `[DOG WHIMPERING]`, or skip them. |
| **Only watch this app or window** | Leave empty to find the player automatically, or type an app name or window title. |

### 5. Translation languages

With Apple Translation, each language pair needs a one-time download. Use **Settings… → Language packs → Download…**,
or **System Settings → General → Language & Region → Translation Languages**. After downloading, translation works
offline.

---

## Permissions at a glance

| Device | Permission | Where | Why |
|---|---|---|---|
| iPhone / iPad | Safari extension on | Settings → Apps → Safari → Extensions → Undertitle → Allow Extension | Run in Safari |
| iPhone / iPad | Website access | Same screen → Permissions → Allow (all websites, or the video sites you use) | Read the subtitle text on those sites |
| iPhone / iPad | Language packs | Undertitle Web → Translate into → tap ↓ | On-device translation |
| Mac | Open the app the first time | System Settings → Privacy & Security → Open Anyway | The app isn't notarized yet |
| Mac | Screen Recording | System Settings → Privacy & Security → Screen & System Audio Recording → Undertitle | See the subtitles in the player |
| Mac | Translation languages | Undertitle Settings → Download…, or System Settings → General → Language & Region → Translation Languages | On-device translation |

Undertitle doesn't ask for your location, contacts, microphone, camera or any account.

---

## Troubleshooting

| Problem | Fix |
|---|---|
| **Nothing appears in Safari** | Check the extension is on and allowed for the site (step 2). Make sure the site's subtitles are on. Reload the page. |
| **No blue "Undertitle" label at all** | The extension isn't running on this site: extensions menu → Undertitle → *Always Allow on This Website*. |
| **Old behavior after an update** | Quit Safari from the app switcher and open it again (step 6). |
| **Amber light / "language pack isn't downloaded"** | Extensions menu → Undertitle → **Download**, or download it in the app (step 5). |
| **No translation, but subtitles are already in my language** | On purpose: a line that's already in the target language isn't repeated. |
| **"Apple's translation doesn't offer X → Y"** | Apple has no model for that pair. Choose another language. |
| **The Prime Video app on iPhone/iPad** | Not possible: iOS doesn't allow drawing over another app, and Prime Video blocks screen capture. Use primevideo.com in Safari. |
| **Mac: "can't verify the developer"** | System Settings → Privacy & Security → **Open Anyway** (Mac step 1). |
| **Mac: nothing is read** | Check Screen Recording (Mac step 2) and reopen the app. Make sure subtitles are on and visible. |
| **Mac: API translation fails** | Check the key, URL and model in Settings. The menu shows the error, e.g. *HTTP 401* for a wrong key. |
