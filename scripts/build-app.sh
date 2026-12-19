#!/bin/bash
# Builds build/Haul.app (ad-hoc signed).
#   ARCHS="arm64 x86_64" scripts/build-app.sh   -> universal binary (what the release workflow ships)
#   VERSION=1.2.3 overrides the VERSION file.
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="${VERSION:-$(tr -d '[:space:]' < VERSION)}"
ARCHS="${ARCHS:-$(uname -m)}"
APP=build/Haul.app

rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
arch_flags=()
for arch in $ARCHS; do arch_flags+=(--arch "$arch"); done
swift build -c release --product Haul "${arch_flags[@]}"
BIN="$(swift build -c release "${arch_flags[@]}" --show-bin-path)/Haul"
cp "$BIN" "$APP/Contents/MacOS/Haul"
strip -x "$APP/Contents/MacOS/Haul"
sed "s/__VERSION__/$VERSION/g" Resources/Info.plist > "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
install -m 755 bin/haul "$APP/Contents/Resources/haul"
codesign --force --sign - ${CODESIGN_FLAGS:-} "$APP"
echo "Built $APP $VERSION ($(lipo -archs "$APP/Contents/MacOS/Haul"))"
