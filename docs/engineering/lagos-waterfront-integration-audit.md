# Lagos waterfront integration audit (Prompt 1)

Branch `feature/lagos-waterfront-environment-v41`. Godot 4.8 stable, Compatibility renderer. Measured on a Linux cloud machine with software rendering; **nothing here was run on a phone**.

## Summary

- The environment installs and verifies (94,773,944 bytes, SHA-256 `496aa469…a824`) and imports into Godot without errors.
- It is **art only**: no collision, no navigation, no doors or lifts in Godot.
- **Corrected 31 December 2026.** An earlier version of this audit said the player capsule could walk in through the front of 31 of the 57 buildings. That was wrong: the test stopped at an entry marker that lies outside the front wall of the blocks. Measured again, from 2.5 m in front of each door to 2 m inside, with plain triangle-mesh collision made from the art, **only 3 of 57 let the capsule through** (`HERO_Tower`, `HERO_Tower_001`, `HERO_Tower_004`).
- Interiors are not walkable as they stand. Doorways are covered by solid shopfront and door panels, the drawn stair flights intersect each other, the floor plates have no stairwell openings, and some parked cars and street scenery are drawn inside buildings.
- Drawing it all at once costs far more than the current phone target can be expected to handle. It needs streaming, merging and LOD before it goes into the game.
- The existing gameplay tests pass on this branch (392 of 392). The web export is unchanged in size, with the waterfront excluded. One existing test, the boss switching arts, depends on chance and failed one publish build on `main`; the rerun passed.

## 1. Existing game architecture

`scenes/boot.tscn` (loading screen) → `scenes/main.tscn` → `scripts/main.gd`, which builds the whole world in code and spawns the player, car, enemies, drone and HUD. Autoloads: `CameraRig`, `Grab`, `AimLock`, `HudSkin`, `Roadster`. Collision layers: world 1, player 2, enemy 4, car 8. Tests: `tests/test_gameplay.gd`. Publishing: `.github/workflows/godot-web.yml`, on pushes to `main` only. `main`'s camera and shooting work (d6ce8fc) is merged into this branch.

## 2. Existing environment architecture

The Alimosho district is procedural: `_build_district_ground`, `_build_road_network`, `_build_buildings`, `_spawn_alimosho_houses`, `_build_street_props`, `_build_combat_cover`, `_build_parkour_yard`, then a pre-baked navigation mesh (`assets/navigation/urban_district_navigation.tres`) and a first-frame batching pass (`batcher.gd`). Ground slab 132 × 136 m at y = 0, centred on the origin.

## 3. Waterfront asset inventory

1637 mesh instances (1514 unique meshes), 2926 surfaces, 2,132,696 triangles, 4 directional lights and 1 camera from the source file (to be removed or ignored in game). 3,915 source nodes, including 2,184 navigation/entry markers (empties). Imported scene cache: 50 MB.

| Group (by node name) | Triangles | Surfaces |
|---|---|---|
| Facade kit (balconies, awnings, shopfronts, details) | 696k | 751 |
| Vegetation | 492k | 577 |
| Interiors | 433k | 1,141 |
| Roads, bridge, viaduct, cables, other | 137k | 90 |
| Street pass | 118k | 47 |
| Sky and land | 100k | 32 |
| `LAGOS_` extras | 95k | 61 |
| Merged street props | 49k | 26 |
| Building shells | 12k | 132 |
| Parked cars, small props | 1k | 69 |

## 4. Building and interior counts

58 shells: 50 `BLD_Block*` and 8 `HERO_Tower*`. 57 production interiors (49 blocks and 8 towers). The first block, `BLD_Block`, carries the earlier mixed-use test interior and has no floor markers. This matches the handoff.

## 5. Building scales and orientations

Metres, at real scale. Imported meshes have their origins at (0,0,0) with world-space vertices, so positions come from bounds. Ground level under the buildings is **y = 3.0**. Blocks run in rows at z = 60, 15, −30, −75, −120, from x = −246 to 309. All front entrances face +Z (Blender −Y). Full extent including sea and sky is 2,200 × 2,200 m.

## 6. Material and texture inventory

