# URBAN STRIKE — District 01

A small third-person open-world shooter prototype. This first milestone is single-player with AI opponents; Photon multiplayer is intentionally not connected yet.

## Play the browser preview

Open the public browser build: **[Play URBAN STRIKE](https://htmlpreview.github.io/?https://github.com/sanuyob/Naija-City--1/blob/main/urban-strike-prototype/play3.html)**

The browser build is served as a raw HTML page through raw.githack.com. GitHub Pages could not be enabled by the connected GitHub integration because it lacks the repository Pages administration permission.

The browser build includes a small urban district, a player character, three raider bots, a Warlord boss, a rifle, a drivable coupe, vehicle steering/throttle/braking, and collision damage.

### Controls

| Action | Desktop | Touch |
|---|---|---|
| Move on foot | WASD / arrows | Left joystick |
| Aim camera | Mouse (click game first) | Drag right side |
| Shoot | Left mouse | FIRE |
| Reload | R | RELOAD |
| Enter / exit car | F near car | DRIVE |
| Drive / reverse | W / S | Joystick up/down |
| Steer | A / D | Joystick left/right |
| Brake | Space | BRAKE |

The demo uses a browser-based Three.js renderer. It runs as a public browser preview from the GitHub source. It is a lightweight visual/gameplay preview, not a Unity WebGL build.

## Unity source

[Download the Unity source ZIP](UnitySource.zip).

The Unity source lives in `UnityProject/Assets/UrbanStrike`. It contains:
- A procedural small-city scene builder.
- Third-person player movement and camera.
- Hitscan rifle, ammo, health and reload.
- Three pursuing enemy bots and a higher-health boss.
- A four-wheel vehicle using Unity WheelColliders, suspension and rear-wheel drive.
- Enter/exit vehicle interaction.
- Impact-speed-based vehicle damage and disabled-car state.
- Runtime mobile joystick, fire, reload, jump, drive and brake controls.

### Open and build in Unity

1. Install a Unity Editor version supported by your development machine.
2. Create a new **3D Core** project.
3. Copy `UnityProject/Assets/UrbanStrike` into the new project's `Assets` folder.
4. Wait for scripts to compile.
5. Select **Urban Strike → Build Small City Prototype** from the Unity menu.
6. Open `Assets/UrbanStrike/Scenes/UrbanStrike_SmallCity.unity` and press Play.
7. For Android, switch the Build Settings target to Android and build to a device.

### Unity controls

Desktop: WASD move; right mouse + mouse movement look; left mouse shoot; R reload; Left Shift sprint; F enter/exit vehicle; WASD drive/steer; Space brake.

Touch: left joystick; right-side drag to aim/orbit; FIRE, RELOAD, JUMP, DRIVE and BRAKE buttons.

## Current scope and known limitations

- The city is a greybox prototype, not a finished open world.
- Vehicle handling is a tunable WheelCollider prototype, not a calibrated real-world tyre/gearbox simulation.
- Crash damage affects vehicle condition and eventually disables driving; deformable panels, glass breakage and a repair interaction are future work.
- AI uses lightweight steering and line-of-sight logic; it does not use a baked NavMesh.
- No multiplayer, missions, persistent saves, account system or anti-cheat is included.
- The Unity C# source has not been compiled by a Unity Editor in this build environment. The browser preview has been rendered and its enter/drive interaction smoke-tested; build the Unity scene locally using the steps above.

## Project layout

- `index.html` — GitHub Pages playable preview.
- `Preview/index.html` — same browser preview source.
- `UnityProject/Assets/UrbanStrike/Scripts` — Unity runtime scripts.
- `UnityProject/Assets/UrbanStrike/Editor/PrototypeSceneBuilder.cs` — one-click scene generator.
- `README.md` — setup and gameplay notes.

