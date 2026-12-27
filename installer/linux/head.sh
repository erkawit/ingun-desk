#!/bin/sh
# Installs IngUn Desk for the person who runs it:  sh IngUn-Desk-Setup.run
# --extract FOLDER only unpacks the app.
set -eu
skip=@SKIP@
sum=@SUM@
say() {
  echo "$1" >&2
  if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]; then
    zenity --error --title="IngUn Desk" --text="$1" 2>/dev/null || kdialog --error "$1" 2>/dev/null || true
  fi
  exit 1
}
[ "$(uname -m)" = x86_64 ] || say "IngUn Desk needs a 64-bit PC (x86_64)."
if [ "${1:-}" = --extract ]; then
  dir=${2:?--extract needs a folder}
  mkdir -p "$dir"
else
  [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] || say "Open this file on the desktop."
  dir=$(mktemp -d "${TMPDIR:-/tmp}/ingun-desk.XXXXXX")
  trap 'rm -rf "$dir"' EXIT
fi
# Leading zeros would make it an octal number.
skip=$(echo "$skip" | sed 's/^0*//')
[ "$(tail -c "+$skip" "$0" | sha256sum | cut -d' ' -f1)" = "$sum" ] || say "This file is damaged. Download it again."
tail -c "+$skip" "$0" | tar -xJf - -C "$dir" || say "Could not unpack the app. Is the disk full?"
[ "${1:-}" != --extract ] || exit 0
missing=$(ldd "$dir/ingun-desk" "$dir"/lib/*.so 2>/dev/null | sed -n 's/^\t\(.*\) => not found.*/\1/p' | sort -u | tr '\n' ' ')
[ -z "$missing" ] || say "This system lacks: $missing
On Debian or Ubuntu, IngUn-Desk.deb brings them along."
code=0
"$dir/ingun-desk" --setup --real "$@" || code=$?
exit $code
