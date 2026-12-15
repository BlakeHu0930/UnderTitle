# Privacy

Undertitle is built to keep what you watch to yourself.

- **No accounts, no analytics, no servers.** Undertitle doesn't collect, send or store data about you or what
  you watch.
- **On-device translation by default.** On iPhone, iPad and Mac, subtitles are translated by Apple's Translation
  framework, on the device. Language packs come from Apple.
- **What the Safari extension reads:** only the subtitle text of the page you're on, to translate it. It doesn't
  read other page content, forms or browsing history. Settings (languages, color) are kept in Safari's extension
  storage on the device.
- **What the Mac app captures:** the player window, to read its subtitles with on-device OCR. Frames are processed
  in memory and not saved.
- **Optional API translation (Mac):** if you choose *DeepSeek / OpenAI-compatible API*, the subtitle lines (and a
  few nearby lines for context) are sent to the API address you entered, under that provider's privacy policy.
  Your key is stored in the macOS Keychain.