129 materials, 17 images, all 256 or 512 px PNG: weathered concrete, soil, water, asphalt, pavers (normal/albedo/roughness), leaves and bark. Most other materials are flat colours. Texture memory is small; geometry and draw calls are the cost. Video memory with the scene loaded: 118 MB. The source uses glTF clearcoat, sheen, specular and IOR extensions, which should be checked against the Compatibility renderer.

## 7. Existing physics architecture

Jolt, gravity 18. Static boxes for the procedural district, mesh collision for the compound houses, `VehicleBody3D` car, travelling ray-tested bullets (`projectile.gd`), skeletal ragdolls (`ragdoll.gd`).

## 8. Existing player controller

`CharacterBody3D`, capsule radius 0.34 m and height 1.82 m, walk 1.7 / jog 4.4 / sprint 6.8 m/s, jump velocity 6.2, `floor_snap_length` 0.35. There is **no general stair step-up**: low blocks are handled by parkour. Stairs therefore need sloped collision.

## 9. Existing camera system

`camera_rig.gd` is the only writer of the camera: third person, first person and scope, with sphere sweeps against world collision. It needs waterfront collision to work indoors.

## 10. Existing parkour library

`parkour.gd` senses obstacles with rays and capsule checks: nine vaults, ledge grab/hang/shimmy, climbs, wall run, flips and rolls, and a zip line. It works on any world-layer collision, so the quality of the waterfront collision decides what is climbable.

## 11. Existing vehicles

`KORA_A9_GT.glb` (2.0 MB, 70k triangles, 16 materials, separate wheel and thruster nodes) is in `assets/vehicles/` and at the repository root. `vehicle.gd` (`UrbanCoupe`): suspension, steering, crash damage. `roadster.gd`: hop, hover, fans, chase view, wheel mounting. All stay as they are.

## 12. Existing NPC and enemy architecture

`enemy.gd` (`RaiderAI`): patrol, investigate, combat, search, dead; sight 30 m with a 65° half-angle, hearing, cover points, squad attack turns; the boss changes fighting art. There are **no civilians**.

## 13. Existing Ara character pipeline

Four recipes in `character-assets/ara/`, exported with `ara3d@0.34.0` (`--detail low`) by the workflow, slimmed by `build-inputs/optimize_ara.py`, adapted by `character_visual.gd`. 65-bone Mixamo-compatible rig, `WeaponR` socket.

## 14. Integration risks

1. **Overlap.** The waterfront covers the Alimosho district's coordinates. They must not be loaded together.
2. **Phone performance.** Overview shot: 2,912 draw calls and 1.31M triangles; at street level 820–1,210 draw calls and about 1.1–1.2M triangles. These are engine counts from a desktop OpenGL run, not phone frame rates.
3. **Download size.** The GLB is git-ignored and would add tens of MB to the web build. It is now excluded from the web export (`export_presets.cfg`) until integration, and the workflow does not run the installer.
4. **Entrances.** 54 of the 57 buildings are blocked on a straight path through the front door. The art needs openings cut in it and door meshes of their own.
5. **Stairs and lifts.** Risers are vertical (about 0.13–0.2 m). Block stair landing markers had 1.4–1.55 m headroom where probed. Tower corridor markers sit inside the lift/stair core mesh. Each needs checking and likely authored collision, or changes to the geometry.
6. **Merged meshes.** Stairs, furniture and partitions are one mesh per building, so doors and breakables cannot be separated without splitting them.
7. **Markers are not navigation.** Navigation meshes must be baked per floor from the collision.
8. **Licences.** The environment is from a Higgsfield 3D Jutsu project; its terms for use in your game should be confirmed by you.
9. **Tooling.** The "Front entrance walk-in" column below measured only up to the entry marker, which for blocks is outside the front wall. Do not rely on it.

## 15. Recommended implementation sequence

**Architecture.** Keep `main.tscn` (Alimosho) untouched and make the waterfront its own district scene. Travel between them through a road gate with a loading screen, carrying player health, ammo and vehicle in an autoload. Inside the waterfront, split the world into street cells that load by distance, and load each interior on entry and unload it after leaving (the source metadata already asks for this).

