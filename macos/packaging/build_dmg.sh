#!/bin/bash
# Build an unsigned drag-to-install DMG for macOS.
# Usage: macos/packaging/build_dmg.sh <output.dmg>
set -euo pipefail

output="${1:?usage: build_dmg.sh <output.dmg>}"
app_dir="build/macos/Build/Products/Release"
app="$(find "$app_dir" -maxdepth 1 -type d -name '*.app' -print -quit)"
if [ -z "$app" ]; then
  echo "No .app found under $app_dir" >&2
  echo "Build it first with: flutter build macos --release" >&2
  exit 1
fi

stage="$(mktemp -d "${TMPDIR:-/tmp}/masiro-dmg.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
cp -R "$app" "$stage/"
ln -s /Applications "$stage/Applications"

mkdir -p "$(dirname "$output")"
rm -f "$output"
hdiutil create \
  -volname "Masiro" \
  -srcfolder "$stage" \
  -fs HFS+ \
  -format UDZO \
  -ov \
  "$output"
echo "Created $output"
