# URBAN STRIKE — District 01

A small third-person shooter and driving prototype. This first milestone is single-player with AI opponents; Photon multiplayer is not connected yet.

## Play now — no installation or sign-in

**[OPEN URBAN STRIKE — PLAY IN YOUR BROWSER](https://raw.githack.com/sanuyob/Naija-City--1/main/urban-strike-prototype/play3.html)**

The browser game is served directly from this public GitHub source file by raw.githack. It does not depend on GitHub Pages, a Unity login, a remote monitor or a physical keyboard. The direct link has been opened and checked in a browser.

On an Android phone, open the link in Chrome. The touch controls appear automatically:
- Left joystick: walk, steer and accelerate/reverse.
- Drag the right side of the screen: rotate the camera.
- FIRE: shoot.
- RELOAD: refill the magazine.
- DRIVE / ENTER: get into or leave the coupe.
- BRAKE: slow the vehicle.

Desktop controls: WASD/arrows move or drive; mouse moves the camera; click fires; R reloads; F enters/exits the coupe; Space brakes.

## What's in this browser build

- A compact urban street with buildings, roadside props and street lighting.
- A third-person player and mobile touch controls.
- Three raiders and a Warlord boss with health bars and basic pursuit/attack behaviour.
- A drivable coupe with throttle, reverse, steering, braking, wheel spin and collision-speed damage.
- Vehicle condition that drops after hard impacts and disables the car when exhausted.

This is a lightweight browser gameplay preview made with Three.js. It is not a Unity WebGL build or an installable Android APK. Geometry, bot behaviour and vehicle physics are prototype-level rather than a finished AAA simulation.

## Unity source

[Download the Unity source ZIP](UnitySource.zip).

The Unity source lives in `UnityProject/Assets/UrbanStrike`. It contains:
- A procedural small-city scene builder.
- Third-person player movement and camera.
- Hitscan rifle, ammo, health and reload.
- Three pursuing enemy bots and a higher-health boss.
- A four-wheel vehicle using Unity WheelColliders, suspension and rear-wheel drive.
- Enter/exit vehicle interaction.
- Impact-speed-based vehicle damage and a disabled-car state.
- Runtime mobile joystick, fire, reload, jump, drive and brake controls.

The Unity source has not been built into a Unity player or APK in this environment. Unity's Editor requires account sign-in and licence activation; that step is separate from the browser game link above.

## Current scope and known limitations

- The city is a small prototype district, not a finished open world.
- Vehicle handling is a tunable prototype, not a calibrated real-world tyre or gearbox simulation.
- Crash damage affects vehicle condition; deformable panels, glass breakage and a repair interaction are future work.
- AI uses lightweight steering and line-of-sight logic; it does not use a baked NavMesh.
- No multiplayer, missions, persistent saves, account system or anti-cheat is included.

## Project layout

- `play3.html` — current browser-playable build.
- `index.html` — browser preview entry point.
- `UnityProject/Assets/UrbanStrike/Scripts` — Unity runtime scripts.
- `UnityProject/Assets/UrbanStrike/Editor/PrototypeSceneBuilder.cs` — original one-click scene generator.
- `README.md` — setup and gameplay notes.
