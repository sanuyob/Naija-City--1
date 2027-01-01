# Lagos waterfront playability (Prompt 2)

Branch `feature/lagos-waterfront-environment-v41`, Godot 4.8 stable. Run on a Linux cloud machine, headless, **not on a phone**.

## What is in

- The waterfront is its own district, reached through a road gate at the south end of Alimosho's main road, on foot or by car. Health and ammunition come along. Alimosho is otherwise unchanged.
- Collision built from the art, with doorways cut, stairwells opened, sliding doors, generated switchback stairs, working lifts with call, floor and go buttons, and floor readouts.
- Navigation meshes for every building and the streets, with a doorway link that is on only while the door is open.
- Buildings are built around the player and dropped behind them.

## Changes to the art

Made at build time by `tools/build_waterfront.gd`; the GLB is not edited. The art's block stairs could not be climbed (flights intersect, no openings in floors), so they are hidden and replaced. Parked cars, a shop, street scenery, furniture and beams that were drawn inside doorways, lift fronts, stairwells or lobbies are cut away or removed.

## Size and drawing cost

The game ships `data/waterfront/art.res` (7.3 MB) in place of the 95 MB GLB: boxes stored as a corner and size, bevels squared off, half the leaves (each larger), corners packed, pictures capped at 512 px, plain colours merged. The web package is 57 MB against 48 MB without the district, and loads in headless Chromium without errors. At five street spots on the phone (LOW) setting: 544–629 draw calls and about 0.57 million triangles. The audit measured the untreated art at 820–1,210 and 1.1–1.2 million, under different settings, so treat the comparison as rough.

## Results: all 57 buildings

`tests/test_waterfront.gd -- all`: 444 checks passed, 0 failed. The real player walks and taps the on-screen USE and lift buttons. Navigation is checked as a route query to every floor, and walked from the street to the foot of the stairs; no NPC has walked it, since there are none in the district yet.

