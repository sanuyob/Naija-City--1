#!/usr/bin/env bash
# Downloads the CC0 character rig and animation clips (Quaternius, Universal
# Animation Library) at a pinned revision and verifies them before use.
# Run once after cloning:  bash build-inputs/fetch_character_assets.sh
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
DEST="$ROOT/godot-project/assets/characters"
BASE="https://raw.githubusercontent.com/J-Ponzo/gltf-universal-animation-library/e24c23cf2a1323488a3faa226ea7ea21f644b73e"
mkdir -p "$DEST"
curl -fsSL --retry 3 "$BASE/glTF/AnimationLibrary_Godot_Standard.gltf" -o "$DEST/AnimationLibrary_Godot_Standard.gltf"
curl -fsSL --retry 3 "$BASE/glTF/AnimationLibrary_Godot_Standard.bin" -o "$DEST/AnimationLibrary_Godot_Standard.bin"
curl -fsSL --retry 3 "$BASE/LICENSE" -o "$DEST/QUATERNIUS-CC0-LICENSE.txt"
(cd "$DEST" && sha256sum -c - <<'SUMS'
0ff075c7ad6855c5c2c37a171592ee8f0d6ab2f58259e2be77a9b63dd8027765  AnimationLibrary_Godot_Standard.gltf
6e65377d81558333c4093dbb144a48fd19019343d82b1a3a7992a98ec0e0543c  AnimationLibrary_Godot_Standard.bin
SUMS
)
