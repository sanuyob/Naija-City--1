# Claude handoff — Lagos Waterfront environment v41

## Starting point

- Repository: `sanuyob/Naija-City--1`
- Work branch: `feature/lagos-waterfront-environment-v41`
- Staging commit before this note: `1465d6565c09493ffa779795ef52847ae026108e`
- Engine: Godot 4.8
- Source scene: Higgsfield 3D Jutsu, project `593161ba-2b0e-41df-a32e-d9cc2ff9131f`, revision `41`
- Original GLB size: 94,773,944 bytes
- Original GLB SHA-256: `496aa4691bad62b32e2166eb745d70da3a65d2b7e864454ba3c9619e23aea824`

## Install the scene asset

From the repository root:

```bash
python build-inputs/install_lagos_waterfront_v41.py
```

The installer reconstructs the 31 compressed archive parts and verifies the exact original GLB size and SHA-256. It writes:

`godot-project/assets/environment/LagosWaterfront_v41.glb`

The generated GLB is intentionally gitignored; its compressed source parts and installer are committed.

Open this standalone import scene after installation:

`godot-project/scenes/lagos_waterfront_environment.tscn`

## What the source scene contains

- 58 exterior building meshes: 50 regular blocks and 8 hero towers.
- 57 production interior assemblies: 21 existing regular-block interiors, 8 hero-tower interiors and 28 newly-built regular-block interiors.
- There is also one earlier mixed-use test interior; it is not included in the 57 production count.
- The source includes the wider Lagos waterfront environment, streets and landscape, not just the building interiors.
- The 28 newly-created building interiors were placed within the existing missing shells, and the exterior shell transforms/dimensions were preserved.
- The original 29 interior assemblies received collision-role and walkability/navigation metadata in Blender. The new 28 interiors also have collision-role tags and floor route markers.

## Important integration cautions

1. **Do not immediately add this scene to the existing boot scene while leaving the procedural city active.** `godot-project/scripts/main.gd` currently calls `_build_district_ground()`, `_build_road_network()`, `_build_buildings()`, and other procedural district builders. First decide whether the Jutsu environment replaces that district, is streamed as a separate district, or is used only for specific blocks. Avoid overlapping two city environments.
2. Blender custom properties, empties and navigation markers are descriptive source metadata; they do **not** automatically become Godot physics bodies, navigation meshes, door interactions or lift scripts.
3. Create collision in Godot deliberately. Prefer simplified per-building static collision meshes/proxies where appropriate. Avoid one enormous concave body for the complete city. Keep floors and stairs walkable, walls/furniture/shafts blocking, and door apertures clear.
4. Create and bake NavigationRegion3D data for the corridors, rooms and stairs that should support NPC navigation. Validate that routes do not cut through walls/furniture.
5. Implement entry/exit interactions and lift controls as real gameplay systems. The source geometry contains entry markers, stairs, lift cores and landing geometry, but this does not mean animated doors/elevators are already implemented.
6. The existing player, camera, weapons, AI, car, drone, HUD and combat systems must remain intact. Preserve the current boot scene until a deliberate, tested scene swap/stream plan is ready.
7. The full source GLB is about 90.4 MiB before Godot import/cache overhead. Measure imported texture memory, mesh surfaces/material count, load time and frame rate on the Android target. Add LOD, occlusion/visibility ranges, batching and streaming as appropriate; do not lower the source art destructively.
8. Do not claim it is playable just because it imports. Run Godot 4.8 headless editor import, inspect the resulting scene, test player spawn/entry, collision, stairs, navigation and lift traversal, then profile on a real Android device.

## No-publish constraint

This work is intentionally on `feature/lagos-waterfront-environment-v41`. Do not merge it to `main`, do not push this environment to `gh-pages`, and do not manually dispatch the deployment workflow. The repository's Godot Web workflow is configured to trigger on pushes to `main`; this feature-branch staging is not a game release.

## Recommended next sequence

1. Run the installer and import the standalone GLB scene.
2. Inspect the scene hierarchy, origin, scale, building positions, materials and camera framing in Godot.
3. Compare those coordinates with the current procedural world and player spawn; decide replace-versus-stream.
4. Build collision and navigation per building/floor, then functional entry and lifts.
5. Integrate behind a feature flag or explicit scene switch; do not delete the current district during the first pass.
6. Run gameplay tests and Android performance profiling before any release.
