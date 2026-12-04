# Toaster v2 — take-apart asset (Cozy Bench, Godot 4)

Status: approved by Toa on Dec 3, 2026.

## Files
- source/toaster.blend — fixed and broken side by side (broken root at x = +0.5 m), baked-texture materials linked to ../textures/. Objects are `fixed_<piece>` / `broken_<piece>` so the names stay unique.
- export/toaster_fixed.glb, export/toaster_broken.glb — binary glTF, embedded PNG textures, root `toaster_fixed` / `toaster_broken`.
- textures/ — 1024x1024 PNG (see below)
- preview/toaster_preview.png — assembled, broken (left) and fixed (right), 3/4 view
- preview/toaster_exploded.png — broken version, all 14 pieces pulled apart

## Triangles per piece (same for both versions, checked by re-importing each .glb)
| node | tris |
|---|---|
| toaster_shell | 1,208 |
| toaster_base_plate | 976 |
| toaster_top_trim | 672 |
| toaster_knob | 380 |
| toaster_crumb_tray | 360 |
| toaster_button_panel | 276 |
| toaster_heating_element | 204 |
| toaster_bread_carriage | 180 |
| toaster_cord | 180 |
| toaster_lever | 120 |
| toaster_screw_s0 | 64 |
| toaster_screw_s1 | 64 |
| toaster_screw_s2 | 64 |
| toaster_screw_s3 | 64 |
| **total per version** | **4,812** |

## Node names (exact, same in both .glb)
Root empty `toaster_fixed` / `toaster_broken` (at 0,0,0), with 14 children:
`toaster_shell`, `toaster_base_plate`, `toaster_top_trim`, `toaster_crumb_tray`, `toaster_lever`, `toaster_knob`, `toaster_button_panel`, `toaster_heating_element`, `toaster_bread_carriage`, `toaster_cord`, `toaster_screw_s0`, `toaster_screw_s1`, `toaster_screw_s2`, `toaster_screw_s3`.
No cameras or lights.

## Scale / origin
- Meters, +Y up (glTF). Root at bottom centre (z = 0 at the feet).
- Every piece has rotation 0 and scale 1.
- Size (Blender axes): fixed 0.293 x 0.225 x 0.184 m, broken 0.287 x 0.225 x 0.184 m (x width incl. lever, y depth incl. cord and plug, z height).
- The outline is a little off-centre in X because of the lever and cord: fixed spans x -0.155 .. +0.138.

## Pivots (piece origins, in root space, Blender Z-up; in Godot, Y and Z swap with a sign flip)
| node | pivot (x, y, z) | meaning |
|---|---|---|
| toaster_shell | (0.0035, 0, 0.012) | bottom rim centre, where it sits on the base |
| toaster_base_plate | (0.0035, 0, 0) | bottom centre (= root) |
| toaster_top_trim | (0.004, 0, 0.1795) | centre under the slot frames |
| toaster_crumb_tray | (0.0035, 0.078, 0.0185) | back handle; slides out toward +Y |
| toaster_lever | (-0.121, 0.024, 0.1485) | inner end in the channel (rotate here) |
| toaster_knob | (-0.125, -0.008, 0.043) | shaft centre on the end face (rotate here) |
| toaster_button_panel | (-0.125, 0.040, 0.066) | centre of the 3 buttons on the end face |
| toaster_heating_element | (0.0035, 0, 0.0375) | bottom centre where it mounts on the base |
| toaster_bread_carriage | (-0.111, 0.024, 0.060) | arm that links to the lever |
| toaster_cord | (0.0485, 0.078, 0.0245) | strain relief, where it leaves the back of the base |
| toaster_screw_s0..s3 | s0 (-0.095, 0, 0.008), s1 (0.102, 0, 0.008), s2 (0.0035, -0.058, 0.008), s3 (0.0035, 0.058, 0.008) | screw head face (seen from below); unscrew downward |

## Textures (1024x1024 PNG), textures/
| file | bytes | notes |
|---|---|---|
| toaster_fixed_albedo.png | 183,166 | sRGB |
| toaster_fixed_normal.png | 433,017 | OpenGL/+Y |
| toaster_fixed_orm.png | 524,593 | R=AO, G=roughness, B=metallic |
| toaster_broken_albedo_dirty.png | 405,638 | sRGB, used in toaster_broken.glb |
| toaster_broken_albedo_clean.png | 193,154 | sRGB, same UVs as the dirty one, for the in-game cleaning swap |
| toaster_broken_normal.png | 442,066 | OpenGL/+Y |
| toaster_broken_orm.png | 757,256 | R=AO, G=roughness, B=metallic |
| **total** | **2,938,890 (2.94 MB)** | |

- Both versions share one UV layout, so the broken dirty/clean albedos fit the broken mesh.
- One material per .glb (`toaster_fixed_atlas` / `toaster_broken_atlas`), a plain Principled BSDF: albedo to Base Color, ORM G to Roughness, ORM B to Metallic, normal map to Normal.
- Occlusion (ORM R) is not wired into the glTF. Some of the AO is already painted into the albedo.

## Godot 4 (gl_compatibility / mobile)
- Import the .glb; the textures come in embedded. Check that the normal map is set to OpenGL/+Y.
- To clean in the game, swap the broken material's albedo from `toaster_broken_albedo_dirty` to `toaster_broken_albedo_clean`. The UVs match.
- Metallic: chrome parts are 1 in ORM B. If chrome looks too dark under gl_compatibility, raise the environment/ambient light rather than change the texture.
- Each piece is its own MeshInstance3D under the root, with its origin at the pivot above, so it can be removed, rotated or animated on its own.

## Game-schema mapping (barley_brick.json fields)
- `screws`: s0, s1, s2, s3 -> `toaster_screw_s0..s3`; `screw_head`: phillips (the cross is painted on each head).
- `clean_parts` (swap to the clean albedo): candidates are shell, base_plate, crumb_tray, top_trim.
- `grime` g0..g2: g0 scorch and crumbs around the slots (top), g1 burnt crumbs in the crumb tray, g2 crack/grime on the quilted long side.
- `parts` / `slots` (swappable): `toaster_lever` (broken: bent/drooping), `toaster_knob` (broken: loose/tilted), `toaster_cord`.

## Disassembly order
1. Flip it over and unscrew `toaster_screw_s0..s3` (underside of the base plate).
2. `toaster_base_plate` comes off downward.
3. `toaster_crumb_tray` slides out the back (+Y) by its handle.
4. `toaster_cord` pulls free from the back of the base trim.
5. `toaster_shell` lifts up off the base, uncovering the insides.
6. `toaster_top_trim` (slot frames) lifts off the top of the shell.
7. `toaster_lever` slides out of the end channel (linked to the bread carriage arm).
8. `toaster_bread_carriage` comes out once the lever is free.
9. `toaster_heating_element` lifts off the base.
10. `toaster_knob` and `toaster_button_panel` pull off the control end at any time.
