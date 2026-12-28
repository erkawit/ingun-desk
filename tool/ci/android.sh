#!/bin/bash
# The Android app on an emulator controls the Linux app. Saves pictures of both.
set -ex
P=com.ingun.desk
mkdir -p shots
# What still runs would keep the emulator, and the build, from ending.
trap 'kill $(jobs -p) 2>/dev/null || true' EXIT
shot() { sleep "${2:-2}"; adb exec-out screencap -p > "shots/$1.png"; }
tap() { python3 tool/ci/tap.py "$@" || { shot error; adb logcat -d > shots/full-log.txt; exit 1; }; }
# Fails if a file has what must not be in it.
none() { if grep -E "$1" "$2"; then echo "::error::Found in $2: $1"; exit 1; fi; }
# The phone asks the Linux computer, whose person accepts (10.0.2.2 from inside the emulator).
connect() {
  tap android.widget.EditText; adb shell input text 10.0.2.2; adb shell input keyevent 66; sleep 7
  shot "$1-waiting" 0; import -window root "shots/$1-host-asks.png"
  xdotool mousemove 795 631 click 1; sleep 6
  for w in $(xdotool search --onlyvisible --name 'IngUn Desk'); do xdotool windowminimize "$w"; done
}
# The picture of the computer, not just its frame, has to be there.
seen() {
  for i in $(seq 8); do
    shot "$1"
    BRIGHT=$(convert "shots/$1.png" -crop 1080x600+0+1000 -colorspace gray -format '%[fx:int(mean*255)]' info:)
    [ "$BRIGHT" -lt 60 ] || return 0
    sleep 3
  done
  import -window root shots/9-host.png; adb logcat -d > shots/full-log.txt
  echo "::error::No picture of the computer on the phone: $1"; exit 1
}
adb shell settings put global hide_error_dialogs 1
adb install test.apk
adb shell cmd locale set-app-locales $P --locales th
adb shell am start -W -n $P/.MainActivity; shot 1-home 12

# A phone only controls: nothing in it lets anyone see or control the phone.
"$(ls "$ANDROID_HOME"/build-tools/*/aapt | sort -V | tail -1)" dump xmltree test.apk AndroidManifest.xml > shots/manifest.txt
none 'BIND_ACCESSIBILITY|AccessibilityService|FOREGROUND_SERVICE|MEDIA_PROJECTION|mediaProjection|SYSTEM_ALERT_WINDOW|RECORD_AUDIO|permission.CAMERA' shots/manifest.txt
# A test build finds the newest release and offers it.
python3 tool/ci/tap.py 'ภายหลัง' || true
tap --see 'ควบคุมเครื่องอื่น'
adb exec-out cat /sdcard/ui.xml > ui.xml
none 'รหัสผ่านครั้งเดียว|เปิดสิทธิ์' ui.xml
adb shell cat /proc/net/tcp /proc/net/tcp6 /proc/net/udp /proc/net/udp6 > shots/ports.txt
none ': [0-9A-F]+:BACC ' shots/ports.txt

export DISPLAY=:7 XDG_RUNTIME_DIR=$(mktemp -d) LIBGL_ALWAYS_SOFTWARE=1 INGUN_UPDATES=off
Xvfb :7 -screen 0 1280x800x24 -nolisten tcp & sleep 2
openbox & pulseaudio --start --exit-idle-time=-1 -n -L "module-null-sink sink_name=out" -L module-native-protocol-unix || true

# The phone controls the Linux computer.
# These pictures are also the ones on the website.
export INGUN_DESK_DATA=$(mktemp -d)
echo '{"id":"2256574536","name":"คอมที่ออฟฟิศ","language":"th"}' > "$INGUN_DESK_DATA/settings.json"
ingun-desk > shots/log-host.txt 2>&1 & H=$!
sleep 8
adb shell cmd uimode night no
shot 6-home-light 5
connect 8
# It draws the picture, then ends with 1 all the same.
display -window root -resize '1280x800!' design/sample-desktop.jpg || true; sleep 8
seen 9-computer-light
import -window root shots/9-host.png
# A tap on the phone moves the mouse of the computer.
eval "$(xdotool getmouselocation --shell)"; WAS="$X $Y"
adb shell input tap 400 1150; sleep 2
eval "$(xdotool getmouselocation --shell)"; [ "$X $Y" != "$WAS" ]
adb shell cmd uimode night yes; shot 9-computer-dark 5
adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity; shot 6-home-dark 10
# Every connection shows the picture, not only most of them.
for n in 1 2 3 4 5; do
  connect "10-again-$n"
  seen "10-again-$n"
  adb shell am force-stop $P; sleep 2; adb shell am start -W -n $P/.MainActivity; sleep 8
done
adb logcat -d | grep -E "flutter|IngUnDesk|AndroidRuntime" > shots/log.txt || true
none 'FATAL EXCEPTION|Unhandled Exception' shots/log.txt
kill $H
