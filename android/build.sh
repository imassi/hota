#!/bin/bash
# يبني hota.apk بأدوات Android SDK فقط. مفتاح التوقيع مؤقت ولا يُحفظ.
set -euo pipefail
cd "$(dirname "$0")"
BT=$(ls -d "$ANDROID_HOME"/build-tools/*[0-9] | sort -V | tail -1)
JAR=$(ls -d "$ANDROID_HOME"/platforms/android-3[4-9]*/android.jar | sort -V | head -1)
echo "tools: $BT $JAR"
W=$(mktemp -d); mkdir "$W/cls" "$W/dex"
"$BT/aapt2" compile --dir res -o "$W/res.zip"
"$BT/aapt2" link -I "$JAR" --manifest AndroidManifest.xml --min-sdk-version 24 --target-sdk-version 34 -o "$W/a.apk" "$W/res.zip"
javac -encoding UTF-8 -source 11 -target 11 -classpath "$JAR" -d "$W/cls" src/MainActivity.java
"$BT/d8" --release --min-api 24 --lib "$JAR" --output "$W/dex" $(find "$W/cls" -name '*.class')
(cd "$W/dex" && zip -q "$W/a.apk" classes.dex)
"$BT/zipalign" -f 4 "$W/a.apk" "$W/b.apk"
P=$(openssl rand -hex 16)
keytool -genkeypair -keystore "$W/k.jks" -storepass "$P" -alias hota -keyalg RSA -keysize 2048 -validity 10000 -dname CN=Hota >/dev/null 2>&1
"$BT/apksigner" sign --v4-signing-enabled false --ks "$W/k.jks" --ks-pass "pass:$P" --out ../hota.apk "$W/b.apk"
"$BT/apksigner" verify --verbose ../hota.apk > "$W/v.txt"; head -4 "$W/v.txt"
ls -la ../hota.apk
