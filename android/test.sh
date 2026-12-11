#!/bin/bash
# تجربة على هاتف افتراضي: تثبيت وفتح وصورة ونص الشاشة
set -uo pipefail
adb install -r hota.apk || exit 1
adb logcat -c; adb shell am start -W -n ma.hota.app/.MainActivity
sleep 40
# أول قراءة لنص صفحات الويب تأتي فارغة غالبًا، فنعيد المحاولة
for i in 1 2 3 4 5 6; do
  adb shell uiautomator dump /sdcard/u.xml; adb shell cat /sdcard/u.xml > u.xml
  grep -q 'الريكلام' u.xml && break
  sleep 10
done
adb exec-out screencap -p > screen.png
echo "--- text on screen"; grep -oE '(text|content-desc)="[^"]+"' u.xml | head -40
echo "--- log"; adb logcat -d | grep -E 'FATAL|AndroidRuntime: |chromium:' | tail -15
adb shell pidof ma.hota.app || { echo "APP STOPPED"; exit 1; }
grep -q 'الريكلام' u.xml || { echo "UI NOT SHOWN"; exit 1; }
echo "TEST PASSED"
