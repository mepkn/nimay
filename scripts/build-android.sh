#!/bin/bash
# Builds bin/nimay.apk with the SDK tools alone (no Gradle); `--install` also puts it on the USB phone.
# android/release.jks is created on first run and git-ignored: keep it, updates must use the same key.
# The Release workflow sets COMMIT, which turns the update check on.
set -euo pipefail
cd "$(dirname "$0")/../android"
SDK="${ANDROID_HOME:-$HOME/Library/Android/sdk}"
BT="$(ls -d "$SDK"/build-tools/* | sort -V | tail -1)"
JAR="$(ls -d "$SDK"/platforms/android-*/android.jar | sort -V | tail -1)"
if [ -x /usr/libexec/java_home ]; then JAVA_HOME="$(/usr/libexec/java_home -v 17)"; export JAVA_HOME; fi # else CI sets it
O=../bin/android
rm -rf "$O"; mkdir -p "$O"
"$BT/aapt2" compile --dir res -o "$O/res.zip"
"$BT/aapt2" link -o "$O/app.apk" -I "$JAR" --manifest AndroidManifest.xml --version-code 1 --version-name "${COMMIT:-dev}" --java "$O/gen" "$O/res.zip"
"$JAVA_HOME/bin/javac" -nowarn --release 17 -cp "$JAR" -d "$O/classes" $(find src "$O/gen" -name '*.java')
"$BT/d8" --release --lib "$JAR" --min-api 33 --output "$O" $(find "$O/classes" -name '*.class')
(cd "$O" && zip -qj app.apk classes.dex)
"$BT/zipalign" -f 4 "$O/app.apk" "$O/aligned.apk"
if [ ! -f release.jks ]; then
  (umask 077; openssl rand -hex 24 > release.jks.pass
   "$JAVA_HOME/bin/keytool" -genkeypair -keystore release.jks -storepass:file release.jks.pass -alias nimay -keyalg RSA -keysize 3072 -validity 10000 -dname CN=Nimay)
fi
"$BT/apksigner" sign --ks release.jks --ks-pass file:release.jks.pass --out ../bin/nimay.apk "$O/aligned.apk"
"$BT/apksigner" verify ../bin/nimay.apk
echo "Built bin/nimay.apk"
if [ "${1:-}" = --install ]; then "$SDK/platform-tools/adb" install -r ../bin/nimay.apk; fi
