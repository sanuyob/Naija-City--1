# Urban Strike — District 01 (Godot 4.8)

A single-player third-person urban shooter and driving prototype built with Godot 4.8. This update replaces the placeholder combat figures with rigged, stylised-realistic Nigerian characters and adds a more grounded Alimosho family-compound architecture set.

## Play the published game

**[PLAY URBAN STRIKE IN YOUR BROWSER](https://raw.githack.com/sanuyob/Naija-City--1/gh-pages/index.html)**

The GitHub Actions workflow exports the Godot project and publishes the Web build to the public `gh-pages` branch. Open it on Android Chrome in landscape orientation or on desktop.

## Visual update

- Alimosho-inspired one-storey family compounds: rendered block walls, hipped long-span roof, recessed veranda, security doors and burglar-proof windows.
- Perimeter block fence, sliding steel gate, interlocking pavers, storm drainage and a small asphalt approach.
- Nigerian residential details: overhead water tank, generator enclosure, AC compressors, prepaid meter, satellite dish, utility pole and overhead service cables.
- Original operator and raider character GLBs, created through MeshEditor and refined in Blender 5.3.
- 65-bone humanoid rigs with idle, walk, run, sprint, crouch, punch, kick, hit-reaction and jump animation clips.
- Operator field kit: olive uniform, boots, ballistic carrier, equipment pouches, radio, Nigerian flag sleeve patch and a carbine prop.
- Raider/Warlord colourway with a dusty field uniform and neck wrap.

## Combat update

- The FIRE control is hold-to-fire; each shot now produces a muzzle flash and visible tracer.
- Camera aim starts level. The hitscan ray tests physics targets, with a narrow reticle-aligned target fallback that still respects line of sight.
- Enemy health is reduced by shots and hit-confirm feedback appears on screen.
- Close combat uses alternating punch/kick animation clips and knockback.
- Raider AI closes distance, strafes and dodges, fires at range, then uses punch/kick attacks up close.
- Incoming hits trigger stagger and hit-reaction animation.
- Mobile HUD includes FIRE, MELEE, RELOAD, DRIVE, BRAKE and JUMP controls, plus a crosshair and hit marker.

## Controls

### Mobile
- Left joystick: move; when driving, steer and throttle/reverse.
- Drag the right side of the screen: aim/look.
- Hold FIRE: shoot.
- MELEE: punch/kick nearby enemies.
- RELOAD: reload magazine.
- DRIVE: enter or exit the coupe.
- BRAKE: brake while driving.
- JUMP: jump while on foot.

### Desktop
- WASD / arrows: move.
- Shift: sprint.
- Mouse: look/aim (click the game to capture the mouse).
- Left mouse button: fire.
- Q: melee.
- R: reload.
- F: enter/exit the coupe.
- Space: jump or brake when driving.
- Escape: release mouse capture.

## Engine and build

- Godot Engine 4.8 stable.
- GDScript gameplay and the Compatibility renderer for mobile/browser portability.
- Web export uses the single-threaded Godot Web template.
- Shared CC0 PBR texture maps are downloaded from ambientCG during CI.
- The Godot Web workflow installs the engine, imports resources, validates the scene, exports the build and publishes it to `gh-pages`.

## Project structure

- `project.godot` — engine and input settings.
- `scenes/main.tscn` — main scene.
- `scripts/main.gd` — district, compound placement and scene setup.
- `scripts/player.gd` — player controller, firearm, melee, health and camera.
- `scripts/enemy.gd` — animated raider and Warlord AI.
- `scripts/hud.gd` — mobile HUD and touch controls.
- `assets/models/` — Nigerian operator and raider GLBs.
- `assets/blender/` — Alimosho family-compound GLB.
- `assets/materials/` — shared PBR materials fetched during build.
- `export_presets.cfg` — Godot Web preset.

## Scope and limitations

This is a playable first-district prototype, not a finished commercial open world. AI uses lightweight pursuit and line-of-sight checks rather than a baked navigation mesh. Vehicle handling is still prototype-grade; deformation, breakable windows, repair interactions, multiplayer and a native Android APK remain future milestones.

## Asset credits

See `ASSET-LICENSES.txt`. PBR maps are from ambientCG under CC0 1.0. The Alimosho environment, operator and raider geometry/equipment are original assets produced for this project.
