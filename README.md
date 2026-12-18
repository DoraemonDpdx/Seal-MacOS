<div align="center">

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/images/icon-dark.png">
  <img src="docs/images/icon-light.png" width="160" alt="The Seal app icon">
</picture>

# Seal for macOS

**A Liquid Glass video and audio downloader for the Mac.**

SwiftUI · yt-dlp built in · extensions for your browsers

[**Download the latest release**](https://github.com/DoraemonDpdx/Seal-MacOS/releases/latest)
&nbsp;·&nbsp; [Install](#install)
&nbsp;·&nbsp; [Browser extensions](#browser-extensions)
&nbsp;·&nbsp; [Build it yourself](#build-it-yourself)

Inspired by [Seal](https://github.com/JunkFood02/Seal) by JunkFood02 · Built by **Dpdx** and **Claude**

<img src="docs/images/history.png" width="860" alt="Seal's History page, with downloads filtered by source">

</div>

---

## Highlights

| | |
|---|---|
| **Liquid Glass** | Glass switches, sliders and segments, in light and dark, with window tints |
| **Quick download** | Share, Services menu, menu bar, paste or drag and drop |
| **Every option, per download** | Quality, streams, subtitles, folder, file name, clips, speed, cookies and more |
| **History** | Links, thumbnails and files, filtered by YouTube, Instagram, TikTok, Pinterest and others |
| **Browser extensions** | A video count on the toolbar icon and a mini downloader behind it |
| **Streams from players** | When a page hides its HLS or DASH stream inside its player, Seal opens it out of sight and downloads it. Protected (DRM) video is not supported |
| **yt-dlp inside** | Nothing extra to install for it, and it updates from Settings |

## A look around

### Downloads

Paste a link and it's on its way. Finished files are one click from Finder.

<p align="center"><img src="docs/images/downloads.png" width="860" alt="The Downloads page with a finished download"></p>

### Quick download

Share a page to Seal and pick exactly what you want before anything starts.

<p align="center"><img src="docs/images/quick.png" width="360" alt="The quick download panel with type, quality and stream options"></p>

### Light or dark

Seal follows your Mac, or you can choose one.

<p align="center"><img src="docs/images/history-light.png" width="860" alt="The History page in light mode"></p>

### Settings

<table>
<tr>
<td width="50%"><img src="docs/images/settings.png" alt="General settings with folders and queue options"></td>
<td width="50%"><img src="docs/images/about.png" alt="The About page with version and credits"></td>
</tr>
<tr>
<td align="center">Folders, queue, privacy and notifications</td>
<td align="center">Version and credits</td>
</tr>
</table>

## Browser extensions

<table>
<tr>
<td width="360" valign="top"><img src="docs/images/extension.png" width="340" alt="The Seal extension's mini downloader"></td>
<td valign="top">

When a page has a video, the Seal toolbar icon shows how many. Click it to choose video or audio,
quality and subtitles, then **Download**. **All options in Seal…** opens the full panel.

Streaming video (M3U8 or DASH) that a page or its embedded player loads is listed too, and is sent to
Seal with the page it came from. Protected (DRM) video is not supported.

You can also right-click a link or a video and choose **Download with Seal**.

Add it from the first-run screen or **Settings → Browsers**. The extensions aren't published in any
store, so each browser needs a few clicks:

| Browser | What it takes |
|---|---|
| Safari | Settings → Extensions → turn on Seal. The app must be signed with an Apple certificate, or turn on Develop → Allow unsigned extensions |
| Chrome, Edge, Brave, Arc and other Chromium browsers | Turn on Developer mode and drag in the folder Seal shows you |
| Firefox | Load as a temporary add-on, which is removed when Firefox quits |

So far Safari is the only one confirmed in a real browser.

</td>
</tr>
</table>

### Safari setup, step by step

Press **Install** next to Safari, Chrome or another Chromium browser and Seal walks you through it, one screen at a time.

<p align="center"><img src="docs/images/safari-guide.png" width="430" alt="Step 3 of the Safari guide: turning on Allow unsigned extensions"></p>

<p align="center">
<img src="docs/images/onboarding.png" width="430" alt="The first-run screen for adding Seal to your browsers">
<img src="docs/images/browsers.png" width="430" alt="Browser settings with Safari installed">
</p>

## Install

<p align="center"><img src="docs/images/installer.png" width="620" alt="The installer window: drag Seal to Applications"></p>

1. Download the disk image from [Releases](https://github.com/DoraemonDpdx/Seal-MacOS/releases/latest).
2. Open it and drag **Seal** to **Applications**.
3. The build isn't notarized, so the first time macOS blocks it, open **System Settings → Privacy & Security** and choose **Open Anyway**.
4. If you don't have ffmpeg, which merges video with audio and converts formats, press **Install ffmpeg**
   in Seal. It downloads version 9.1 from [Martin Riedl's builds](https://ffmpeg.martin-riedl.de) and checks
   its SHA-256. A copy you already have, such as from `brew install ffmpeg`, is used instead.

The downloads are signed without a certificate, so Safari lists the extension only after you turn on
**Develop → Allow unsigned extensions**. Building it yourself with your own Apple certificate avoids that.

**You need** a Mac with Apple silicon and macOS 26 or later. YouTube also needs a JavaScript runtime such
as Deno (`brew install deno`). aria2c is optional.

To use Seal from the share menu, turn it on in **System Settings → General → Login Items & Extensions → Sharing**.

## Privacy

- Downloads go straight from the site to your Mac. Seal has no account and no analytics.
- Incognito downloads are left out of History.
- Cookies you add are kept in a file only your user account can read.
- A `seal://` link from a web page always shows the options first and never starts a download by itself.

## Updates

Seal checks this repository's releases once a day and offers to install a newer version. It verifies the download's checksum first. You can turn the check off in Settings.

## Build it yourself

```bash
Scripts/build-app.sh --install
```

The first build downloads the official yt-dlp release and checks its SHA-256. The app is signed with your
Apple Development certificate if you have one (a free one from Xcode → Settings → Accounts is enough),
and ad hoc if not. Leave out `--install` to keep it in `dist/`.

To make the installer disk image (needs Python 3.10 or later, and downloads `dmgbuild`):

```bash
Scripts/build-dmg.sh
```

Run the tests:

```bash
swift test
```

The end-to-end tests run only when `SEAL_E2E_URL` points at a web page with a video that yt-dlp can
download, such as a test page served on `127.0.0.1`.

### Layout

| Folder | What's in it |
|---|---|
| `Sources/SealKit` | The engine: yt-dlp arguments, progress, history sources, browser requests |
| `Sources/Seal` | The SwiftUI app |
| `Sources/SealBridge` | What a browser extension talks to |
| `Extension` | The browser extension |
| `Packaging` | Icon Composer icon, share and Safari extensions, installer |
| `Scripts` | Build, disk image and artwork scripts |

## Not ported

SponsorBlock controls, Seal's Android-only pieces, its translations, settings backup and app updater.

## Credits and licence

Inspired by [Seal](https://github.com/JunkFood02/Seal), the Android app by JunkFood02. This Mac app is
built by Dpdx and Claude. Downloading is done by [yt-dlp](https://github.com/yt-dlp/yt-dlp), with
[FFmpeg](https://ffmpeg.org) for merging and converting.

GPL-3.0. See [LICENSE](LICENSE).

<sub>Screenshots use made-up demo downloads.</sub>
