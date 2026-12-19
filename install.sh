#!/bin/bash
# ClipMP3 installer:  curl -fsSL https://raw.githubusercontent.com/MrHakan/clipmp3/main/install.sh | bash
set -euo pipefail
REPO="MrHakan/clipmp3"
DEST="${CLIPMP3_DEST:-/Applications}"
[ -w "$DEST" ] || DEST="$HOME/Applications"
mkdir -p "$DEST"

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
echo "→ Downloading the latest ClipMP3 release…"
curl -fsSL "https://github.com/$REPO/releases/latest/download/ClipMP3.zip" -o "$tmp/ClipMP3.zip"
ditto -x -k "$tmp/ClipMP3.zip" "$tmp"

osascript -e 'quit app "ClipMP3"' >/dev/null 2>&1 || true
rm -rf "$DEST/ClipMP3.app"
mv "$tmp/ClipMP3.app" "$DEST/ClipMP3.app"
xattr -dr com.apple.quarantine "$DEST/ClipMP3.app" 2>/dev/null || true
echo "✓ Installed $DEST/ClipMP3.app"

BREW="$(command -v brew || true)"
for b in /opt/homebrew/bin/brew /usr/local/bin/brew; do [ -z "$BREW" ] && [ -x "$b" ] && BREW="$b"; done
if [ -n "$BREW" ]; then
  echo "→ Installing download engines (yt-dlp, ffmpeg, aria2) with Homebrew…"
  "$BREW" install yt-dlp ffmpeg aria2 deno >/dev/null || echo "! brew install failed — run: brew install yt-dlp ffmpeg aria2"
else
  echo "! Homebrew not found. Install it from https://brew.sh, then: brew install yt-dlp ffmpeg aria2"
fi

for dir in /opt/homebrew/bin /usr/local/bin "$HOME/.local/bin"; do
  if [ -d "$dir" ] && [ -w "$dir" ]; then
    ln -sf "$DEST/ClipMP3.app/Contents/Resources/clipmp3" "$dir/clipmp3" && echo "✓ CLI: $dir/clipmp3"
    break
  fi
done

open "$DEST/ClipMP3.app"
echo "! macOS will ask to let ClipMP3 use your Downloads folder and send notifications: click Allow."
echo "✓ ClipMP3 is running in the menu bar. Copy a link and press ⇧⌘Y (MP3) or ⌃⌘Y (video)."
