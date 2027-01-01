#!/usr/bin/env bash
# Shared Android project preparation for CI (debug AND release jobs).
# SECURITY: this script must never reference signing secrets. Release signing
# is configured only in the protected `release` job of build.yml, after this
# script runs. PR/debug builds therefore never see keystore material.
set -euo pipefail

# --- Pick the new main.dart (entrypoint lives in lib/iq_NEW_secure.dart) ---

mkdir -p /tmp/backup
found=""
for f in lib/*.dart; do
  if grep -q "iq_enter" "$f" && grep -q "iq_renew" "$f"; then found="$f"; fi
done
echo "picked: $found"
test -n "$found" || { echo "ERROR: new main.dart not found in lib"; exit 1; }
n=$(wc -l < "$found")
echo "lines: $n"
test "$n" -gt 8000
cp "$found" /tmp/backup/main.dart


# --- Backup repo files that `flutter create` would overwrite ---
cp pubspec.yaml google-services.json /tmp/backup/
[ -f pubspec.lock ] && cp pubspec.lock /tmp/backup/
[ -f analysis_options.yaml ] && cp analysis_options.yaml /tmp/backup/
[ -d test ] && cp -r test /tmp/backup/test

# --- Create Flutter structure and restore repo files ---
flutter create . --project-name shlonkum_chat_iq --org com.shlonkum.chat --platforms android
cp /tmp/backup/pubspec.yaml pubspec.yaml
[ -f /tmp/backup/pubspec.lock ] && cp /tmp/backup/pubspec.lock pubspec.lock
[ -f /tmp/backup/analysis_options.yaml ] && cp /tmp/backup/analysis_options.yaml analysis_options.yaml
if [ -d /tmp/backup/test ]; then rm -rf test && cp -r /tmp/backup/test test; fi
cp /tmp/backup/main.dart lib/main.dart
test -f assets/icon.png
test -f assets/fist_a.png
test -f assets/hand_ring.png


# --- Set Arabic app name ---

sed -i 's/android:label="[^"]*"/android:label="شلونكم چات - IQ"/' android/app/src/main/AndroidManifest.xml


# --- Add permissions (internet, vibrate, notifications, microphone, location) ---

M=android/app/src/main/AndroidManifest.xml
grep -q "android.permission.INTERNET" $M || sed -i 's|<application|<uses-permission android:name="android.permission.INTERNET"/>\n    <application|' $M
grep -q "android.permission.VIBRATE" $M || sed -i 's|<application|<uses-permission android:name="android.permission.VIBRATE"/>\n    <application|' $M
grep -q "android.permission.POST_NOTIFICATIONS" $M || sed -i 's|<application|<uses-permission android:name="android.permission.POST_NOTIFICATIONS"/>\n    <application|' $M
grep -q "android.permission.RECORD_AUDIO" $M || sed -i 's|<application|<uses-permission android:name="android.permission.RECORD_AUDIO"/>\n    <application|' $M
grep -q "android.permission.USE_FULL_SCREEN_INTENT" $M || sed -i 's|<application|<uses-permission android:name="android.permission.USE_FULL_SCREEN_INTENT"/>\n    <application|' $M
grep -q "android.permission.WAKE_LOCK" $M || sed -i 's|<application|<uses-permission android:name="android.permission.WAKE_LOCK"/>\n    <application|' $M
grep -q "android.permission.ACCESS_FINE_LOCATION" $M || sed -i 's|<application|<uses-permission android:name="android.permission.ACCESS_FINE_LOCATION"/>\n    <application|' $M
grep -q "android.permission.ACCESS_COARSE_LOCATION" $M || sed -i 's|<application|<uses-permission android:name="android.permission.ACCESS_COARSE_LOCATION"/>\n    <application|' $M
grep -n "uses-permission" $M


# --- Add AdMob application id ---

ADMOB_APP_ID=ca-app-pub-7799109754295450~8601173926
export ADMOB_APP_ID

M=android/app/src/main/AndroidManifest.xml
grep -q "com.google.android.gms.ads.APPLICATION_ID" $M || sed -i "s|</application>|        <meta-data android:name=\"com.google.android.gms.ads.APPLICATION_ID\" android:value=\"${ADMOB_APP_ID}\"/>\n    </application>|" $M
grep -n "APPLICATION_ID" $M
grep -q "com.google.android.gms.ads.APPLICATION_ID" $M


# --- Disable Android backup (protects the session token) ---

M=android/app/src/main/AndroidManifest.xml
sed -i 's/android:allowBackup="true"/android:allowBackup="false"/' $M
grep -q "xmlns:tools" $M || sed -i 's|<manifest |<manifest xmlns:tools="http://schemas.android.com/tools" |' $M
grep -q "android:allowBackup" $M || sed -i 's|<application|<application android:allowBackup="false" android:fullBackupContent="false" tools:replace="android:allowBackup,android:fullBackupContent"|' $M
grep -n "allowBackup" $M
grep -q 'android:allowBackup="false"' $M


# --- Add Firebase (google-services) ---

cp /tmp/backup/google-services.json android/app/google-services.json
S=android/settings.gradle.kts
A=android/app/build.gradle.kts
grep -q "com.google.gms.google-services" $S || sed -i '/id("org.jetbrains.kotlin.android")/a\    id("com.google.gms.google-services") version "4.4.2" apply false' $S
grep -q "com.google.gms.google-services" $A || sed -i '/id("dev.flutter.flutter-gradle-plugin")/a\    id("com.google.gms.google-services")' $A
grep -n "google-services" $S $A
grep -q "com.google.gms.google-services" $S
grep -q "com.google.gms.google-services" $A


# --- Fix NDK ---

sed -i 's/ndkVersion = .*/ndkVersion = "27.0.12077973"/' android/app/build.gradle.kts
echo "y" | $ANDROID_HOME/cmdline-tools/latest/bin/sdkmanager "ndk;27.0.12077973"


