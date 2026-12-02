#!/usr/bin/env bash
# Drives the installed debug APK from the title through the painted bench and
# saves adb screencaps. The APK only enters this path when user://capture exists.
set -euo pipefail

APK="${1:?path to apk}"
SDK="${ANDROID_SDK_ROOT:-${ANDROID_HOME:-}}"
AAPT="$(find "$SDK/build-tools" -type f -name aapt | sort | tail -1)"
PKG="$("$AAPT" dump badging "$APK" | sed -n "s/^package: name='\([^']*\)'.*/\1/p" | head -1)"
ACT="com.godot.game.GodotAppLauncher"
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/build/captures"
mkdir -p "$OUT"

if ! python3 -c "import PIL" 2>/dev/null; then
  sudo apt-get update
  sudo apt-get install -y python3-pil
fi

USER_LINE="$(adb logcat -d | sed -n 's/.*COZY_BENCH_USER //p' | tail -1 | tr -d '\r')"
echo "user dir: ${USER_LINE:-unknown}"
REL="files"
case "$USER_LINE" in
  */files) REL="files" ;;
  */files/*) REL="files/${USER_LINE##*/files/}" ;;
esac
adb shell am force-stop "$PKG"
sleep 2
if ! adb shell run-as "$PKG" /system/bin/mkdir -p "$REL"; then
  echo "run-as failed; the debug APK must be debuggable so the capture flag can be planted"
  exit 1
fi
adb shell run-as "$PKG" /system/bin/touch "$REL/capture"
adb logcat -c
adb shell am start -W -n "$PKG/$ACT"

wait_line() {
  local needle="$1"
  local i
  for i in $(seq 1 90); do
    if adb logcat -d | grep -q "$needle"; then
      return 0
    fi
    if adb logcat -d | grep -q "CAPTURE_FAIL"; then
      echo "Capture driver failed"
      adb logcat -d | grep -E "CAPTURE|Painted|COZY_BENCH" | tail -40
      return 1
    fi
    sleep 1
  done
  echo "Timed out waiting for $needle"
  adb logcat -d | grep -E "CAPTURE|Painted|COZY_BENCH|godot" | tail -80
  return 1
}

shot() {
  local name="$1"
  wait_line "CAPTURE_STAGE ${name}"
  sleep 1
  adb exec-out screencap -p > "$OUT/${name}.png"
  # The same frame from the app's render target, in case the emulator
  # compositor drops the SurfaceView and screencap sees only the clear color.
  adb exec-out run-as "$PKG" cat "$REL/frame_${name}.png" > "$OUT/viewport-${name}.png" || true
  adb shell run-as "$PKG" /system/bin/touch "$REL/capture_next"
  echo "saved $OUT/${name}.png"
}

shot menu
shot select
shot walter
shot whole
shot mid
shot apart
shot clean
wait_line "CAPTURE_DONE"
echo "---- godot log ----"
adb logcat -d | grep -E "COZY_BENCH|CAPTURE_|Program linking|Shader compilation|OpenGL API|ERROR:" | tail -60

python3 - "$OUT" << 'PY'
import sys
from pathlib import Path
from PIL import Image
import statistics

out = Path(sys.argv[1])
names = ["menu", "select", "walter", "whole", "mid", "apart", "clean"]
for name in names:
    extra = out / f"viewport-{name}.png"
    if not extra.exists() or extra.stat().st_size < 32:
        print(f"viewport-{name}: missing")
        continue
    vim = Image.open(extra).convert("RGB")
    print(f"viewport-{name}: {vim.size[0]}x{vim.size[1]} bytes={extra.stat().st_size}")
failed = False
for name in names:
    path = out / f"{name}.png"
    im = Image.open(path).convert("RGB")
    samples = []
    teal = 0
    wood = 0
    for y in range(0, im.height, 10):
        for x in range(0, im.width, 10):
            r, g, b = im.getpixel((x, y))
            samples.append((r + g + b) / 3.0)
            if g > r + 12 and g > 70 and b > 55:
                teal += 1
            if r > 90 and r > g + 8 and r > b:
                wood += 1
    spread = statistics.pstdev(samples) if len(samples) > 1 else 0.0
    print(f"{name}: {im.size[0]}x{im.size[1]} spread={spread:.1f} teal={teal} wood={wood} bytes={path.stat().st_size}")
    # A missing painting is a flat clear color. The desk has wood and the mat is teal.
    if spread < 18.0 or path.stat().st_size < 40000:
        print(f"FAIL {name} does not look like the painted bench")
        failed = True
    if name in ("menu", "select", "whole", "mid", "apart") and (teal < 20 or wood < 20):
        print(f"FAIL {name} is missing the wooden desk or the teal mat")
        failed = True
if failed:
    sys.exit(1)
print("Screencaps show the painted desk")
PY
