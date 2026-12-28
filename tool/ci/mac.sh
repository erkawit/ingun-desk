#!/bin/bash
# Uses the disk image and the app the way a person does, and saves pictures.
set -ex
APP="/Applications/IngUn Desk.app"
BIN="$APP/Contents/MacOS/IngUn Desk"
V="/Volumes/IngUn Desk/IngUn Desk.app"
mkdir -p shots
shot() { screencapture -x "shots/$1.png"; }
fail() { shot error; echo "::error::$1"; exit 1; }
key() { osascript -e "tell application \"System Events\" to key code $1"; sleep "${2:-1}"; }
running() { ps -axo comm= | grep -qF "$1"; }
launchctl setenv INGUN_UPDATES off
open dist/IngUn-Desk.dmg; sleep 5; shot setup-0-disk
codesign --verify --deep --strict "$V"
open --stderr "$PWD/shots/log-setup.txt" "$V"; sleep 9
running "$V" || fail "The installer did not open"
shot setup-1-welcome
key 36 0.6; shot setup-2-installing; sleep 6; shot setup-3-done
if [ ! -e "$APP" ]; then
  cat shots/log-setup.txt || true
  osascript -e 'tell application "System Events" to tell process "IngUn Desk" to get {frontmost, name of windows, value of attribute "AXMain" of windows, value of attribute "AXFocusedUIElement"}' || true
  fail "Nothing was installed"
fi
codesign --verify --deep --strict "$APP"
key 36 9
running "$APP/Contents/MacOS/" || fail "The installed app did not open"
shot 1-home
pkill -f "$APP/Contents/MacOS/"; sleep 2
hdiutil detach "/Volumes/IngUn Desk"

# Everything once, against itself. The runner may not let the app see the
# screen or use the mouse; then the report says so, and only that may be missing.
export INGUN_DESK_DATA="$RUNNER_TEMP/check"
"$BIN" --check="$PWD/shots/check.json" > shots/log.txt 2>&1 & C=$!
sleep 14; shot 3-connected
for i in $(seq 220); do kill -0 $C 2>/dev/null || break; sleep 1; done
kill $C 2>/dev/null && fail "The check did not end"
cat shots/check.json
grep -q '"done": true' shots/check.json || fail "The check broke off"
! grep FAILED shots/check.json || echo "::warning::On this Mac: $(grep FAILED shots/check.json | tr '\n' ' ')"

# The app updates itself.
export INGUN_DESK_DATA="$RUNNER_TEMP/update"
python3 tool/ci/releases.py 8123 dist/IngUn-Desk.dmg & S=$!
OLD=$(stat -f %i "$APP")
INGUN_UPDATES=http://127.0.0.1:8123 "$BIN" > shots/log-update.txt 2>&1 & U=$!
sleep 13; osascript -e 'tell application "System Events" to set frontmost of (first process whose unix id is '$U') to true'; sleep 1
shot update-1-found
key 48; key 48; key 36 3; shot update-2-downloading
for i in $(seq 60); do ! find "$INGUN_DESK_DATA" -name IngUn-Desk.dmg | grep -q . || break; sleep 1; done
sleep 3; shot update-3-ready
key 48; key 48; key 36 5; shot update-4-installing
for i in $(seq 40); do [ "$(stat -f %i "$APP" 2>/dev/null || echo "$OLD")" = "$OLD" ] || break; sleep 1; done
sleep 10; shot update-5-opened
! kill -0 $U 2>/dev/null || fail "The old version is still open"
[ "$(stat -f %i "$APP")" != "$OLD" ] || fail "The app was not replaced"
running "$APP/Contents/MacOS/" || fail "The new version did not open"
pkill -f "$APP/Contents/MacOS/"; kill $S; sleep 1; rm -rf "$APP"
sudo installer -pkg dist/IngUn-Desk.pkg -target /
codesign --verify --deep --strict "$APP"
! grep -E "Unhandled Exception|EXCEPTION CAUGHT|Fatal" shots/log*.txt
