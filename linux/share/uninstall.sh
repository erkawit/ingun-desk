#!/bin/sh
# Removes the copy of IngUn Desk that the .run file put into this home
# folder. Settings stay in ~/.local/share/com.ingun.desk.
set -eu
here=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
case "$here" in
  */.local/lib/ingun-desk) ;;
  *) echo "Not a copy in a home folder: $here" >&2; exit 1 ;;
esac
data=${XDG_DATA_HOME:-$HOME/.local/share}
for pid in $(pgrep -u "$(id -u)" -x ingun-desk || true); do
  [ "$(readlink "/proc/$pid/exe" 2>/dev/null)" = "$here/ingun-desk" ] && kill "$pid" || true
done
desk=$(xdg-user-dir DESKTOP 2>/dev/null || echo "$HOME/Desktop")
rm -f "$data/applications/com.ingun.desk.desktop" "$desk/com.ingun.desk.desktop" \
  "${XDG_CONFIG_HOME:-$HOME/.config}/autostart/com.ingun.desk.desktop"
[ "$(readlink "$HOME/.local/bin/ingun-desk" 2>/dev/null)" = "$here/ingun-desk" ] && rm -f "$HOME/.local/bin/ingun-desk" || true
for n in 32 48 64 128 256 512; do rm -f "$data/icons/hicolor/${n}x$n/apps/com.ingun.desk.png"; done
rm -rf "$here"
echo "IngUn Desk was removed."
