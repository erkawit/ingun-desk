#!/bin/bash
# Makes the Linux installers from the built app (flutter build linux --release).
#   dist/IngUn-Desk-Setup.run  opens the app's own installer (lib/setup) and
#                              installs for one person, without a password
#   dist/IngUn-Desk.deb        for Debian, Ubuntu and their relatives
set -euo pipefail
cd "$(dirname "$0")/../.."
APP=build/linux/x64/release/bundle
V=$(sed -nE 's/^version: ([0-9.]+).*/\1/p' pubspec.yaml)
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
mkdir -p dist
rm -f dist/IngUn-Desk-Setup.run dist/IngUn-Desk.deb

# The .run file is a small script with the packed app behind it.
tar -C "$APP" --owner=0 --group=0 --sort=name -cJf "$W/app.tar.xz" .
sed "s/@SUM@/$(sha256sum "$W/app.tar.xz" | cut -d' ' -f1)/" installer/linux/head.sh > "$W/head"
SKIP=$(($(wc -c < "$W/head") + 1))
# The number is padded, so that it does not change the length.
sed -i "s/@SKIP@/$(printf %06d "$SKIP")/" "$W/head"
cat "$W/head" "$W/app.tar.xz" > dist/IngUn-Desk-Setup.run
chmod 755 dist/IngUn-Desk-Setup.run

R="$W/deb"
mkdir -p "$R/DEBIAN" "$R/opt/ingun-desk" "$R/usr/bin" "$R/usr/share/applications"
cp -a "$APP/." "$R/opt/ingun-desk/"
rm -f "$R/opt/ingun-desk/share/uninstall.sh"
ln -s /opt/ingun-desk/ingun-desk "$R/usr/bin/ingun-desk"
for n in 32 48 64 128 256 512; do
  install -Dm644 "$APP/share/icons/$n.png" "$R/usr/share/icons/hicolor/${n}x$n/apps/com.ingun.desk.png"
done
# Removing it is the package manager's work here.
sed -e 's#@EXEC@#/opt/ingun-desk/ingun-desk#' -e '/^Actions=/d' -e '/^\[Desktop Action/,$d' \
  linux/share/com.ingun.desk.desktop > "$R/usr/share/applications/com.ingun.desk.desktop"
find "$R" -type d -exec chmod 755 {} +
cat > "$R/DEBIAN/control" <<C
Package: ingun-desk
Version: $V
Architecture: amd64
Maintainer: IngUn <ingun@users.noreply.github.com>
Installed-Size: $(du -sk "$R" | cut -f1)
Section: net
Priority: optional
Depends: libgtk-3-0t64 | libgtk-3-0, libasound2t64 | libasound2, libpulse0, libayatana-appindicator3-1, libxtst6, libxi6, libgbm1, libdrm2, libegl1, libgl1, libgles2
Recommends: pipewire-pulse | pulseaudio, xdg-utils
Homepage: https://ingun-desk.vercel.app
Description: Remote desktop for Windows, macOS and Linux, also from Android
 See the screen of another device, use its mouse and keyboard, send files
 and chat, over an encrypted direct connection.
C
dpkg-deb --root-owner-group -Zxz --build "$R" dist/IngUn-Desk.deb
ls -l dist