# --- Enable core library desugaring (flutter_local_notifications) ---

A=android/app/build.gradle.kts
python3 - "$A" <<'PYEOF'
import sys
p = sys.argv[1]
s = open(p).read()
if 'coreLibraryDesugaringEnabled' not in s:
    assert 'compileOptions {' in s, 'compileOptions block not found'
    s = s.replace('compileOptions {', 'compileOptions {\n        isCoreLibraryDesugaringEnabled = true', 1)
if 'coreLibraryDesugaring(' not in s:
    if 'dependencies {}' in s:
        s = s.replace('dependencies {}', 'dependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}', 1)
    elif 'dependencies {' in s:
        s = s.replace('dependencies {', 'dependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")', 1)
    else:
        s = s + '\ndependencies {\n    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")\n}\n'
open(p, 'w').write(s)
print('--- desugaring lines ---')
for i, l in enumerate(s.splitlines(), 1):
    if 'esugaring' in l.lower():
        print(i, l.strip())
PYEOF


# --- MainActivity (fullscreen call + ringtone picker) ---

M=android/app/src/main/kotlin/com/shlonkum/chat/shlonkum_chat_iq/MainActivity.kt
cat > $M <<'MKT_EOF'
package com.shlonkum.chat.shlonkum_chat_iq

import android.content.Intent
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.media.RingtoneManager
import android.net.Uri
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var player: MediaPlayer? = null
    private var pickResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (android.os.Build.VERSION.SDK_INT >= 27) {
            setShowWhenLocked(true)
            setTurnScreenOn(true)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "iq_ringtone")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "pick" -> {
                        pickResult = result
                        val i = Intent(RingtoneManager.ACTION_RINGTONE_PICKER)
                        i.putExtra(RingtoneManager.EXTRA_RINGTONE_TYPE, RingtoneManager.TYPE_RINGTONE)
                        i.putExtra(RingtoneManager.EXTRA_RINGTONE_TITLE, "نغمة المكالمة")
                        i.putExtra(
                            RingtoneManager.EXTRA_RINGTONE_EXISTING_URI,
                            RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                        )
                        startActivityForResult(i, 7771)
                    }
                    "play" -> {
                        try {
                            val u = (call.argument<String>("uri") ?: "").trim()
                            val uri: Uri = if (u.isNotEmpty()) Uri.parse(u)
                                else RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
                            stopPlayer()
                            val p = MediaPlayer()
                            p.setDataSource(applicationContext, uri)
                            p.setAudioAttributes(
                                AudioAttributes.Builder()
                                    .setUsage(AudioAttributes.USAGE_NOTIFICATION_RINGTONE)
                                    .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                                    .build()
                            )
                            p.isLooping = true
                            p.prepare()
                            p.start()
                            player = p
                            result.success(true)
                        } catch (e: Exception) {
                            result.success(false)
                        }
                    }
                    "stop" -> {
                        stopPlayer()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun stopPlayer() {
        try {
            player?.stop()
        } catch (e: Exception) {}
        try {
            player?.release()
        } catch (e: Exception) {}
        player = null
    }

    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == 7771) {
            val r = pickResult
            pickResult = null
            if (r != null) {
                var uri: String? = null
                if (resultCode == RESULT_OK && data != null) {
                    val u = data.getParcelableExtra<Uri>(RingtoneManager.EXTRA_RINGTONE_PICKED_URI)
                    if (u != null) uri = u.toString()
                }
                r.success(uri)
            }
        }
    }

    override fun onDestroy() {
        stopPlayer()
        super.onDestroy()
    }
}
MKT_EOF
echo '--- MainActivity.kt head ---'
head -5 $M


