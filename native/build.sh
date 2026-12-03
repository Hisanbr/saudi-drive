#!/bin/sh
# Builds the Android APK. Run from the repo root (used by .github/workflows/android.yml).
set -e
ROOT=$(pwd)
cd native
npm install --no-audit --no-fund
# Offline fallback copy of the game (shown if the live site can't load).
rm -rf www && mkdir www
cp -r "$ROOT/index.html" "$ROOT/manifest.webmanifest" "$ROOT/sw.js" "$ROOT/css" "$ROOT/js" "$ROOT/icons" "$ROOT/audio" www/
[ -d "$ROOT/models" ] && cp -r "$ROOT/models" www/ || true
[ -d "$ROOT/skies" ] && cp -r "$ROOT/skies" www/ || true
[ -d "$ROOT/textures" ] && cp -r "$ROOT/textures" www/ || true
rm -rf android
npx cap add android
npx cap sync android
APP=android/app/src/main
cp MainActivity.java $APP/java/io/github/hisanbr/saudidrive/MainActivity.java
# Landscape only, keep running through rotation/keyboard changes, vibration allowed.
sed -i 's#<activity#<activity android:screenOrientation="sensorLandscape"#' $APP/AndroidManifest.xml
sed -i 's#<uses-permission android:name="android.permission.INTERNET" />#<uses-permission android:name="android.permission.INTERNET" />\n    <uses-permission android:name="android.permission.VIBRATE" />#' $APP/AndroidManifest.xml
# App icon from the game's icon.
for d in mdpi hdpi xhdpi xxhdpi xxxhdpi; do
  for f in ic_launcher ic_launcher_round ic_launcher_foreground; do
    [ -f $APP/res/mipmap-$d/$f.png ] && cp "$ROOT/icons/icon-512.png" $APP/res/mipmap-$d/$f.png
  done
done
rm -f $APP/res/mipmap-anydpi-v26/ic_launcher*.xml
# Version code from the commit count so each build installs over the last.
VC=$(git -C "$ROOT" rev-list --count HEAD 2>/dev/null || echo 1)
sed -i "s/versionCode 1/versionCode $VC/" android/app/build.gradle
# Fixed signing key (committed debug-style key) so new APKs install over old ones.
cat >> android/app/build.gradle <<'G'
android {
  signingConfigs { fixed { storeFile file('../../debug.keystore'); storePassword 'android'; keyAlias 'androiddebugkey'; keyPassword 'android' } }
  buildTypes { release { signingConfig signingConfigs.fixed; minifyEnabled false } }
}
G
cd android && ./gradlew assembleRelease --no-daemon -q
cp app/build/outputs/apk/release/app-release.apk "$ROOT/SaudiDrive.apk"
