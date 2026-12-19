<p align="center">
  <img src="assets/banner.svg" alt="Haul — copy a link, press ⇧⌘Y, it's downloaded" width="100%">
</p>

<p align="center">
  <a href="https://github.com/MrHakan/haul/releases/latest"><img alt="Latest release" src="https://img.shields.io/github/v/release/MrHakan/haul?style=flat-square&color=2563EB"></a>
  <a href="https://github.com/MrHakan/haul/actions/workflows/ci.yml"><img alt="CI" src="https://img.shields.io/github/actions/workflow/status/MrHakan/haul/ci.yml?branch=main&style=flat-square&label=CI"></a>
  <img alt="macOS 13+" src="https://img.shields.io/badge/macOS-13%2B-111827?style=flat-square&logo=apple">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-AppKit-F05138?style=flat-square&logo=swift&logoColor=white">
  <a href="LICENSE"><img alt="MIT License" src="https://img.shields.io/badge/license-MIT-38BDF8?style=flat-square"></a>
</p>

**Haul** is a tiny macOS menu bar downloader. Copy a link anywhere, press **⇧⌘Y**, and keep working. Haul
downloads it in the background and tells you when it's done. YouTube becomes an MP3, a playlist becomes a
folder of numbered tracks, and a `.zip` or `.dmg` link is pulled over 16 parallel connections, IDM-style.

<p align="center">
  <img src="assets/how-it-works.svg" alt="1. Copy any link  2. Press ⇧⌘Y  3. Get a notification when it's downloaded" width="100%">
</p>

## Features

