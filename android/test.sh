#!/bin/bash
# تجربة على هاتف افتراضي: تثبيت وفتح وصورة ونص الشاشة
set -uo pipefail
adb install -r hota.apk || exit 1
adb logcat -c; adb shell am start -W -n ma.hota.app/.MainActivity
sleep 45
adb exec-out screencap -p > screen.png
adb shell uiautomator dump /sdcard/u.xml >/dev/null; adb shell cat /sdcard/u.xml > u.xml
grep -oE 'text="[^"]+"' u.xml | head -40
adb logcat -d | grep -E 'AndroidRuntime|chromium' | tail -15
adb shell pidof ma.hota.app || { echo "APP STOPPED"; exit 1; }
grep -q 'الخيوط' u.xml || { echo "UI NOT SHOWN"; exit 1; }
echo "TEST PASSED"
