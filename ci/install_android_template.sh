#!/usr/bin/env bash
# Unpacks Godot's official Android gradle sources into res://android/build.
# Gradle export refuses to run until that template is installed. It is not committed.
set -euo pipefail

ZIP="${1:-}"
if [[ -z "$ZIP" ]]; then
  ZIP="${HOME}/.local/share/godot/export_templates/4.7.2.stable/android_source.zip"
  if [[ ! -f "$ZIP" ]]; then
    ZIP="/root/.local/share/godot/export_templates/4.7.2.stable/android_source.zip"
  fi
fi
if [[ ! -f "$ZIP" ]]; then
  echo "android_source.zip was not found: ${1:-official export templates}"
  exit 1
fi

rm -rf android
mkdir -p /tmp/cozy-android-src android/build
unzip -q "$ZIP" -d /tmp/cozy-android-src

if [[ -f /tmp/cozy-android-src/build.gradle ]]; then
  cp -a /tmp/cozy-android-src/. android/build/
else
  gradle_file="$(find /tmp/cozy-android-src -name build.gradle -print -quit)"
  if [[ -z "$gradle_file" ]]; then
    echo "android_source.zip has no build.gradle"
    find /tmp/cozy-android-src -maxdepth 3 -type d | head -40
    exit 1
  fi
  cp -a "$(dirname "$gradle_file")/." android/build/
fi

# Godot compares this with the engine version before it will build.
printf '%s\n' "4.7.2.stable" > android/.build_version
# Keep the editor from importing the Java sources as game assets.
printf '\n' > android/build/.gdignore
test -f android/build/build.gradle
echo "Installed Android build template at android/build"
