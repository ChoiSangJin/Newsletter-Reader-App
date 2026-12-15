#!/usr/bin/env bash
set -euo pipefail

image='system-images;android-35;google_apis;x86_64'
sdkmanager 'emulator' "$image"
sudo chmod a+rw /dev/kvm
printf 'no\n' | avdmanager create avd --name translation-smoke --package "$image" --force
"$ANDROID_HOME/emulator/emulator" -avd translation-smoke -no-window -no-audio \
  -no-boot-anim -no-snapshot -gpu swiftshader_indirect >"${RUNNER_TEMP}/translation-emulator.log" 2>&1 &
emulator_pid=$!
trap 'kill "$emulator_pid" 2>/dev/null || true' EXIT

flutter build apk --release --target-platform android-x64 \
  --target .github/scripts/translation_smoke.dart
if ! timeout 180 bash -c 'adb wait-for-device && until [[ $(adb shell getprop sys.boot_completed | tr -d "\r") == 1 ]]; do sleep 2; done'; then
  tail -80 "${RUNNER_TEMP}/translation-emulator.log"
  exit 1
fi

adb install build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -W -n com.choisangjin.newsletterreader/.MainActivity
if ! timeout 240 bash -c '
  while true; do
    result=$(adb logcat -d -s flutter:I | sed -n "/TRANSLATION_SMOKE_/p")
    if [[ -n "$result" ]]; then
      printf "%s\n" "$result"
      [[ "$result" == *TRANSLATION_SMOKE_PASS* ]]
      exit
    fi
    sleep 2
  done
'; then
  adb logcat -d -s flutter:E AndroidRuntime:E ComponentDiscovery:W
  exit 1
fi
