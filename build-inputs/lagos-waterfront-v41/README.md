# Lagos Waterfront environment — Jutsu revision 41

This is the source archive for the Lagos Waterfront Skyline environment exported from 3D Jutsu project `593161ba-2b0e-41df-a32e-d9cc2ff9131f`, committed scene revision **41**.

## Contents

- 58 exterior building shells: 50 regular blocks and 8 hero towers.
- 57 production interior assemblies: the 29 original interiors plus the 28 interiors built into previously empty shells.
- One old mixed-use interior test collection is not counted as a production interior.
- Original exterior shell transforms and dimensions were preserved.
- The asset includes the surrounding city scene, not just the building meshes.

The archive is stored as 31 numbered binary parts under `parts/` to make GitHub transfer reliable. These parts are one gzip-compressed copy of the original GLB, not separate assets.

## Rebuild the GLB

From the repository root run:

```bash
python build-inputs/install_lagos_waterfront_v41.py
```

This reconstructs:

`godot-project/assets/environment/LagosWaterfront_v41.glb`

The installer verifies the original file size (**94,773,944 bytes**) and SHA-256:

`496aa4691bad62b32e2166eb745d70da3a65d2b7e864454ba3c9619e23aea824`

## Godot scene

After reconstruction, open:

`godot-project/scenes/lagos_waterfront_environment.tscn`

The scene is a separate importable environment scene. It has deliberately **not** been added to `scenes/boot.tscn` or `scripts/main.gd` yet, because the current game already creates a procedural district. Loading both at once would duplicate/overlap the world and risk breaking the existing player, combat, vehicle and HUD setup.

## Integration work still needed

This export is geometry and materials, not a finished Godot gameplay integration. In particular:

1. Inspect the imported scene and establish the correct world placement relative to the player spawn and current game world.
2. Build efficient Godot `StaticBody3D` collision proxies from the environment geometry; Blender custom properties and navigation marker empties must not be assumed to become Godot physics/navigation automatically.
3. Create or bake NavigationRegion3D data for walkable exterior and interior spaces.
4. Add entry/exit interactions and implement lift controllers before declaring every interior playable.
5. Profile mesh/material count, memory, load time and frame rate on the Android target. The full source GLB is about 90.4 MiB before Godot import/cache overhead.

Keep the current procedural district available until the new environment passes those integration checks.
