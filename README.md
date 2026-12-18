# Seal for macOS

A native SwiftUI video and audio downloader for the Mac, built on [yt-dlp](https://github.com/yt-dlp/yt-dlp).
Inspired by [Seal](https://github.com/JunkFood02/Seal), the Android app by JunkFood02. Built by Ayush and Claude, under GPL-3.0.

## Requirements

- macOS 26 or later
- ffmpeg, for merging and audio conversion (aria2c is optional):

```bash
brew install ffmpeg
```

yt-dlp is built into the app and can be updated from Settings. YouTube also needs a JavaScript
runtime such as Deno (`brew install deno`).

## Build

```bash
Scripts/build-app.sh
```

The first build downloads the official yt-dlp release and checks its SHA-256. The app is written to
`dist/Seal.app`; add `--install` to copy it to Applications. Without a certificate it is signed ad hoc, so it is meant for the Mac that built it.

To make the installer disk image (needs Python 3.10 or later, and downloads `dmgbuild`):

```bash
Scripts/build-dmg.sh
```

## Features

- Liquid Glass interface in light and dark, with light and dark app icons
- Quick download from the share menu, the Services menu, the menu bar, paste or drag and drop
- Per-download type, quality, streams, subtitles, folder, file name, clips, speed limit, cookies and more
- Playlists, incognito downloads and custom yt-dlp command templates
- History with links, thumbnails and files, filtered by source
- Netscape cookies by sign-in, import or paste
- Proxy, aria2c, IPv4 and multi-threaded downloading
- Download notifications
- Browser extensions for Safari, Chromium browsers and Firefox

## Browser extensions

Install them from the first-run screen or Settings → Browsers. They are not published in any store, so:

- Chrome and other Chromium browsers load the folder with Developer mode on.
- Firefox loads it as a temporary add-on, which is removed when Firefox quits.
- Safari lists it only if the app is signed with an Apple certificate (a free one from Xcode → Settings →
  Accounts is enough; rebuild afterwards), or with Develop → Allow unsigned extensions turned on.

## Not ported

SponsorBlock controls, Seal's Android-only pieces, its translations, settings backup and app updater.

## Tests

```bash
swift test
```

The end-to-end tests run only when `SEAL_E2E_URL` points at a web page with a video that yt-dlp
can download, such as a test page served on `127.0.0.1`.

## Licence

GPL-3.0, the same as the original. See [LICENSE](LICENSE).
