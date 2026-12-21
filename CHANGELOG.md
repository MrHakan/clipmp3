# Changelog

## 1.1.0

Fixed

- Download links without a file extension (`…/download/42`) are saved as the real file. A zip used to end up in `Music/` as `.unknown_video`.
- A `.torrent` link saves the torrent file. It used to join the swarm and never finish.
- A finished file that can't be moved to its folder is kept and reported. It used to be deleted and shown as "Already downloaded".
- A link that returns a web page instead of a file is labelled as a web page.
- Cancelled downloads leave nothing behind, and unfinished pieces no longer show up in `Music/` and `Video/`.
- Playlist tracks are numbered 01, 02, … so every player sorts them correctly.
- With the notification style set to "None", ClipMP3 now shows its own banner instead of nothing.

New

- Cancel a single download from its submenu; **Retry Failed Downloads** in the menu; `clipmp3 --cancel` and `clipmp3 --retry`.
- The menu bar icon reacts to ⌘Y at once and shows ✓ or ! when a download ends.
- Pressing ⌘Y again on a running link shows its progress.
- The Mac no longer idles to sleep in the middle of a download.
- Recent files survive a restart, and errors that usually mean an outdated yt-dlp suggest the update.

## 1.0.2

- The MP3 shortcut is now plain **⌘Y**. Untick "Use ⌘Y Without Shift" in the menu to go back to ⇧⌘Y.

## 1.0.1

- macOS now asks for Downloads folder access at first launch instead of pausing the first download.
- A denied folder permission gives a clear notification that says where to turn it on.

## 1.0.0

First release.

- ⇧⌘Y downloads the clipboard link as MP3, ⌃⌘Y as MP4 video, both in the background with a notification when done.
- Works with ~1,800 media sites through yt-dlp; whole playlists into numbered folders (YouTube Mix links stay single).
- Any other link downloads as a file over 16 connections with aria2 (curl fallback), with resume and collision-free names.
- Menu bar progress, recent files, folder choice, open at login, one-click engine updates.
- `clipmp3` CLI, `clipmp3://` URL scheme and browser bookmarklet.
- About 20 MB of memory, no leaks under a 200-download stress run.
