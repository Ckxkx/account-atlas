#!/usr/bin/env bash
# Android 12 crash hunt: installs the APK, cold-starts it the way a user does, walks the main screens and
# throws random taps at it, then keeps the crash buffer + full logcat + screenshots.
set -x
APK=${1:-Atlas.apk}
OUT=${2:-a12}
mkdir -p "$OUT"
P=dev.huichen.atlas
adb logcat -c || true
adb install -r "$APK"
adb shell settings put system screen_off_timeout 600000 || true
alive() { adb shell pidof $P >/dev/null && echo "ALIVE $1" || echo "DEAD $1"; }
# 1. plain cold start from the launcher entry (no extras, real splash path)
adb shell monkey -p $P -c android.intent.category.LAUNCHER 1
sleep 8; alive cold-start; adb exec-out screencap -p > "$OUT/01-cold.png"
# 2. cold start again (second launch: applyNight already set)
adb shell am force-stop $P; adb shell monkey -p $P -c android.intent.category.LAUNCHER 1
sleep 8; alive second-start; adb exec-out screencap -p > "$OUT/02-second.png"
# 3. dark / light system mode
adb shell cmd uimode night yes || true; sleep 4; alive night-yes; adb exec-out screencap -p > "$OUT/03-night.png"
adb shell cmd uimode night no || true; sleep 4; alive night-no
# 4. screens with demo data
for r in "--ei atlasTab 0" "--ei atlasTab 1" "--ei atlasTab 2" "--es atlasRoute identity" "--es atlasRoute picker" "--es atlasRoute settings" "--es atlasRoute new"; do
  adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity $r; sleep 6; alive "route $r"
  adb exec-out screencap -p > "$OUT/r-$(echo $r | tr -dc 'a-z0-9').png"
done
# 5. random taps (sheets, dialogs, tab switches)
adb shell am force-stop $P; adb shell am start -W -n $P/.MainActivity --ei atlasTab 0; sleep 5
adb shell monkey -p $P --pct-syskeys 0 --pct-appswitch 0 --throttle 250 -s 12 -v 1500 > "$OUT/monkey.txt" 2>&1 || true
alive monkey
adb logcat -d -b crash > "$OUT/crash-buffer.txt" || true
adb logcat -d > "$OUT/logcat.txt" || true
grep -n -A40 -E "FATAL EXCEPTION|Fatal signal|backtrace:|ANR in" "$OUT/logcat.txt" | head -400 > "$OUT/fatal.txt" || true
cat "$OUT/crash-buffer.txt" | head -200
cat "$OUT/fatal.txt" | head -200
