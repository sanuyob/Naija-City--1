# Naija City — Ara 3D Gen characters

These editable `.json` character recipes generate the four production GLBs used by `scripts/character_visual.gd`:

- **Mija** — player/operator: young Nigerian/African man, crop-taper fade, short beard, dark brown eyes, visible face, field-ready clothing.
- **Bala** — enemy: broad, middle-aged Nigerian/African man, buzz cut and full beard.
- **Tunde** — enemy: lean, younger Nigerian/African man, waves haircut and stubble.
- **Kola** — heavy enemy/boss: stocky, middle-aged Nigerian/African man, close-shaved hair and goatee.

## Rebuild

The main Godot web workflow pins Ara 3D Gen CLI `0.34.0`, then builds the recipes into `godot-project/assets/characters/ara/` before importing and exporting the game:

```sh
npx -y ara3d@0.34.0 export \
  --params godot-project/character-assets/ara/Mija.json \
  --params godot-project/character-assets/ara/Enemy_Bala.json \
  --params godot-project/character-assets/ara/Enemy_Tunde.json \
  --params godot-project/character-assets/ara/Enemy_Kola.json \
  --formats glb --detail low \
  --animations idle,locomotion,actions,combat,reactions,shooter \
  --out godot-project/assets/characters/ara
```

`low` is the phone-friendly mesh profile. Ara keeps the source images full-size at every mesh-detail level; these exports contain texture maps up to 2048×2048. The characters use a 65-bone Mixamo-compatible game rig, facial bones/blend shapes and a `WeaponR` attachment socket. Animation clips are wired through the existing `CharacterVisual` adapter; the project's own rifle remains attached to the socket.

Ara documents its generator as MIT-licensed; generated character assets use CC0 MakeHuman data and CMU motion-capture animations. See https://ara3dgen.com/docs/cli/ and https://ara3dgen.com/docs/rigging/.