- **One shortcut, any link.** ⇧⌘Y downloads whatever link is on your clipboard. ⌃⌘Y does the same but keeps the video.
- **Music & video from ~1,800 sites.** YouTube, YouTube Music, SoundCloud, Bandcamp, Vimeo, X, Instagram, TikTok and
  more through [yt-dlp](https://github.com/yt-dlp/yt-dlp). MP3s are best-quality VBR with title, artist and cover art
  embedded; videos are MP4 (H.264/AAC) so they play everywhere, including QuickTime.
- **Whole playlists.** A playlist link downloads every item into `Playlist Name/1 - Title.mp3`. YouTube *Mix* links
  (the endless radio) stay a single song. Toggle it in the menu.
- **Any other file, fast.** Links to files (or pages yt-dlp doesn't know) go to [aria2](https://aria2.github.io):
  16 connections per file, automatic retries, and resume if the download is interrupted.
- **Truly background.** No window, no Dock icon. A notification tells you when it's done; click it to see the file
  in Finder. If notifications are off, Haul shows its own small banner instead.
- **Several at once.** Paste a whole list of links: three download in parallel, the rest wait in line.
- **Light and leak-free.** About 20 MB of memory and no CPU while idle (see [Memory](#memory)).
- **Scriptable.** A `haul` command, a `haul://` URL scheme and a one-click browser bookmarklet.

## Install

```bash
curl -fsSL https://raw.githubusercontent.com/MrHakan/haul/main/install.sh | bash
```

The script installs the latest release to `/Applications`, installs the download engines with
[Homebrew](https://brew.sh) (`yt-dlp`, `ffmpeg`, `aria2`), adds the `haul` command and starts the app.
Haul then starts with your Mac (turn that off under **Open at Login** in its menu).

<details>
<summary>Manual install</summary>

1. Download `Haul.zip` from the [latest release](https://github.com/MrHakan/haul/releases/latest) and move
   `Haul.app` to `/Applications`.
2. Haul isn't notarized, so clear the download flag once:
   `xattr -dr com.apple.quarantine /Applications/Haul.app`
3. Install the engines: `brew install yt-dlp ffmpeg aria2`
4. Open Haul. An arrow icon appears in the menu bar.

</details>

**Requirements:** macOS 13 Ventura or later, Apple Silicon or Intel.

## Use

| Shortcut | What it does |
|---|---|
| **⇧⌘Y** | Download the clipboard link. Media → **MP3**, files → as-is |
| **⌃⌘Y** | Download the clipboard link. Media → **video (MP4)**, files → as-is |

<img src="assets/menu.svg" alt="Haul menu: progress, download actions, recent files, settings" width="400" align="right">

The menu bar icon shows progress (`42% +2` = the current download at 42% with two more running or waiting).
The menu has the same actions plus:

- **Recent:** the last 8 files; click one to show it in Finder.
- **Open Downloads Folder / Change Folder…:** files go to `~/Downloads/Haul` by default:
  `Music/` for MP3s, `Video/` for videos, `Files/` for everything else.
- **Download Whole Playlists:** off = only the linked video.
- **Install / Update Download Tools:** runs `brew upgrade yt-dlp`. If YouTube downloads suddenly fail, this fixes it
  almost every time.

<br clear="right">

### Command line

```bash
haul https://youtu.be/jNQXAC9IVRw             # MP3
haul -v https://vimeo.com/76979871            # video
haul "https://a.com/x.zip https://b.com/y.pdf"  # several links at once
haul                                          # whatever is on the clipboard
```

### Browser bookmarklet

Create a bookmark with this as its URL, then click it on any page to send that page to Haul:

```text
javascript:location.href='haul://grab?url='+encodeURIComponent(location.href)
```

Use `haul://grab?mode=video&url=…` for video.

## How it works

```text
⇧⌘Y ─▶ read clipboard ─▶ find links ─▶ media page? ── yes ─▶ yt-dlp (+ ffmpeg) ─▶ MP3 / MP4 / playlist folder
                                            │
                                            └── no / unsupported ─▶ aria2c -x16 (curl fallback) ─▶ file
                                                                         └──▶ notification ─▶ click = show in Finder
```

The shortcut uses Carbon's `RegisterEventHotKey`, so Haul needs **no Accessibility permission** and doesn't watch your
keyboard. Only that exact key combination ever wakes it up. Each download runs as its own short-lived
process; when the process exits, every byte it used goes back to the system.

### Memory

Measured on an M5 Pro with macOS 27, using `footprint` and `leaks`:

| Scenario | Footprint |
|---|---|
| Idle after launch | **13 MB** |
| After an 8-track playlist plus 200 file downloads (5 MB each, 16 connections) | **24 MB** (peak 24 MB) |
| Leaks reported by `leaks` after that run | **0** |

Output from the download engines is read line by line and only the last 40 lines are kept per download.
The recent list is capped at 8 and the fallback banner window is released when it disappears. When the queue
empties, Haul hands freed memory back to macOS (`malloc_zone_pressure_relief`).

## Build from source

```bash
git clone https://github.com/MrHakan/haul && cd haul
swift test                                 # unit tests (Swift Testing; Command Line Tools are enough)
scripts/build-app.sh                       # -> build/Haul.app for this Mac
ARCHS="arm64 x86_64" scripts/build-app.sh  # universal build, as released
```

`scripts/make-icon.sh` regenerates `AppIcon.icns` from `assets/icon.svg`.

### Releasing

Bump `VERSION`, add a `## x.y.z` section to `CHANGELOG.md` and push to `main`. The **Release** workflow tests,
builds a universal app, and publishes `Haul.zip` with its SHA-256 to a new GitHub release. The installer always
fetches the latest one.

## Troubleshooting

- **"Haul can't be opened because Apple cannot check it":** run
  `xattr -dr com.apple.quarantine /Applications/Haul.app`, or right-click the app → **Open**.
- **YouTube stopped working:** menu → **Install / Update Download Tools** (sites change; yt-dlp updates often).
- **No notifications:** System Settings → Notifications → Haul → allow. The menu shows **Turn On Notifications…**
  while they're off. Haul shows its own banner in the meantime.
- **The shortcut does nothing:** another app may own it. Haul tells you at launch; the menu items still work.
- **A download failed:** the reason is in the notification, and details are in `~/Library/Logs/Haul.log`.

## Responsible use

Haul is a tool for downloading media you're allowed to keep: your own uploads, Creative Commons and
public-domain works, podcasts, files you have rights to. Respect copyright and each site's terms of service.

## Credits

Built on [yt-dlp](https://github.com/yt-dlp/yt-dlp), [aria2](https://github.com/aria2/aria2) and
[FFmpeg](https://ffmpeg.org). Haul is [MIT licensed](LICENSE).
