#!/bin/bash
# Haul installer:  curl -fsSL https://raw.githubusercontent.com/MrHakan/haul/main/install.sh | bash
set -euo pipefail
REPO="MrHakan/haul"
DEST="${HAUL_DEST:-/Applications}"
[ -w "$DEST" ] || DEST="$HOME/Applications"
mkdir -p "$DEST"

tmp="$(mktemp -d)"; trap 'rm -rf "$tmp"' EXIT
echo "→ Downloading the latest Haul release…"
curl -fsSL "https://github.com/$REPO/releases/latest/download/Haul.zip" -o "$tmp/Haul.zip"
ditto -x -k "$tmp/Haul.zip" "$tmp"

osascript -e 'quit app "Haul"' >/dev/null 2>&1 || true
rm -rf "$DEST/Haul.app"
mv "$tmp/Haul.app" "$DEST/Haul.app"
xattr -dr com.apple.quarantine "$DEST/Haul.app" 2>/dev/null || true
echo "✓ Installed $DEST/Haul.app"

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
    ln -sf "$DEST/Haul.app/Contents/Resources/haul" "$dir/haul" && echo "✓ CLI: $dir/haul"
    break
  fi
done

open "$DEST/Haul.app"
echo "✓ Haul is running in the menu bar. Copy a link and press ⇧⌘Y (MP3) or ⌃⌘Y (video)."
