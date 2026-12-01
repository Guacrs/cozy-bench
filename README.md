# Cozy Bench

A cozy gadget-repair game for Android. You work a warm bench, not a shop counter: six made-up gaming gadgets, each opened a little differently, and no ads in the middle of a job.

Godot **4.7.2**, GDScript, package `com.guacrs.cozybench`.

## Why it looks and plays this way

The bench is **landscape** (the project setting is sensor landscape, so either long edge can sit on the table). The gadget stays on the left and the parts tray on the right, with large hit areas that do not stack on top of each other. On a wide phone such as a Galaxy S23 Ultra, 16:9 art is letterboxed and the front camera sits in that side margin instead of on a screw.

The renderer is **Compatibility** (OpenGL ES 3.0 / OpenGL 3.3). This is a 2.5D canvas of chunky shapes, so Vulkan’s clustered lighting would not change the picture, and GLES 3 is the steadier path on mid-range and high-end Adreno phones. The floor is Android SDK 26, which is above the Godot library minimum of 24.

Art and the little clicks are drawn and synthesized in the project. There are no third-party asset packs and no real brands. The shared drawing helpers (soft shadows, gradients, screws, glows) live in `scripts/paint.gd`.

## How to play

1. **Play** opens the bench. Six gadgets are shown with a picture. Fixed ones light up and show their best stars.
2. Tools hang in the **rack** on the left: a Phillips (+) driver, a Torx (star) driver, a pry tool and a tester. Tap one to pick it up and tap it again to put it down. Each screw needs the driver that fits its head, and some gadgets mix both.
3. Every repair follows the same nine steps, done with real hand motions:
   - **Twist** each screw out by circling your finger around it.
   - **Pry** the lid: hold the pry tool and drag on the case.
   - **Scrub** the dust off the board.
   - **Test** each part with the tester. Dead parts can look fine until you test them, and some gadgets hide one dead part next to a healthy one.
   - **Pull** the dead part out, then **drag** the spare in from the tray.
   - **Drag** the badge onto its spot, then press and **hold** it down.
   - **Swipe** the lid shut.
   - Tap each screw in the dish and **twist** it home.
   - Press and **hold** Power.
4. The card at the bottom says what to do, but not where. On your first gadget a ring and a fingertip show each move. After that they only appear when you pause for a few seconds, after a slip, or when you press **Hint**.
5. Each repair earns 1 to 3 stars. One comes off for pressing Hint, and one for three or more slips (such as the wrong driver or pulling a healthy part). Nothing can break or fall off the bench, and your best stars are kept.
6. Parts snap when they are near their own socket. **Reset parts** returns seated parts to the tray until the lid is closed. **Next gadget** opens the next one that still needs fixing.
7. **Shop & Settings** has Mute, a gentle shake toggle, a button to show the how-to card again, and three buttons marked **Coming soon** (Remove Ads, Device pack, Skin pack). They charge nothing. This version has no ads SDK and no billing SDK.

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
3. Pick `screws` from the eight spots in `data/layout.json` (`s0`–`s3` are the corners, `s4`/`s5` top and bottom middle, `s6`/`s7` left and right middle) and `grime` from `g0`–`g2`.
4. Set `screw_head` to `phillips` or `torx`. To mix heads, add `screw_heads`, for example `{"s5": "torx"}`.
5. Add one or two broken `parts`. Each needs an `id`, a `name`, and a socket of `slot_a` or `slot_b`. With one broken part, you can add a `healthy` part in the other socket, so the player has to test to find the fault.
6. Optional `sticker` must use `slot_sticker` only. The game will not accept any other slot, so a badge cannot be stuck in the wrong place.
7. Colors live under `palette` as hex strings (`body`, `accent`, `screen`).
8. Run the tests. They load every file in `data/devices/`, check that each step's hit areas exist and do not cover each other or the tool rack, and play the whole repair through power-on with the right tools.

The shared order is `data/action_set.json`. Hit areas and the snap distance are `data/layout.json`. Keeping new gadgets on that layout is what stops parts from becoming unreachable.

To sell packs later, replace the `Billing` autoload (`scripts/placeholder_billing.gd`) with a Google Play Billing implementation that still exposes `list_products()` and `purchase(product_id)`. Leave the repair scene alone; it never calls the shop.
