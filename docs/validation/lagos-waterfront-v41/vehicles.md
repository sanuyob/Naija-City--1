# Vehicle, aircraft and watercraft record (Prompt 4)

## Where the models come from
All 50 models are **generated for this project** by `build-inputs/build_vehicles.py` (Blender 4.0).
No third-party model, texture or logo is used, so there is no download page, licence fee or attribution
requirement. They are flat-colour low-polygon models: no texture maps, and not photo-real.

## Per asset
Imported location: `godot-project/assets/vehicles/<folder>/<model>.glb`. Size is length x width x height in metres.

| Model | Folder | Class | Triangles | Materials | Size (m) | GLB |
|---|---|---|---|---|---|---|
|sedan|land|car|2692|8|4.7 × 2.2 × 1.5|140 KB|
|hatchback|land|car|2692|8|4.0 × 2.1 × 1.5|140 KB|
|suv|land|car|2692|8|4.8 × 2.3 × 1.8|140 KB|
|luxury_suv|land|car|2692|8|5.1 × 2.4 × 1.9|140 KB|
|sports_car|land|car|2692|8|4.6 × 2.4 × 1.2|140 KB|
|luxury_saloon|land|car|2692|8|5.3 × 2.3 × 1.5|140 KB|
|family_mpv|land|car|2692|8|5.0 × 2.3 × 1.8|140 KB|
|pickup|land|car|2804|8|5.4 × 2.4 × 1.9|146 KB|
|lagos_taxi|land|car|2776|9|4.6 × 2.2 × 1.7|145 KB|
|ride_hail_taxi|land|car|2720|9|4.7 × 2.2 × 1.7|142 KB|
|police_patrol|land|car|2832|11|4.9 × 2.3 × 1.8|149 KB|
|frsc_patrol|land|car|2832|11|4.8 × 2.3 × 2.0|149 KB|
|security_pickup|land|car|2944|11|5.4 × 2.4 × 2.1|154 KB|
|road_maintenance|land|car|2944|11|5.4 × 2.4 × 2.1|154 KB|
|danfo|land|bus|2672|12|4.8 × 2.3 × 2.6|143 KB|
|minibus|land|bus|2592|9|5.4 × 2.4 × 2.5|138 KB|
|passenger_van|land|bus|2452|7|5.1 × 2.4 × 2.2|129 KB|
|brt_bus|land|bus|2716|10|12.1 × 3.0 × 3.5|150 KB|
|intercity_bus|land|bus|2660|9|11.6 × 3.0 × 3.5|146 KB|
|ambulance|land|bus|2732|10|5.5 × 2.5 × 2.8|143 KB|
|military_transport|land|bus|2452|8|6.7 × 2.9 × 2.9|130 KB|
|keke_napep|land|keke|1838|9|2.8 × 1.4 × 1.9|95 KB|
|okada|land|bike|1188|8|2.1 × 0.9 × 1.2|64 KB|
|delivery_bike|land|bike|1216|9|2.1 × 0.9 × 1.3|65 KB|
|flatbed_truck|land|truck|2534|10|7.8 × 3.0 × 3.0|129 KB|
|box_truck|land|truck|2310|10|7.6 × 3.0 × 3.3|118 KB|
|tanker|land|truck|3466|9|9.7 × 3.0 × 3.3|168 KB|
|articulated_lorry|land|truck|4494|10|13.7 × 3.0 × 3.7|215 KB|
|refuse_truck|land|truck|3266|10|8.3 × 3.0 × 3.2|161 KB|
|tow_truck|land|truck|2290|9|7.6 × 3.0 × 3.1|118 KB|
|tipper_truck|land|truck|3042|10|7.6 × 3.0 × 3.0|150 KB|
|fire_engine|land|truck|3462|10|8.9 × 3.0 × 3.1|172 KB|
|crane|land|truck|3230|9|10.8 × 3.0 × 4.1|160 KB|
|excavator|land|tracked|2020|8|7.1 × 2.6 × 4.2|99 KB|
|bulldozer|land|tracked|1944|8|5.2 × 3.4 × 3.1|94 KB|
|speedboat|water|boat|294|6|6.8 × 2.4 × 1.6|19 KB|
|fishing_boat|water|boat|292|6|8.4 × 1.8 × 1.1|18 KB|
|small_cargo_boat|water|boat|492|8|10.0 × 3.3 × 2.8|30 KB|
|patrol_boat|water|boat|660|8|12.4 × 3.5 × 4.5|40 KB|
|harbour_tug|water|boat|1524|6|11.0 × 4.6 × 5.2|75 KB|
|passenger_ferry|water|boat|1544|6|18.0 × 5.8 × 5.6|82 KB|
|passenger_vessel|water|ship|2228|7|32.0 × 8.7 × 10.7|116 KB|
|helicopter|air|heli|804|7|11.8 × 10.0 × 3.6|48 KB|
|police_helicopter|air|heli|804|7|12.4 × 10.5 × 3.8|48 KB|
|propeller_plane|air|plane|1708|8|8.5 × 11.1 × 3.4|94 KB|
|training_plane|air|plane|1652|9|7.5 × 9.9 × 3.1|91 KB|
|private_jet|air|plane|2044|9|16.2 × 14.1 × 4.6|111 KB|
|airliner|air|scenery|2828|8|34.3 × 32.1 × 9.5|157 KB|
|cargo_plane|air|scenery|2116|8|30.3 × 34.1 × 10.9|111 KB|
|military_transport_plane|air|scenery|2100|8|26.3 × 33.1 × 9.8|114 KB|

## What can be driven
- Road: all 35, with wheels, steering, class-specific mass, grip and damage.
- Water: speedboat, fishing boat, patrol boat, cargo boat, harbour tug, passenger ferry. The passenger vessel is scenery.
- Air: 2 helicopters and 3 small planes (propeller, trainer, private jet) fly.
  **Airliner, cargo plane and military transport are static scenery.** There is no distant air traffic.

## Level of detail
A far vehicle is one merged mesh with a draw distance; within 30 m it swaps to separate parts that move and break.
Godot's import LODs apply on top. There are no hand-built LOD meshes.

## Marketplace candidates (not downloaded, not used)
The build machine cannot sign in to or download from these sites. Licences marked "unverified" were not opened and checked;
check them before using anything.

| Candidate | Page | Licence |
|---|---|---|
| Kenney Car Kit | https://www.kenney.nl/assets/car-kit | CC0 (stated on page) |
| Kenney Watercraft Kit | https://www.kenney.nl/assets/watercraft-kit | CC0 (stated on page) |
| Danfo bus (low poly) | https://cgtrader.com/3d-models/vehicle/bus/danfo-bus-lp | unverified, may be paid |
| Yellow Danfo bus | https://www.cgtrader.com/3d-models/vehicle/bus/yellow-bus-danfo-bus | unverified, may be paid |
| Keke Napep tricycle | https://www.cgtrader.com/3d-models/vehicle/other/auto-rickshaw-bajaj-tricycle-keke-napep | unverified, may be paid |

## Testing
Desktop, headless: `tests/test_fleet.gd` (enter, drive, steer, stop, exit, float, fly, damage) and `tests/test_traffic.gd`.
**Not tested on a phone or any real device.**
