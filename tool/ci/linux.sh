#!/bin/bash
# Uses the Linux installers and the app on a pretended screen.
set -ex
mkdir -p shots
export DISPLAY=:7 XDG_RUNTIME_DIR=${XDG_RUNTIME_DIR:-$(mktemp -d)} LIBGL_ALWAYS_SOFTWARE=1 LANG=C.UTF-8
Xvfb :7 -screen 0 1280x800x24 -nolisten tcp & sleep 2
openbox & pulseaudio --start --exit-idle-time=-1 -n -L "module-null-sink sink_name=out" -L module-native-protocol-unix || true
eval "$(dbus-launch --sh-syntax)"
sleep 2
shot() { import -window root "shots/$1.png"; }
fail() { shot error; cat shots/log.txt || true; echo "::error::$1"; exit 1; }
APP="$HOME/.local/lib/ingun-desk/ingun-desk"
running() { pgrep -f "^$1" > /dev/null; }

# A first install, as a person does it: Enter to install, Enter to open.
dist/IngUn-Desk-Setup.run > shots/log-setup.txt 2>&1 & S=$!
sleep 15; shot setup-1-welcome
xdotool key Return; sleep 1; shot setup-2-installing; sleep 8; shot setup-3-done
[ -x "$APP" ] || fail "Nothing was installed"
[ -f "$HOME/.local/share/applications/com.ingun.desk.desktop" ] || fail "It is not in the menu"
desktop-file-validate "$HOME/.local/share/applications/com.ingun.desk.desktop" || true
xdotool key Return; sleep 10; shot 1-home
running "$APP" || fail "The installed app did not open"
wait $S || fail "The installer ended badly"
pkill -f "^$APP"; sleep 2

# Everything once, against itself.
INGUN_DESK_DATA=$(mktemp -d) timeout 300 "$APP" --check="$PWD/shots/check.json" > shots/log.txt 2>&1 || { cat shots/check.json; fail "The check found something"; }
cat shots/check.json
# The check's click beside the window may have opened the desktop's menu, which
# keeps the keyboard to itself.
xdotool key Escape

# The app updates itself.
python3 tool/ci/releases.py 8123 dist/IngUn-Desk-Setup.run & R=$!
D=$(mktemp -d)
start() { INGUN_DESK_DATA=$D INGUN_UPDATES=http://127.0.0.1:8123 "$APP" > shots/log-update.txt 2>&1 & U=$!; sleep 12; }
OLD=$(stat -c %i "$APP")
start; shot update-1-found
xdotool key Tab Tab Return; sleep 3; shot update-2-downloading
for i in $(seq 60); do ! find "$D/updates" -name IngUn-Desk-Setup.run | grep -q . || break; sleep 1; done
sleep 3; shot update-3-ready
xdotool key Tab Tab Return; sleep 4; shot update-4-installing
for i in $(seq 40); do [ "$(stat -c %i "$APP" 2>/dev/null || echo "$OLD")" = "$OLD" ] || break; sleep 1; done
sleep 8; shot update-5-opened
! kill -0 $U 2>/dev/null || fail "The old version is still open"
[ "$(stat -c %i "$APP")" != "$OLD" ] || fail "The app was not replaced"
running "$APP" || fail "The new version did not open"
kill $R; pkill -f "^$APP"; sleep 1
sh "$HOME/.local/lib/ingun-desk/share/uninstall.sh"
[ ! -e "$APP" ] && [ ! -e "$HOME/.local/share/applications/com.ingun.desk.desktop" ] || fail "Uninstalling left something"

# The package.
sudo apt-get install -yq ./dist/IngUn-Desk.deb
INGUN_DESK_DATA=$(mktemp -d) ingun-desk > shots/log-deb.txt 2>&1 & sleep 8
pgrep -x ingun-desk > /dev/null || fail "The packaged app did not open"
pkill -x ingun-desk; sudo apt-get remove -yq ingun-desk
! grep -E "Unhandled Exception|EXCEPTION CAUGHT|Fatal" shots/log*.txt
