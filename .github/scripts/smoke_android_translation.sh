#!/usr/bin/env bash
set -euo pipefail

log="${RUNNER_TEMP}/translation-emulator.log"
report_failure() {
  local status=$?
  trap - ERR
  local output
  output=$( {
    echo "Translation emulator check failed at line $1 (exit $status)."
    if [[ -f "$log" ]]; then tail -18 "$log"; fi
    timeout 8 adb logcat -d -s flutter:I AndroidRuntime:E ComponentDiscovery:W | tail -25
  } 2>&1 ) || true
  output=${output//%/%25}
  output=${output//$'\r'/%0D}
  output=${output//$'\n'/%0A}
  printf '::error title=Android translation smoke test::%s\n' "$output"
  exit "$status"
}
set -E
trap 'report_failure "$LINENO"' ERR

image='system-images;android-35;google_apis;x86_64'
sdkmanager 'emulator' "$image"
sudo chmod a+rw /dev/kvm
# Match the emulator's lookup path with the directory avdmanager writes.
export ANDROID_AVD_HOME="${RUNNER_TEMP}/translation-avd"
mkdir -p "$ANDROID_AVD_HOME"
printf 'no\n' | avdmanager create avd --name translation-smoke --package "$image" \
  --path "$ANDROID_AVD_HOME/translation-smoke.avd" --force
test -f "$ANDROID_AVD_HOME/translation-smoke.ini"
"$ANDROID_HOME/emulator/emulator" -avd translation-smoke -no-window -no-audio \
  -no-boot-anim -no-snapshot -gpu swiftshader_indirect >"$log" 2>&1 &
emulator_pid=$!
trap 'kill "$emulator_pid" 2>/dev/null || true' EXIT

flutter build apk --release --target-platform android-x64 \
  --target .github/scripts/translation_smoke.dart
export emulator_pid
timeout 240 bash -c '
  until [[ $(adb shell getprop sys.boot_completed 2>/dev/null | tr -d "\r") == 1 ]]; do
    kill -0 "$emulator_pid" || exit 1
    sleep 2
  done
'

adb install build/app/outputs/flutter-apk/app-release.apk
adb logcat -c
adb shell am start -W -n com.choisangjin.newsletterreader/.MainActivity
timeout 240 bash -c '
  while true; do
    result=$(adb logcat -d -s flutter:I | sed -n "/TRANSLATION_SMOKE_/p")
    if [[ -n "$result" ]]; then
      printf "%s\n" "$result"
      [[ "$result" == *TRANSLATION_SMOKE_PASS* ]]
      exit
    fi
    sleep 2
  done
'
