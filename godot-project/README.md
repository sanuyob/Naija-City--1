# Urban Strike — District 01 (Godot 4.8)

A single-player third-person urban shooter and driving prototype. It was ported from the supplied Unity C# gameplay files to native Godot 4.8 GDScript because Unity C# components cannot run directly in Godot.

## Engine
- Godot Engine 4.8 stable
- GDScript
- Compatibility renderer for Web / OpenGL ES portability
- Physics-based VehicleBody3D with four VehicleWheel3D wheels
- Web export is configured as single-threaded for broad mobile browser support

## Play
The public browser build is intended to be played on Android Chrome using on-screen touch controls:
- Left virtual joystick to move or steer/throttle
- Drag the right side of the screen to look
- FIRE, RELOAD, DRIVE, BRAKE and JUMP buttons

Desktop:
- WASD / arrow keys to move or drive
- Mouse to look; click to capture mouse
- Left click to fire
- R to reload
- F to enter / exit the coupe
- Space to jump or brake

## First district
- Market street, cross-street and warehouse access road
- Multi-storey retail and residential buildings, plus a two-storey walled Alimosho family compound with a Lagos-style shopfront
- Textured façades, brick, asphalt, concrete and glass
- Windows, balconies, shop signage, awnings and rooftop water tanks
- Utility poles, cables, streetlights, palm trees, kiosk, bus shelter and street furniture
- Sandbag positions, road barriers and supply crates
- Player operator, three raider AI enemies and a Warlord boss
- Fire-on-tap queueing, camera recoil, muzzle/impact feedback, a three-hit punch/punch/kick combo and line-of-sight target acquisition
- Raider flanking, lateral dodges, readable melee wind-ups, short burst volleys and an enrage phase for the Warlord
- Drivable coupe with suspension, wheel steering, acceleration, reverse, braking and crash damage

## Project structure
- project.godot — Godot project settings
- scenes/main.tscn — main scene
- scripts/main.gd — procedural district and setup
- scripts/player.gd — player controller, health, firearm and camera
- scripts/enemy.gd — raider and boss AI
- scripts/vehicle.gd — coupe handling and crash damage
- scripts/hud.gd — touch HUD and status displays
- scripts/virtual_joystick.gd — on-screen analogue joystick
- assets/blender/ — two-storey Alimosho compound GLB and local Blender source scene
- assets/materials/ — ambientCG PBR surface maps
- build-inputs/build_alimosho_asset.py — reproducible Blender procedural asset builder used by GitHub Actions
- export_presets.cfg — Web export preset

## Scope / limitations
- The browser version is a prototype, not a complete commercial open world.
- AI uses lightweight pursuit and raycast line-of-sight rather than a baked navigation mesh.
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

## Combat iteration

The current combat pass adds queued touch-fire taps, camera recoil, muzzle/impact feedback, a three-step punch/punch/kick player combo, wider line-of-sight-limited aim acquisition, raider flanking and dodge decisions, burst volleys, telegraphed melee attacks, and an enrage phase for the Warlord. These are prototype combat systems and have not been benchmarked against GTA VI or Watch Dogs.