1. Build step: split the GLB into per-building and per-cell scenes; drop source lights and camera; merge repeated facade pieces and vegetation into MultiMeshes; add visibility ranges.
2. Ground, road and exterior collision from simple boxes; spawn, camera, car and parkour on the streets.
3. District gate and loading screen, behind a switch, with tests.
4. One block and one tower made fully playable (door, stair ramps, lift, navigation) and tested.
5. Apply to the remaining buildings with a per-building checklist.
6. Then prompts 3–6, profiling on a real Android phone at each stage.

## Per-building measurements

Made by `tools/audit_waterfront.gd` (re-run: `godot --headless --path . -s tools/audit_waterfront.gd -- out.json`). Screenshots: `docs/validation/lagos-waterfront-v41/`.

| Building | Size W×H×D (m) | Centre x, z | Floor markers | Path to entry marker (not an entrance test, see above) | Distinct floor heights |
|---|---|---|---|---|---|
| BLD_Block (old test interior) | 29.3×28.2×27.3 | -246, 60 | 0 | blocked: NG_Shopfront | 0 |
| BLD_Block_001 | 24.4×20.3×26.3 | -186, 60 | 18 | blocked: NG_Shopfront_001 | 6 |
| BLD_Block_002 | 23.5×17.3×20.2 | -126, 60 | 15 | blocked: LAGOS_security_v, LAGOS_security_h | 5 |
| BLD_Block_003 | 25.5×16.0×24.5 | -66, 60 | 15 | clear | 6 |
| BLD_Block_004 | 23.9×12.7×25.0 | -6, 60 | 9 | blocked: NG_Shopfront_004 | 3 |
| BLD_Block_005 | 24.1×20.6×26.4 | 54, 60 | 18 | blocked: NG_Shopfront_005 | 6 |
| BLD_Block_006 | 26.6×23.6×21.1 | 114, 60 | 21 | blocked: LAGOS_security_h, LAGOS_security_v | 7 |
| BLD_Block_007 | 26.3×27.9×20.7 | 174, 60 | 24 | clear | 8 |
| BLD_Block_008 | 31.0×23.0×25.4 | 234, 60 | 18 | blocked: NG_Shopfront_008 | 6 |
| BLD_Block_009 | 33.4×10.3×28.3 | 294, 60 | 6 | blocked: DETAIL_front_sills | 2 |
| BLD_Block_010 | 30.0×24.0×28.1 | -246, 15 | 21 | blocked: NG_Shopfront_010 | 7 |
| BLD_Block_011 | 35.4×24.7×23.4 | -186, 15 | 21 | blocked: LAGOS_security_v, LAGOS_security_h | 7 |
| BLD_Block_012 | 25.3×28.2×25.0 | -126, 15 | 24 | blocked: LAGOS_security_h, LAGOS_security_v | 8 |
| BLD_Block_013 | 22.8×15.2×20.6 | -66, 15 | 15 | clear | 5 |
| BLD_Block_014 | 25.5×16.6×22.8 | -6, 15 | 12 | blocked: LAGOS_security_v, LAGOS_security_h | 4 |
| BLD_Block_015 | 26.6×21.0×28.2 | 54, 15 | 18 | blocked: NG_Shopfront_015 | 6 |
| BLD_Block_016 | 26.7×28.8×20.5 | 114, 15 | 24 | blocked: LAGOS_security_v, LAGOS_security_h | 8 |
| BLD_Block_017 | 28.5×22.0×22.5 | 174, 15 | 21 | clear | 7 |
| BLD_Block_018 | 26.3×28.7×20.7 | 234, 15 | 24 | blocked: LAGOS_security_v, LAGOS_security_h | 8 |
| BLD_Block_019 | 22.3×23.0×25.1 | 294, 15 | 18 | blocked: NG_Shopfront_019 | 6 |
| BLD_Block_020 | 28.8×28.6×28.6 | -246, -30 | 24 | clear | 8 |
| BLD_Block_021 | 24.6×28.3×29.0 | -186, -30 | 24 | blocked: DETAIL_front_sills, NG_Shopfront_021 | 8 |
| BLD_Block_022 | 34.7×28.5×20.5 | -126, -30 | 24 | blocked: LAGOS_security_v, LAGOS_security_h | 8 |
| BLD_Block_023 | 33.3×25.4×28.3 | -66, -30 | 24 | clear | 8 |
| BLD_Block_024 | 24.3×23.1×23.8 | -6, -30 | 18 | blocked: LAGOS_security_h, LAGOS_security_v | 6 |
| BLD_Block_025 | 33.7×17.7×25.9 | 54, -30 | 18 | clear | 6 |
| BLD_Block_026 | 29.6×28.6×24.9 | 114, -30 | 24 | blocked: LAGOS_security_v, LAGOS_security_h | 8 |
| BLD_Block_027 | 29.5×13.1×22.4 | 174, -30 | 8 | clear | 4 |
| BLD_Block_028 | 22.7×21.1×28.0 | 234, -30 | 18 | blocked: NG_Shopfront_028 | 6 |
| BLD_Block_029 | 25.1×21.9×23.7 | 294, -30 | 21 | clear | 7 |
| BLD_Block_030 | 35.5×14.4×26.8 | -246, -75 | 12 | blocked: NG_Shopfront_030 | 4 |
| BLD_Block_031 | 33.5×21.4×28.7 | -186, -75 | 21 | clear | 7 |
| BLD_Block_032 | 22.8×28.3×27.5 | -126, -75 | 24 | clear | 8 |
| BLD_Block_033 | 35.0×21.6×25.0 | -66, -75 | 21 | clear | 7 |
| BLD_Block_034 | 24.4×14.0×28.8 | -6, -75 | 8 | clear | 4 |
| BLD_Block_035 | 27.0×19.9×25.3 | 54, -75 | 18 | clear | 6 |
| BLD_Block_036 | 24.7×23.4×25.2 | 114, -75 | 21 | clear | 7 |
| BLD_Block_037 | 28.3×19.6×24.0 | 174, -75 | 18 | clear | 6 |
| BLD_Block_038 | 28.3×13.5×22.6 | 234, -75 | 8 | clear | 4 |
| BLD_Block_039 | 33.6×24.3×24.2 | 309, -75 | 24 | clear | 8 |
| BLD_Block_040 | 22.7×22.7×20.9 | -246, -120 | 21 | clear | 7 |
| BLD_Block_041 | 22.4×27.2×24.2 | -186, -120 | 24 | clear | 8 |
| BLD_Block_042 | 35.9×27.3×20.9 | -126, -120 | 24 | clear | 8 |
| BLD_Block_043 | 28.4×27.6×27.4 | -66, -120 | 24 | blocked: OPT_P3_MAT_P3_Lagos_Pavement_Concrete | 8 |
| BLD_Block_044 | 33.9×18.1×27.1 | -6, -120 | 18 | blocked: OPT_P3_MAT_P3_Lagos_Pavement_Concrete | 6 |
| BLD_Block_045 | 32.3×28.5×20.5 | 54, -120 | 24 | clear | 8 |
| BLD_Block_046 | 25.8×20.3×23.1 | 114, -120 | 18 | clear | 6 |
| BLD_Block_047 | 27.7×24.3×20.1 | 174, -120 | 24 | clear | 8 |
| BLD_Block_048 | 23.1×25.1×26.7 | 234, -120 | 24 | clear | 8 |
| BLD_Block_049 | 26.6×12.4×21.1 | 294, -120 | 8 | clear | 4 |
| HERO_Tower | 25.9×55.0×24.4 | -215, -30 | 68 | clear | 17 |
| HERO_Tower_001 | 26.8×75.0×24.8 | -153, -75 | 92 | clear | 23 |
| HERO_Tower_002 | 23.6×62.0×22.7 | -96, -30 | 76 | blocked: HERO_Tower_002 | 19 |
| HERO_Tower_003 | 26.9×83.0×25.8 | -33, -75 | 100 | clear | 26 |
| HERO_Tower_004 | 27.3×67.0×24.8 | 22, -30 | 80 | clear | 20 |
| HERO_Tower_005 | 25.9×60.0×23.9 | 143, -75 | 72 | clear | 18 |
| HERO_Tower_006 | 26.3×72.0×25.7 | 205, -18 | 88 | blocked: ARCH_tower_ribs, LAGOS_hero_frame | 22 |
| HERO_Tower_007 | 27.1×53.0×24.8 | 275, -75 | 64 | blocked: ARCH_tower_ribs | 17 |
