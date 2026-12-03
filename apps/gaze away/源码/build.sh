#!/bin/bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
out="${1:-$(mktemp -d "${TMPDIR:-/tmp}/yuantiao-build.XXXXXX")}"
mkdir -p "$out/远眺.app/Contents/MacOS" "$out/远眺.app/Contents/Resources"
app="$out/远眺.app"
cp Info.plist "$app/Contents/Info.plist"
sdk=$(xcrun --sdk macosx --show-sdk-path)
xcrun swiftc -swift-version 5 -target arm64-apple-macos13.0 -sdk "$sdk" -O -framework AppKit TimerCore.swift main.swift -o "$app/Contents/MacOS/Yuantiao"
icons=$(mktemp -d "${TMPDIR:-/tmp}/yuantiao-icons.XXXXXX")
trap 'rm -f "$icons/MakeIcon"; if [ -d "$icons/AppIcon.iconset" ]; then rm -f "$icons/AppIcon.iconset/"*.png; rmdir "$icons/AppIcon.iconset"; fi; rmdir "$icons"' EXIT
xcrun swiftc -swift-version 5 -target arm64-apple-macos13.0 -sdk "$sdk" -O MakeIcon.swift -o "$icons/MakeIcon"
"$icons/MakeIcon" "$icons/AppIcon.iconset"
iconutil -c icns "$icons/AppIcon.iconset" -o "$app/Contents/Resources/AppIcon.icns"
if [ -n "${YUANTIAO_ICON_PREVIEW:-}" ]; then cp "$icons/AppIcon.iconset/icon_256x256.png" "$YUANTIAO_ICON_PREVIEW"; fi
codesign --force --sign - "$app"
"$app/Contents/MacOS/Yuantiao" --self-test
echo "$app"

