#!/bin/bash
# The Linux app looks at an emulator and controls it. Saves pictures of both.
set -ex
P=com.ingun.desk
mkdir -p shots
shot() { sleep "${2:-2}"; adb exec-out screencap -p > "shots/$1.png"; }
tap() { python3 tool/ci/tap.py "$@" || { shot error; adb logcat -d > shots/full-log.txt; exit 1; }; }
adb shell settings put global hide_error_dialogs 1
adb install test.apk
adb shell cmd locale set-app-locales $P --locales th
adb shell pm grant $P android.permission.POST_NOTIFICATIONS
adb shell am start -W -n $P/.MainActivity; shot 1-home 12
tap --see 'เปิดสิทธิ์'
# What a person turns on under Accessibility.
adb shell settings put secure enabled_accessibility_services $P/$P.Hands
adb shell settings put secure accessibility_enabled 1
sleep 5; shot 2-allowed
adb shell uiautomator dump /sdcard/ui.xml; adb exec-out cat /sdcard/ui.xml > ui.xml
PW=$(python3 - <<'PY'
import re
s = open("ui.xml").read()
words = re.findall(r'(?:text|content-desc)="([^"]*)"', s)
print(next(w for t in words for w in t.split() if re.fullmatch(r"[a-hjkmnp-z2-9]{6}", w)))
PY
)
adb forward tcp:47999 tcp:47820
export DISPLAY=:7 XDG_RUNTIME_DIR=$(mktemp -d) LIBGL_ALWAYS_SOFTWARE=1 INGUN_UPDATES=off INGUN_DESK_DATA=$(mktemp -d)
Xvfb :7 -screen 0 1280x800x24 -nolisten tcp & sleep 2
openbox & pulseaudio --start --exit-idle-time=-1 -n -L "module-null-sink sink_name=out" -L module-native-protocol-unix || true
# Android asks, somebody at the phone agrees; then a tap from afar on the
# button for the home screen, which only works if the phone is controlled.
ingun-desk --reach=127.0.0.1:47999 --password="$PW" --report="$PWD/shots/reach.json" --taps=0.5:0.985 > shots/log-linux.txt 2>&1 & C=$!
sleep 8; shot 3-android-asks 0
tap 'Start' || true
sleep 7; import -window root shots/4-controlled-from-linux.png; shot 5-phone 0
wait $C || { cat shots/reach.json; adb logcat -d > shots/full-log.txt; echo "::error::The phone was not reached"; exit 1; }
cat shots/reach.json
grep -q '"control":true' shots/reach.json
! adb shell dumpsys activity activities | grep -m1 topResumedActivity | grep $P || { echo "::error::The tap did not arrive"; exit 1; }
adb logcat -d | grep -E "flutter|IngUnDesk|AndroidRuntime" > shots/log.txt || true
! grep -E "FATAL EXCEPTION|Unhandled Exception" shots/log.txt
