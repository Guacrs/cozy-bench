#!/usr/bin/env bash
# Installs the debug APK and checks the main scene starts without a fatal crash.
set -euo pipefail

APK="${1:?path to apk}"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
if [[ -z "$SDK" ]]; then
  echo "Android SDK is not set"
  exit 1
fi
AAPT="$(find "$SDK/build-tools" -type f -name aapt | sort | tail -1)"
if [[ -z "$AAPT" ]]; then
  echo "aapt was not found under $SDK"
  exit 1
fi

PKG="$("$AAPT" dump badging "$APK" | sed -n "s/^package: name='\([^']*\)'.*/\1/p" | head -1)"
ACT="$("$AAPT" dump badging "$APK" | sed -n "s/.*launchable-activity: name='\([^']*\)'.*/\1/p" | head -1)"
echo "package=$PKG"
echo "activity=$ACT"
if [[ "$PKG" != "com.guacrs.cozybench" ]]; then
  echo "Unexpected package id"
  exit 1
fi
if [[ -z "$ACT" ]]; then
  echo "No launchable activity"
  exit 1
fi

adb install -r -t "$APK"
adb logcat -c
adb shell am start -W -n "$PKG/$ACT"
# Godot's first frame on a software GPU is slower than a phone.
sleep 20
LOG="${RUNNER_TEMP:-/tmp}/cozy-bench-logcat.txt"
adb logcat -d > "$LOG"
if grep -q "FATAL EXCEPTION" "$LOG"; then
  echo "FATAL EXCEPTION in logcat"
  grep -n -A 40 "FATAL EXCEPTION" "$LOG" | head -160
  exit 1
fi
if ! grep -q "COZY_BENCH_READY devices=6" "$LOG"; then
  echo "Main scene did not report 6 devices"
  grep -i -E "godot|cozy|AndroidRuntime" "$LOG" | tail -120
  exit 1
fi
PID="$(adb shell pidof "$PKG" | tr -d '\r')"
if [[ -z "$PID" ]]; then
  echo "Process exited after launch"
  exit 1
fi
echo "Launch OK pid=$PID"
