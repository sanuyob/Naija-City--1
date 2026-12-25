# KORA A9 GT vehicle model

The game automatically loads `KORA_A9_GT.glb` from this folder when the model is present.

Place the supplied KORA Roadster/GT GLB at:

`godot-project/assets/vehicles/KORA_A9_GT.glb`

The runtime keeps the existing `UrbanCoupe` VehicleBody3D and its suspension/physics. It reads the four named tire meshes (`TIRE_FL_MESH`, `TIRE_FR_MESH`, `TIRE_RL_MESH`, `TIRE_RR_MESH`) and binds the named ion-thruster mesh groups for emissive effects. If the GLB is not present, a procedural fallback is used so the game remains playable.