# --- Prepare fonts folder ---

mkdir -p assets/google_fonts

# --- Add Maven mirror fallbacks (avoids Maven Central 429) ---

GU="${GRADLE_USER_HOME:-$HOME/.gradle}"
mkdir -p "$GU/init.d"
cat > "$GU/init.d/iq-maven-mirrors.gradle" <<'EOF'
def MIRRORS = [
    'https://maven-central.storage-download.googleapis.com/maven2',
    'https://dl.google.com/dl/android/maven2',
]

beforeSettings { settings ->
    settings.pluginManagement {
        repositories {
            MIRRORS.each { u -> maven { url u } }
            gradlePluginPortal()
            mavenCentral()
            google()
        }
    }
    settings.dependencyResolutionManagement {
        repositories {
            MIRRORS.each { u -> maven { url u } }
            google()
            mavenCentral()
        }
    }
}
EOF
echo "GRADLE_USER_HOME=$GU" >> "$GITHUB_ENV"
echo "init script written: $GU/init.d/iq-maven-mirrors.gradle"


# --- Bundle Arabic fonts (best effort, never fails the build) ---
bundle_fonts() {

  D=assets/google_fonts
  B=https://github.com/google/fonts/raw/main/ofl
  python3 -m pip install --quiet --break-system-packages fonttools || python3 -m pip install --quiet fonttools || true
  get() { curl -fsSL "$B/$1" -o "$D/$2" && echo "ok $2" || { echo "MISSING $2"; rm -f "$D/$2"; }; }
  inst() { local src="/tmp/vf_$2"; curl -fsSL "$B/$1" -o "$src" && python3 -m fontTools.varLib.instancer "$src" "${@:3}" -o "$D/$2" >/dev/null 2>&1 && echo "ok $2" || { echo "MISSING $2"; rm -f "$D/$2"; }; }
  get almarai/Almarai-Light.ttf Almarai-Light.ttf
  get almarai/Almarai-Regular.ttf Almarai-Regular.ttf
  get almarai/Almarai-Bold.ttf Almarai-Bold.ttf
  get almarai/Almarai-ExtraBold.ttf Almarai-ExtraBold.ttf
  get arefruqaa/ArefRuqaa-Regular.ttf ArefRuqaa-Regular.ttf
  get arefruqaa/ArefRuqaa-Bold.ttf ArefRuqaa-Bold.ttf
  inst "elmessiri/ElMessiri%5Bwght%5D.ttf" ElMessiri-Regular.ttf wght=400
  inst "elmessiri/ElMessiri%5Bwght%5D.ttf" ElMessiri-Medium.ttf wght=500
  inst "elmessiri/ElMessiri%5Bwght%5D.ttf" ElMessiri-SemiBold.ttf wght=600
  inst "elmessiri/ElMessiri%5Bwght%5D.ttf" ElMessiri-Bold.ttf wght=700
  inst "cinzel/Cinzel%5Bwght%5D.ttf" Cinzel-Regular.ttf wght=400
  inst "cinzel/Cinzel%5Bwght%5D.ttf" Cinzel-Bold.ttf wght=700
  inst "notosansarabic/NotoSansArabic%5Bwdth%2Cwght%5D.ttf" NotoSansArabic-Regular.ttf wdth=100 wght=400
  inst "notosansarabic/NotoSansArabic%5Bwdth%2Cwght%5D.ttf" NotoSansArabic-Medium.ttf wdth=100 wght=500
  inst "notosansarabic/NotoSansArabic%5Bwdth%2Cwght%5D.ttf" NotoSansArabic-Bold.ttf wdth=100 wght=700
  ls -la $D

}
bundle_fonts || echo "WARNING: font bundling failed (best effort, continuing)"
ls -la assets/google_fonts || true
