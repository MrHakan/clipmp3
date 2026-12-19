# Changelog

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
