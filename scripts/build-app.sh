#!/bin/bash
# Builds build/ClipMP3.app (ad-hoc signed).
#   ARCHS="arm64 x86_64" scripts/build-app.sh   -> universal binary (what the release workflow ships)
#   VERSION=1.2.3 overrides the VERSION file.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
ARCHS="${ARCHS:-$(uname -m)}"
APP=build/ClipMP3.app

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
arch_flags=()
for arch in $ARCHS; do arch_flags+=(--arch "$arch"); done
swift build -c release --product ClipMP3 "${arch_flags[@]}"
BIN="$(swift build -c release "${arch_flags[@]}" --show-bin-path)/ClipMP3"
cp "$BIN" "$APP/Contents/MacOS/ClipMP3"
strip -x "$APP/Contents/MacOS/ClipMP3"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
install -m 755 bin/clipmp3 "$APP/Contents/Resources/clipmp3"
codesign --force --sign - ${CODESIGN_FLAGS:-} "$APP"
echo "Built $APP $VERSION ($(lipo -archs "$APP/Contents/MacOS/ClipMP3"))"
