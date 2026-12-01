# Cozy Bench

A cozy gadget-repair game for Android. You work a warm bench, not a shop counter: fifteen made-up gaming gadgets arrive over six days, each with a note from the person who loves it, and no ads in the middle of a job.

Godot **4.7.2**, GDScript, package `com.guacrs.cozybench`.

## Why it looks and plays this way

The bench is **portrait** (720×1280, letterboxed on taller phones). A blue cutting mat fills the middle of the screen with the gadget upper-middle. Every piece that comes off — screws into a round dish, shells, panels, the lens, the battery, the board — flies to its own spot around the gadget and stays there. Before it comes off, that spot is a faint ghost of the piece. The tools are in a row along the bottom, and a sticky note in the top right counts progress ("Take apart 3/12"). Hit areas are large and never stack on top of each other.

The renderer is **Compatibility** (OpenGL ES 3.0 / OpenGL 3.3). This is a 2.5D canvas of chunky shapes, so Vulkan’s clustered lighting would not change the picture, and GLES 3 is the steadier path on mid-range and high-end Adreno phones. The floor is Android SDK 26, which is above the Godot library minimum of 24.

Art and the little clicks are drawn and synthesized in the project. There are no third-party asset packs and no real brands. The shared drawing helpers (soft shadows, gradients, screws, glows) live in `scripts/paint.gd`.

## How to play

1. **Play** opens the day picker. Each day brings 2 or 3 gadgets; the next day opens once today's are all fixed. Day 1 starts with an easy tutorial gadget.
2. Every gadget arrives with a short **note from its owner** and what's wrong in their words. After power-on there is a **thank-you card** with a tiny animated scene of the gadget back in use.
3. Tools sit in a **row along the bottom**: Phillips (+) and Torx (star) drivers, a pry tool, a tester, and two tools from the Workshop: a **soldering iron** and a **suction cup**. Each screw needs the driver that fits its head. While cleaning, that row becomes a **sponge** and a **spray bottle**.
4. Repairs follow one shared order, done with real hand motions. Gadgets only use the layers they have:
   - **Twist** screws out by circling a finger around each one: counterclockwise to loosen, clockwise to tighten (lefty-loosey, righty-tighty). Turning the wrong way does nothing and just reminds you which way.
   - **Lift** cracked glass or a button plate: hold the suction cup on it, then pull.
   - **Pry** the lid open.
   - **Slide** the battery out, **flick** ribbon-cable latches up, and **lift** the metal shield off.
   - **Clean**, one piece at a time. Each dirty piece slides to the middle of the mat. Grime covers the whole piece; scrubbing back and forth wipes it away and a bar along the bottom fills up. Shells and panels want the sponge, glass and lenses want the spray. The wrong one only leaves a note. At the end of a piece it says **Spotless!**, then the next piece slides in. Between pieces, every dirty part sits on the mat with a little icon of the tool it needs. The sticky note counts them ("Clean 2/6").
   - **Test** each part with the tester, **pull** the dead one and **drag** in the spare. Keyed parts land the wrong way round: **tap** to turn them until the notches match, then **hold** to seat them.
   - **Fix the board** by dragging the iron along every line. The header counts how many are left ("6 lines left"). A heat bar under the board is only a picture and can never fail you. Lifting your finger keeps finished lines. **Skip** is always there, free, and nothing can cover it.
   - Press the badge on, then put everything back **in order**: shield, ribbons, battery, lid, screws, new glass. Reaching for something out of order only shows a gentle note.
   - Press and **hold** Power.
   - **3D bench (Lumen Pocket, the tutorial gadget):** the gadget is a real 3D object. Drag anywhere on it to turn it over. Screws hide on the back and the bottom edge, and you can only touch a piece once its side faces you. If you're looking at the wrong side, the card says **TURN** and an arrow shows which way to drag.
5. There's no prompt on every step. The **sticky note** at the top right shows the gadget, which part of the job you're on (Take apart, Clean, Fix, Put back, Power on) and a counter. Words only appear under the tools if you pause (a couple of seconds on the first gadget, longer after that), slip, or press **Hint**, and then a ring and a fingertip show the move. On the 3D bench the gadget turns back to its front by itself once it's put back together.
6. Each repair earns 1 to 3 stars (one off for Hint, one off for three or more slips) and **coins**: more for a first fix and for more stars, and a few for every replay. Nothing can break, fall off the bench, or fail.
7. After power-on you can **polish** the gadget (optional): wipe off fingerprints, pick a paint color, press on stickers. A before/after card follows, and the new look is saved. **Skip**, **Done** and **Back** all carry on at once.
8. The **Workshop** sells tools that unlock new repair types (the iron for solder joints, the suction cup for cracked fronts) and bench treats: lamps, plants, cutting mats, a mug, a radio, a sleepy cat, and string lights. They show up in the workshop behind the menus, and the mat and lamp also on the repair bench. Gadgets that need a tool you haven't bought say so on their card; replays always pay, so you can never get stuck.
9. **Shop & Settings** has Mute, a gentle shake toggle, a button to show the how-to card again, and three buttons marked **Coming soon** (Remove Ads, Device pack, Skin pack). They charge nothing. This version has no ads SDK, no billing SDK, and no real-money purchases.

