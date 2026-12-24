# Urban Strike — District 01 (Godot 4.8)

A single-player third-person urban shooter and driving prototype. It was ported from the supplied Unity C# gameplay files to native Godot 4.8 GDScript because Unity C# components cannot run directly in Godot.

## Engine
- Godot Engine 4.8 stable
- GDScript
- Compatibility renderer for Web / OpenGL ES portability
- Physics-based VehicleBody3D with four VehicleWheel3D wheels
- Web export is configured as single-threaded for broad mobile browser support

## Setup after cloning
    bash build-inputs/fetch_character_assets.sh
The ambientCG surface maps are fetched by the build workflow (see ASSET-LICENSES.txt).

## Play
Play in a mobile browser in **landscape**:
- Left thumb: move (small push walks, full push jogs); SPRINT toggles running
- Drag elsewhere to look; dragging from FIRE aims while shooting
- FIRE (hold for automatic), RELOAD, JUMP, MELEE, CAR
- Parkour: running at a low block steps up; sprinting vaults and climbs by itself.
  JUMP vaults, climbs or catches a ledge depending on its height; sprinting beside a wall, JUMP runs along it
- Hanging: move sideways to shimmy, CLIMB to pull up, push away + CLIMB to eject, DROP to let go
- SLIDE: slide while running; standing at an edge, lower into a hang. Long drops end in a roll
- Zip line: JUMP at the upper post in the parkour yard (behind the start point)
- Hand to hand: tap MELEE to chain jab, cross, hook; hold for a knee, or an uppercut after a punch.
  BLOCK (tap just before a blow to parry), DODGE (the SLIDE button near a raider).
  MELEE on a parried, guard-broken or unaware raider is a takedown
- DRONE: fly the recon drone; SCAN tags raiders, UP / DOWN, RECALL
- HOLO MAP: 3D holographic map of the district and tracked raiders

Desktop: WASD, mouse look (click to capture), left click fire/scan, Shift sprint,
Ctrl walk, Space jump, C slide/drop/dodge, V block, R reload, Q melee, F car, G drone, E scan, M holo map.

## Performance
Phones start on LOW graphics (GFX button to switch): no real-time shadows, simpler
surfaces and reduced 3D resolution. Still scenery is batched by material at load.

## Tests
    godot --headless --fixed-fps 60 --path godot-project -s tests/test_gameplay.gd

## First district
- Market street, cross-street and warehouse access road
- Multi-storey retail and residential buildings, plus a two-storey walled Alimosho family compound with a Lagos-style shopfront
- Textured façades, brick, asphalt, concrete and glass
- Windows, balconies, shop signage, awnings and rooftop water tanks
- Utility poles, cables, streetlights, palm trees, kiosk, bus shelter and street furniture
- Sandbag positions, road barriers and supply crates
- Player operator, three raider AI enemies and a Warlord boss
- Simulated bullets with travel time and tracers; headshots do double damage
- Animated characters: walk, jog, sprint, aim, shoot, reload, hit, punch and death
- Raider AI: patrol, sight cone and hearing, baked navigation mesh, cover, bursts, search
- Recon drone with animated holographic HUD and a 3D tactical hologram
- Drivable coupe with suspension, wheel steering, acceleration, reverse, braking and crash damage

## Project structure
- project.godot — Godot project settings
- scenes/main.tscn — main scene
- scripts/main.gd — procedural district and setup
- scripts/player.gd — movement, health, firearm and camera
- scripts/character_visual.gd, aim_modifier.gd — animation, dressing, weapon
- scripts/projectile.gd, effects.gd — bullets, impacts, synthesised sounds
- scripts/drone.gd, drone_hud.gd, holo_map.gd, shaders/ — recon gear and holograms
- scripts/parkour.gd — obstacle sensing and parkour moves
- tools/build_parkour_library.gd — retargets the parkour clips onto the game rig
- scripts/batcher.gd, quality.gd — draw-call batching and graphics settings
- scripts/combat.gd — attack data and the close-combat state machine
- scripts/enemy.gd — raider and boss AI
- scripts/vehicle.gd — coupe handling and crash damage
- scripts/hud.gd — touch HUD and status displays
- scripts/touch_controls.gd — multitouch joystick and buttons
- tests/ — gameplay checks and screenshot capture
- assets/blender/ — two-storey Alimosho compound GLB and local Blender source scene
- assets/materials/ — ambientCG PBR surface maps
- build-inputs/build_alimosho_asset.py — reproducible Blender procedural asset builder used by GitHub Actions
- export_presets.cfg — Web export preset

## Scope / limitations
- The browser version is a prototype, not a complete commercial open world.
- Characters are a dressed mannequin rig, not bespoke scanned or sculpted people.
- Weapon carry uses pistol-stance clips; dedicated rifle clips remain future work.
- The car uses Godot's VehicleBody3D / VehicleWheel3D physics and is tuneable prototype handling, not a calibrated real-world tyre simulation.
- Collision damage reduces condition and eventually disables the vehicle; deformable panels, breakable glass and repairs remain future work.
- Photon multiplayer is intentionally not part of this first AI-only milestone.
- A native Android APK has not yet been exported; the playable browser build is the first publishing target.

## Credits
See ASSET-LICENSES.txt for the ambientCG CC0 texture credits.

## 3D asset workflow

The Alimosho compound is built from a reproducible Blender Python scene script at `../build-inputs/build_alimosho_asset.py`. It exports the game-ready `assets/blender/alimosho_courtyard_house_01.glb` and an editable `.blend` source file.

Tooling references used for the modelling pipeline:

- [Mesh Editor](https://github.com/peer2p/mesheditor) — parametric mesh blockout, architectural wall openings, mesh cleanup and PBR scene prototyping.
- [Blender MCP](https://github.com/ahujasid/mcp-for-blender) — live Blender scene automation and Python execution.
- [Blender Skills](https://github.com/EL4CTEO/blender-skills) — reusable modelling and production guidance.

Relevant Blender skill areas include core modelling, environment kits, PBR materials, character rigging, animation, game optimisation, retopology/UVs and game export. The final Alimosho GLB is assembled and exported in Blender with grouped material meshes, game-scale proportions, and mobile-oriented geometry budgets.
