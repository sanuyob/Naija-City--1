# Urban Strike performance audit (static review)

Based on reading the code on `main` (6af5cd4). **Nothing was run or profiled**, so no item below is a measured result. The review covered the main scripts, not every file or asset.

## Already in place
- Waterfront: collision, doors, stairs and lifts are built within 40 m and dropped beyond 55 m; street collision streams at 110/130 m; interiors are drawn within 14 m.
- Waterfront art is grouped in 80 m cells, with visibility ranges on vegetation and detail.
- Alimosho scenery is batched by material. LOW preset: 0.75 3D scale, no sun shadows, no glow.

## Findings
| # | Severity (estimated) | Finding | Evidence | Suggested fix |
|---|---|---|---|---|
| 1 | High | Entering the waterfront decodes every texture and builds every art mesh in GDScript on the main thread | `waterfront/art.gd`, `district.gd _build_art` | Pre-bake meshes and compressed textures; load per cell on a thread |
| 2 | High | LOW preset did not reach waterfront materials (confirmed from code) | `scenery_materials()` only finds `Batch*` nodes with `material_override` | Fixed on this branch, untested |
| 3 | High | Alimosho is built, then batched, on the main thread, with a likely hitch after the first frame | `main.gd _ready`, `_optimise` | Bake the batched district to a scene offline |
| 4 | Medium | 128 m batch cells in a district about 132 x 136 m limit culling; merging also drops imported mesh LODs | `main.gd _optimise`, `batcher.gd` | Try 48 m cells and compare draw calls against primitives |
| 5 | Medium | Waterfront textures are stored as WebP and uploaded uncompressed (up to about 1.4 MB each at 512 px RGBA with mipmaps, calculated) | `art.gd dress()` | Import as ETC2/ASTC textures |
| 6 | Medium | Street collision has no per-tick build limit, so several cells can be built at once | `district.gd stream()` | Build one cell per tick after arrival |
| 7 | Medium | Travel between districts uses a blocking scene change | `boot.gd`, `travel.gd` | Threaded loading, together with item 1 |
| 8 | Low | Each traffic car rebuilds an obstacle list and queries groups every physics tick | `traffic.gd _ahead` | Build the lists once per tick |
| 9 | Low | Enemies run full logic at any distance (only animation is gated, on LOW, past 45 m) | `enemy.gd` | Tiered update rate; only four enemies, so measure first |

## Not yet audited
Mesh polygon counts, skeleton cost, shaders, particles, transparency, memory leaks, pedestrians, parked fleet.

## Android
`export_presets.cfg` only has a Web preset. This branch enables ETC2/ASTC import; an Android preset, SDK and signing key still need setting up in the Godot editor.

## To check
Open the project, run both test suites (`tests/test_gameplay.gd`, `tests/test_waterfront.gd`), then record overlay values in each district on a real phone using a **debug** export. Release builds remove the overlay, so use an external profiler or `adb` for release measurements.
