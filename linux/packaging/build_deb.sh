#!/bin/bash
# Build a single-file .deb installer from a Flutter Linux release bundle.
# Usage: linux/packaging/build_deb.sh <version> <output.deb> [bundle-dir]
set -euo pipefail

version="${1:?usage: build_deb.sh <version> <output.deb> [bundle-dir]}"
output="${2:?usage: build_deb.sh <version> <output.deb> [bundle-dir]}"
bundle="${3:-build/linux/x64/release/bundle}"

if [ ! -d "$bundle" ]; then
  echo "Bundle not found: $bundle" >&2
  echo "Build it first with: flutter build linux --release" >&2
  exit 1
fi

stage="$(mktemp -d "${TMPDIR:-/tmp}/masiro-deb.XXXXXX")"
trap 'rm -rf "$stage"' EXIT

install -d "$stage/DEBIAN" \
  "$stage/opt/masiro" \
  "$stage/usr/bin" \
  "$stage/usr/share/applications" \
  "$stage/usr/share/pixmaps"

cp -a "$bundle/." "$stage/opt/masiro/"
install -m 0644 assets/icon/icon.png "$stage/usr/share/pixmaps/masiro.png"
install -m 0644 linux/packaging/masiro.desktop \
  "$stage/usr/share/applications/masiro.desktop"
ln -s /opt/masiro/masiro "$stage/usr/bin/masiro"

cat > "$stage/DEBIAN/control" <<CONTROL
Package: masiro
Version: $version
Section: utils
Priority: optional
Architecture: amd64
Maintainer: Qing-Novel <noreply@github.com>
Homepage: https://github.com/Qing-Novel/masiro
Depends: libgtk-3-0 | libgtk-3-0t64, libayatana-appindicator3-1, libglu1-mesa, libblkid1, liblzma5, libstdc++6
Description: Third-party Masiro client for reading novels
 Masiro is an unofficial open-source client for the Masiro novel
 website, built with Flutter.
CONTROL

find "$stage" -type d -exec chmod 0755 {} +
chmod 0755 "$stage/opt/masiro/masiro"
mkdir -p "$(dirname "$output")"
rm -f "$output"
dpkg-deb --build --root-owner-group "$stage" "$output"
echo "Created $output"