| Building | Shut door stops | Walks in | Walks out | Door to stairs | Flights climbed | Lifts | Floors with a route |
|---|---|---|---|---|---|---|---|
| BLD_Block_001 | yes | yes | yes | yes | 5/5 | none | 6/6 |
| BLD_Block_002 | yes | yes | yes | yes | 4/4 | none | 5/5 |
| BLD_Block_003 | yes | yes | yes | yes | 4/4 | 1 of 1 | 5/5 |
| BLD_Block_004 | yes | yes | yes | yes | 2/2 | none | 3/3 |
| BLD_Block_005 | yes | yes | yes | yes | 5/5 | none | 6/6 |
| BLD_Block_006 | yes | yes | yes | yes | 6/6 | none | 7/7 |
| BLD_Block_007 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_008 | yes | yes | yes | yes | 5/5 | none | 6/6 |
| BLD_Block_009 | yes | yes | yes | yes | 1/1 | none | 2/2 |
| BLD_Block_010 | yes | yes | yes | yes | 6/6 | none | 7/7 |
| BLD_Block_011 | yes | yes | yes | yes | 6/6 | none | 7/7 |
| BLD_Block_012 | yes | yes | yes | yes | 7/7 | none | 8/8 |
| BLD_Block_013 | yes | yes | yes | yes | 4/4 | 1 of 1 | 5/5 |
| BLD_Block_014 | yes | yes | yes | yes | 3/3 | none | 4/4 |
| BLD_Block_015 | yes | yes | yes | yes | 5/5 | none | 6/6 |
| BLD_Block_016 | yes | yes | yes | yes | 7/7 | none | 8/8 |
| BLD_Block_017 | yes | yes | yes | yes | 6/6 | 1 of 1 | 7/7 |
| BLD_Block_018 | yes | yes | yes | yes | 7/7 | none | 8/8 |
| BLD_Block_019 | yes | yes | yes | yes | 5/5 | none | 6/6 |
| BLD_Block_020 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_021 | yes | yes | yes | yes | 7/7 | none | 8/8 |
| BLD_Block_022 | yes | yes | yes | yes | 7/7 | none | 8/8 |
| BLD_Block_023 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_024 | yes | yes | yes | yes | 5/5 | none | 6/6 |
| BLD_Block_025 | yes | yes | yes | yes | 5/5 | 1 of 1 | 6/6 |
| BLD_Block_026 | yes | yes | yes | yes | 7/7 | none | 8/8 |
| BLD_Block_027 | yes | yes | yes | yes | 3/3 | none | 4/4 |
| BLD_Block_028 | yes | yes | yes | yes | 5/5 | none | 6/6 |
| BLD_Block_029 | yes | yes | yes | yes | 6/6 | 1 of 1 | 7/7 |
| BLD_Block_030 | yes | yes | yes | yes | 3/3 | none | 4/4 |
| BLD_Block_031 | yes | yes | yes | yes | 6/6 | 1 of 1 | 7/7 |
| BLD_Block_032 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_033 | yes | yes | yes | yes | 6/6 | 1 of 1 | 7/7 |
| BLD_Block_034 | yes | yes | yes | yes | 3/3 | none | 4/4 |
| BLD_Block_035 | yes | yes | yes | yes | 5/5 | 1 of 1 | 6/6 |
| BLD_Block_036 | yes | yes | yes | yes | 6/6 | 1 of 1 | 7/7 |
| BLD_Block_037 | yes | yes | yes | yes | 5/5 | 1 of 1 | 6/6 |
| BLD_Block_038 | yes | yes | yes | yes | 3/3 | none | 4/4 |
| BLD_Block_039 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_040 | yes | yes | yes | yes | 6/6 | 1 of 1 | 7/7 |
| BLD_Block_041 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_042 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_043 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_044 | yes | yes | yes | yes | 5/5 | 1 of 1 | 6/6 |
| BLD_Block_045 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_046 | yes | yes | yes | yes | 5/5 | 1 of 1 | 6/6 |
| BLD_Block_047 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_048 | yes | yes | yes | yes | 7/7 | 1 of 1 | 8/8 |
| BLD_Block_049 | yes | yes | yes | yes | 3/3 | none | 4/4 |
| HERO_Tower | yes | yes | yes | yes | 16/16 | 2 of 2 | 17/17 |
| HERO_Tower_001 | yes | yes | yes | yes | 22/22 | 2 of 2 | 23/23 |
| HERO_Tower_002 | yes | yes | yes | yes | 18/18 | 2 of 2 | 19/19 |
| HERO_Tower_003 | yes | yes | yes | yes | 24/24 | 2 of 2 | 25/25 |
| HERO_Tower_004 | yes | yes | yes | yes | 19/19 | 2 of 2 | 20/20 |
| HERO_Tower_005 | yes | yes | yes | yes | 17/17 | 2 of 2 | 18/18 |
| HERO_Tower_006 | yes | yes | yes | yes | 21/21 | 2 of 2 | 22/22 |
| HERO_Tower_007 | yes | yes | yes | yes | 15/15 | 2 of 2 | 16/16 |

Also: `tests/test_travel.gd` (gate both ways, on foot and by car) 10 of 10, and `tests/test_gameplay.gd` 392 of 392. The travel test failed its car step once while other test runs shared the machine, then passed on two reruns; cause not found.

## Not done

- **Not measured on a phone.** Engine counts below are from a desktop software renderer.
- Lobbies and rooms were not each explored; furniture can still be awkward.
- Balconies and rooftops have no walking routes yet; they belong with parkour (Prompt 3).
- NPCs do not use the lifts, and there are no NPCs in the district yet (Prompt 5).
- The lifts and stairs use plain materials.

## Rebuild

```
python3 build-inputs/install_lagos_waterfront_v41.py
godot --headless --path godot-project --import
godot --headless --path godot-project -s tools/build_waterfront.gd
godot --headless --path godot-project -s tools/build_waterfront_nav.gd
```
