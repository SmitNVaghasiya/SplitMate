#!/usr/bin/env bash
# Starts an Android emulator on a GitHub runner and gets the two APKs of this repo's own runs.
# Usage: setup.sh <old artifact id> <new artifact id>
set -euo pipefail
api=${API:-34}
image="system-images;android-$api;google_apis;x86_64" # 30, 31, 34 and 35 run arm64 apps too; 33 does not
sudo chmod 666 /dev/kvm
# A private repo's runner has 7 GB free and the phone asks for a little more.
sudo rm -rf /usr/share/dotnet /opt/ghc /usr/local/.ghcup "$ANDROID_HOME/ndk"; df -h "$HOME" | tail -1
export ANDROID_AVD_HOME="$HOME/.android/avd"; mkdir -p "$ANDROID_AVD_HOME"
sdk="$ANDROID_HOME/cmdline-tools/latest/bin"
(yes 2>/dev/null || true) | "$sdk/sdkmanager" "$image" emulator platform-tools > /dev/null
echo no | "$sdk/avdmanager" create avd -n test -k "$image" -d pixel_5 --force > /dev/null
trap 'echo "--- emulator.log"; tail -25 emulator.log 2>/dev/null; adb devices' ERR
export PATH="$ANDROID_HOME/platform-tools:$ANDROID_HOME/emulator:$PATH"
echo "$ANDROID_HOME/platform-tools" >> "$GITHUB_PATH"

mkdir -p apk
i=0
for id in "$@"; do
  [ $i = 0 ] && name=old || name=new; i=1
  gh api "repos/$GITHUB_REPOSITORY/actions/artifacts/$id/zip" > apk/$name.apk
  if ! unzip -l apk/$name.apk | grep -q ' AndroidManifest.xml$'; then # a zip around the APK
    mv apk/$name.apk apk/$name.zip; unzip -p apk/$name.zip '*.apk' > apk/$name.apk; rm apk/$name.zip
  fi
  tools=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1)
  "$tools/aapt2" dump badging apk/$name.apk | grep '^package:'
  "$tools/apksigner" verify --print-certs apk/$name.apk | sed -n 's/.*certificate SHA-256 digest: */  signed with /p'
  echo "  libraries: $(unzip -l apk/$name.apk | grep -oE 'lib/[^/]+/[^/]+\.so$' | tr '\n' ' ')"
done

nohup emulator -avd test -no-window -no-audio -no-boot-anim -no-snapshot -gpu swiftshader_indirect \
  -memory ${PHONE_RAM:-4096} -cores "$(nproc)" -timezone "${PHONE_TZ:-Asia/Kolkata}" > emulator.log 2>&1 &
timeout 90 adb wait-for-device
timeout 420 bash -c 'until [ "$(adb shell getprop sys.boot_completed 2>/dev/null | tr -d "\r")" = 1 ]; do sleep 2; done'
adb root > /dev/null; sleep 3; adb wait-for-device
adb shell 'settings put global window_animation_scale 0; settings put global transition_animation_scale 0; settings put global animator_duration_scale 0; settings put secure show_ime_with_hard_keyboard 1; settings put system screen_off_timeout 1800000; wm size 1080x2400; input keyevent 82; logcat -G 16M'
echo "Android $(adb shell getprop ro.build.version.release), runs $(adb shell getprop ro.product.cpu.abilist)"
adb shell 'for p in com.google.android.googlequicksearchbox com.google.android.apps.wellbeing com.google.android.youtube com.google.android.apps.photos com.google.android.gm; do pm disable-user --user 0 $p > /dev/null 2>&1; done'
sleep 25 # a phone that has just started is too busy to answer
