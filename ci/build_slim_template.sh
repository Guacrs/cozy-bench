#!/usr/bin/env bash
# Builds a Godot 4.7.2 arm64 release Android source zip with unused modules off.
# Output is build/slim-android-source.zip (the Gradle template, not the game APK).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/slim-android-source.zip"
FLAGS="$ROOT/ci/slim_scons_flags.txt"
NDK_VERSION="29.0.14206865"
SRC="/tmp/godot-src"

mkdir -p "$ROOT/build"
if [[ -f "$OUT" ]]; then
  echo "Slim template already present at $OUT"
  exit 0
fi

if [[ -z "${ANDROID_HOME:-}" ]]; then
  for candidate in /usr/lib/android-sdk /opt/android-sdk "${HOME}/Android/Sdk"; do
    if [[ -d "$candidate" ]]; then
      export ANDROID_HOME="$candidate"
      break
    fi
  done
fi
if [[ -z "${ANDROID_HOME:-}" || ! -d "$ANDROID_HOME" ]]; then
  echo "ANDROID_HOME is not set and no SDK directory was found"
  exit 1
fi
export ANDROID_SDK_ROOT="${ANDROID_SDK_ROOT:-$ANDROID_HOME}"

if [[ -z "${JAVA_HOME:-}" ]]; then
  if [[ -d /usr/lib/jvm/java-17-openjdk-amd64 ]]; then
    export JAVA_HOME=/usr/lib/jvm/java-17-openjdk-amd64
  fi
fi

SDKMANAGER="$(find "$ANDROID_HOME" -type f -name sdkmanager | head -1)"
if [[ -z "$SDKMANAGER" ]]; then
  echo "sdkmanager was not found under $ANDROID_HOME"
  exit 1
fi

echo "Installing Android NDK $NDK_VERSION"
# sdkmanager waits on a license prompt. Bound it so a stuck prompt cannot hold the job.
timeout 120 yes | "$SDKMANAGER" --licenses >/dev/null || true
"$SDKMANAGER" "ndk;${NDK_VERSION}"

if [[ ! -d "$SRC/.git" ]]; then
  rm -rf "$SRC"
  git clone --depth 1 --branch 4.7.2-stable https://github.com/godotengine/godot.git "$SRC"
fi

mapfile -t SCONS_FLAGS < <(grep -v '^[[:space:]]*#' "$FLAGS" | grep -v '^[[:space:]]*$')
cd "$SRC"
# shellcheck disable=SC2086
scons -j2 platform=android target=template_release arch=arm64 generate_android_binaries=yes "${SCONS_FLAGS[@]}"

if [[ ! -f "$SRC/bin/android_source.zip" ]]; then
  echo "scons did not produce bin/android_source.zip"
  find "$SRC/bin" -maxdepth 2 -type f | head -40
  exit 1
fi
cp -f "$SRC/bin/android_source.zip" "$OUT"
rm -rf "$SRC"
echo "Wrote $OUT ($(stat -c%s "$OUT") bytes)"
