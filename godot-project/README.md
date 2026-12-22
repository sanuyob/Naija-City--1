# Urban Strike — District 01 (Godot 4.8)

A single-player third-person urban shooter and driving prototype. The original Unity gameplay and scene concepts have been ported to native Godot 4.8 GDScript.

## Play the published Godot build

**[OPEN URBAN STRIKE — PLAY IN YOUR BROWSER](https://raw.githack.com/sanuyob/Naija-City--1/gh-pages/index.html)**

This is the Godot 4.8 Web export from the public `gh-pages` branch. It has been opened in Chrome and the 3D district rendered successfully. On Android Chrome, open the link in landscape orientation. No Box monitor, keyboard, Unity account or installation is needed.

### Touch controls
- Left virtual joystick: move on foot; steer and throttle/reverse when driving.
- Drag the right side of the screen: look around.
- FIRE: shoot.
- RELOAD: refill the magazine.
- DRIVE: enter or exit the coupe.
- BRAKE: slow the coupe.
- JUMP: jump while on foot.

### Desktop controls
WASD / arrow keys to move or drive; mouse to look (click the game to capture mouse); left-click to fire; R to reload; F to enter or exit the coupe; Space to jump or brake.

## Engine and rendering
- Godot Engine 4.8 stable
- Native GDScript gameplay implementation
- Compatibility renderer for Web / mobile browser portability
- Single-threaded Web export for broader browser compatibility
- PBR materials from ambientCG, licensed CC0 1.0

## District 01
- Market street, cross-street and warehouse access road.
- Multi-storey retail and residential buildings.
- Textured façades, brick, asphalt, concrete and glass.
- Windows, balconies, shop signage, awnings and rooftop water tanks.
- Utility poles, overhead cables, streetlights, palm trees, kiosk, bus shelter and street furniture.
- Sandbag positions, road barriers and supply crates.
- Third-person tactical operator, three raider AI enemies and a Warlord boss.
- Drivable coupe with four wheel colliders, suspension, steering, acceleration, reverse, braking and collision damage.

## Project structure
- `project.godot` — Godot project settings.
- `scenes/main.tscn` — main scene.
- `scripts/main.gd` — procedural district and scene setup.
- `scripts/player.gd` — player controller, health, firearm and camera.
- `scripts/enemy.gd` — raider and boss AI.
- `scripts/vehicle.gd` — coupe physics and crash damage.
- `scripts/hud.gd` — mobile HUD and touch controls.
- `scripts/virtual_joystick.gd` — analogue touch joystick.
- `assets/materials/` — ambientCG PBR surface maps (downloaded by the build workflow).
- `export_presets.cfg` — Godot Web export preset.

## Scope and limitations
- This is a playable first district prototype, not a finished commercial open world.
- AI uses lightweight pursuit and line-of-sight checks rather than a baked navigation mesh.
- Vehicle handling uses Godot's VehicleBody3D / VehicleWheel3D simulation. It is prototype handling, not a calibrated real-world tyre simulation.
- Collision damage lowers vehicle condition and can disable it. Deformable body panels, breakable glass and repair interactions remain future work.
- Photon multiplayer is intentionally not connected in this first AI-only milestone.
- The public release is a browser build. A native Android APK has not yet been exported.

## Build and publish
The GitHub Actions workflow `.github/workflows/godot-web.yml` installs Godot 4.8, fetches the CC0 textures, validates the project, exports the Web build and publishes the export to the `gh-pages` branch.

## Credits
See `ASSET-LICENSES.txt` for ambientCG CC0 texture credits.
