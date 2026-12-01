# Cozy Bench

A cozy gadget-repair game for Android. You work a warm bench, not a shop counter: six made-up gaming gadgets, the same careful repair each time, and no ads in the middle of a job.

Godot **4.7.2**, GDScript, package `com.guacrs.cozybench`.

## Why it looks and plays this way

The bench is **landscape** (the project setting is sensor landscape, so either long edge can sit on the table). The gadget stays on the left and the parts tray on the right, with large hit areas that do not stack on top of each other. On a wide phone such as a Galaxy S23 Ultra, 16:9 art is letterboxed and the front camera sits in that side margin instead of on a screw.

The renderer is **Compatibility** (OpenGL ES 3.0 / OpenGL 3.3). This is a 2.5D canvas of chunky shapes, so Vulkan’s clustered lighting would not change the picture, and GLES 3 is the steadier path on mid-range and high-end Adreno phones. The floor is Android SDK 26, which is above the Godot library minimum of 24.

Art and the little clicks are drawn and synthesized in the project. There are no third-party asset packs and no real brands. The shared drawing helpers (soft shadows, gradients, screws, glows) live in `scripts/paint.gd`.

## How to play

1. **Play** opens the bench. Six gadgets are shown with a picture. Fixed ones light up and get a **Fixed** tag.
2. The card at the bottom of the bench says what to do next, starting with **TAP**, **DRAG**, **RUB** or **PRESS**, and tracks your place in the eight steps. A pulsing ring and a fingertip point at the spot. For drags, a dashed arrow runs from the tray to the glowing socket. **Hint** makes the pointer bigger. A short how-to card appears before your first repair.
3. The repair is always the same sequence: unscrew, lift the shell, wipe the grime, swap one or two broken parts from the tray, set the badge in its only slot, close the shell, put the screws back, press **Power**.
4. Parts snap when they are near their own slot. A miss puts the part back in the tray. **Reset parts** does the same for anything you have already seated, until the shell is closed. Nothing is simulated with physics, so a part cannot fall off the desk or behind the bench.
5. A successful power-on is saved immediately. **Next gadget** opens the next one that still needs fixing. Leaving early starts that gadget over; finished ones stay fixed.
6. **Shop & Settings** has Mute, a gentle shake toggle, a button to show the how-to card again, and three buttons marked **Coming soon** (Remove Ads, Device pack, Skin pack). They charge nothing. This version has no ads SDK and no billing SDK.

## How to build

Install [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) and the matching Android export templates. Open this folder as the project.

Headless tests:

```bash
godot --headless --path . -s res://tests/run_tests.gd
```

Android debug export uses the **Android** preset (`export_presets.cfg`):

- package `com.guacrs.cozybench`, name `Cozy Bench`
- min SDK 26, arm64-v8a and x86_64
- Gradle build so the min SDK override is real
- debug keystore from the environment, not from the repo

```bash
export GODOT_ANDROID_KEYSTORE_DEBUG_PATH=/tmp/debug.keystore
export GODOT_ANDROID_KEYSTORE_DEBUG_USER=androiddebugkey
export GODOT_ANDROID_KEYSTORE_DEBUG_PASSWORD=android
keytool -genkeypair -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
  -keystore /tmp/debug.keystore -storepass android -keypass android \
  -dname "CN=Cozy Bench Debug, OU=Local, O=Guacrs, L=NA, ST=NA, C=US"
godot --headless --path . --export-debug "Android" build/cozy-bench-debug.apk
```

The standard Android debug password is not a release secret. Do not commit a keystore.

The phone build is the **Android Slim** preset: release export, arm64-v8a only, native libraries stored compressed, and a CI-built Godot template (`ci/slim_scons_flags.txt`) with 3D, Vulkan, advanced GUI, and unused modules left out. The artifact name is **`cozy-bench-arm64-release-apk`**. That file is the one to sideload on a Galaxy S23 Ultra. The debug APK stays fat on purpose so the x86_64 emulator can install it.

Each CI run stamps the APK with a rising version code (the run number), so a newer build can install over an older one.

### Keep one signing key, so updates keep your progress

Android only installs an update over an app signed with the same key. Add these three repository secrets (**Settings → Secrets and variables → Actions → New repository secret**) and every release APK is signed with the same key:

| Secret | Value |
| --- | --- |
| `ANDROID_KEYSTORE_BASE64` | the keystore file, base64-encoded |
| `ANDROID_KEYSTORE_PASSWORD` | its password |
| `ANDROID_KEYSTORE_ALIAS` | the key alias |

To make a keystore:

```bash
keytool -genkeypair -alias cozybench -keyalg RSA -keysize 2048 -validity 10000 \
  -keystore cozybench.keystore -dname "CN=Cozy Bench, O=Guacrs, C=US"
base64 -w0 cozybench.keystore   # paste this into ANDROID_KEYSTORE_BASE64
```

Keep the keystore and password somewhere safe, and never commit them. Without the secrets, CI falls back to a throwaway key and shows a warning; that APK works, but you have to uninstall the old one (losing saved progress) before installing it. The debug APK is signed with that same key, so it can update the slim build and the other way around.

The Android **Back** button steps back one screen: it closes the how-to card, then leaves the bench, then returns to the title screen. Back on the title screen quits.

GitHub Actions (`.github/workflows/ci.yml`) runs on every push to `main`: Godot 4.7.2 via `barichello/godot-ci:4.7.2`, the headless tests, a debug APK uploaded as **`cozy-bench-debug-apk`**, the slim arm64 release APK, then an Android emulator install of the debug APK that looks for `COZY_BENCH_READY devices=6` and fails on `FATAL EXCEPTION`.

## How to add a device

Devices do not define their own steps. They only add data.

1. Copy `data/devices/lumen_pocket.json` to a new file in `data/devices/`.
2. Set a unique `id`, `order`, `name`, one- or two-line `flavor`, and a `kind` of `handheld`, `headset`, `capture`, `mic`, `stick`, or `gamepad`. An unknown kind draws as a handheld.
3. Pick `screws` and `grime` ids that already exist in `data/layout.json` (`s0`–`s3`, `g0`–`g2`).
4. Add one or two `parts`. Each needs an `id`, a `name`, and a slot of `slot_a` or `slot_b`.
5. Optional `sticker` must use `slot_sticker` only. The game will not accept any other slot, so a badge cannot be stuck in the wrong place.
6. Colors live under `palette` as hex strings (`body`, `accent`, `screen`).
7. Run the tests. They load every file in `data/devices/`, check that each step’s hit areas exist and do not cover each other, and play the whole repair through power-on.

The shared order is `data/action_set.json`. Hit areas and the snap distance are `data/layout.json`. Keeping new gadgets on that layout is what stops parts from becoming unreachable.

To sell packs later, replace the `Billing` autoload (`scripts/placeholder_billing.gd`) with a Google Play Billing implementation that still exposes `list_products()` and `purchase(product_id)`. Leave the repair scene alone; it never calls the shop.
