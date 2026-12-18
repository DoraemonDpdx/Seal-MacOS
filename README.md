# Seal for macOS

A native SwiftUI video and audio downloader for the Mac, built on [yt-dlp](https://github.com/yt-dlp/yt-dlp).
It is a port of [Seal](https://github.com/JunkFood02/Seal), the Android app by JunkFood02.

## Requirements

- macOS 26 or later
- yt-dlp and ffmpeg (aria2c is optional):

```bash
brew install yt-dlp ffmpeg
```

## Build

```bash
Scripts/build-app.sh
```

The app is written to `dist/Seal.app`. It is signed ad hoc, so it is meant for the Mac that built it.

## Features

- Video or audio, with resolution, codec, audio format or an exact format ID
- Playlists, with a choice of entries
- Metadata, thumbnail and square cover art embedding
- Subtitles, SponsorBlock, clips and chapter splitting
- A download queue, a searchable library and finish notifications
- Custom yt-dlp command templates
- Folders, name templates, download archive, private mode
- Proxy, rate limit, concurrent fragments, aria2c and browser cookies

## Not ported

Seal's Android-only pieces (SD card, share sheet, quick download, in-app sign-in web view),
its translations, settings backup and in-app updater.

## Tests

```bash
swift test
```

The end-to-end tests run only when `SEAL_E2E_URL` points at a web page with a video that yt-dlp
can download, such as a test page served on `127.0.0.1`.

## Licence

GPL-3.0, the same as the original. See [LICENSE](LICENSE).