Progress, stars, coins, tools, decorations and polish looks are saved with an atomic write (temp file, then rename).

## How to build

Install [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/) and the matching Android export templates. Open this folder as the project.

Headless tests:

```bash
godot --headless --path . -s res://tests/run_tests.gd
```

They validate every gadget file, play each repair through with the hints, throw thousands of random touches at every gadget to prove none can soft-lock, check reassembly order, the story text, the shop data and the coin economy, and then run a **scripted touch playthrough** that finishes all fifteen gadgets through the real repair screen with synthetic twists, drags, flicks and holds (plus the polish step).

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

The phone build is the **Android Slim** preset: release export, arm64-v8a only, native libraries stored compressed, and a CI-built Godot template (`ci/slim_scons_flags.txt`) with Vulkan, 3D physics, advanced GUI, and unused modules left out (3D rendering stays in for the 3D bench). The artifact name is **`cozy-bench-arm64-release-apk`**. That file is the one to sideload on a Galaxy S23 Ultra. The debug APK stays fat on purpose so the x86_64 emulator can install it.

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

The Android **Back** button steps back one screen: it closes the owner note or how-to card, leaves the polish step (keeping your changes), then leaves the bench, then returns to the title screen. Back on the title screen quits.

GitHub Actions (`.github/workflows/ci.yml`) runs on every push to `main`: Godot 4.7.2 via `barichello/godot-ci:4.7.2`, the headless tests, a debug APK uploaded as **`cozy-bench-debug-apk`**, the slim arm64 release APK, then an Android emulator install of the debug APK that looks for `COZY_BENCH_READY devices=15` and fails on `FATAL EXCEPTION`.

## How to add a device

Devices do not define their own steps. They only add data to `data/devices/`.

1. Copy an existing file. Set a unique `id`, `order`, `day` (1–6, at most three gadgets per day), `name`, a short `flavor`, and a `kind`: `handheld`, `headset`, `capture`, `mic`, `stick`, `gamepad`, `keypad` or `speaker`.
2. Pick `screws` from the eight spots in `data/layout.json` and `grime` from `g0`–`g2`. Set `screw_head` (`phillips` or `torx`) and optionally `screw_heads` to mix them. Add `clean_parts`: 2 to 6 pieces, each with `id`, `name`, `tool` (`sponge` for a `shell` or `panel`, `spray` for `glass` or a `lens`) and `clean` (the hex color under the grime).
3. Add one or two broken `parts` in `slot_a`/`slot_b` (add `"keyed": true` for a part that must be turned the right way), and optionally a `healthy` decoy in the other socket.
4. Optional layers: `face` (`{"id", "name", "style": "screen" | "buttons"}`, needs the suction cup), `battery` (`{"id", "name"}`), `ribbons` (`["r0"]` or `["r0", "r1"]`), `shield: true`, and `solder` (`["j0"]` or `["j0", "j1"]`, needs the iron). Solder also needs a `traces` block: `joints` (`{"a": [x, y], ...}`, every pair at least 72 px apart, each joint a 72 px target on the board) and `lines` (`[["a", "b"], ...]`, each one long enough to drag). An optional `sticker` uses `slot_sticker` only.
5. Write the `owner` story: `name`, `color`, a 1–3 line `note`, the `problem` in their words, a `thanks`, and a `scene` (`place`: room, bus, studio, cafe, porch or garden; `time`: day, dusk or night; `fx`: sparkles, rain, hearts, notes, stars or leaves). Keep it cozy: the validator rejects sad or scary words.
6. Run the tests. They check every hit area exists, is at least 72 px, and never hides another live target; play the repair through; fuzz it for soft-locks; and check the coin economy still pays for every tool in time.

To put a gadget on the **3D bench**, add a `model` block: `size` (`[width, height, depth]` in model units), `screws` (each screw's `face`: front, back, top, bottom, left or right, and `at`: `[u, v]` on that face as you see it when it's turned toward you), and `inside` (`[u, v]` on the board for each socket, the badge spot and each dust spot). For now the 3D bench handles screws, the back cover, dust, testing, part swaps, the badge and power; the validator (`scripts/bench3d.gd`) rejects other layers on a modeled gadget, screws off an edge or all on one side, and anything smaller than 72 px once its side is turned up. The tests then play it by touch, turning it with real drags.

The shared order and the gentle out-of-order notes are in `data/action_set.json`. Hit areas are in `data/layout.json`. Coins, prices, decorations, paint colors and sticker shapes are in `data/shop.json`.

To sell packs later, replace the `Billing` autoload (`scripts/placeholder_billing.gd`) with a Google Play Billing implementation that still exposes `list_products()` and `purchase(product_id)`. Leave the repair scene alone; it never calls the shop.
