#!/usr/bin/env python3
"""Create a phone-friendly GLB for the Godot web build.
Keeps every gameplay collision mesh by its exact name, simplifies only high-density
roof/wire/vegetation detail, and joins the remaining static decor into one mesh.
"""
import bpy, sys, os

args = sys.argv[sys.argv.index('--') + 1:] if '--' in sys.argv else []
if len(args) != 2:
    raise SystemExit('usage: blender -b --python optimize_alimosho_web.py -- INPUT.glb OUTPUT.glb')
src, dst = args

COLLISION_MESHES = {
    'House_Main_Architectural_Shell',
    '04_Roof_Combined_Mesh',
    '06_Compound_Wall_And_Gates_Combined_Mesh',
    '03_Entrance_And_Balcony_Combined_Mesh',
    'Individual_Interlocking_Paver_Field',
    'Interlocking_Paver_Motor_Court',
    'Concrete_Driveway_Apron',
    'Footpath_Outside_Fence',
    'Service_Yard_Hardstanding',
    'Garden_Bed_Soil',
    'Garden_Bed_Soil.001',
    'Garden_Bed_Soil.002',
    'Garden_Bed_Soil.003',
}

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete(use_global=False)
bpy.ops.import_scene.gltf(filepath=src)

meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
by_name = {o.name: o for o in meshes}
missing = sorted(COLLISION_MESHES - set(by_name))
if missing:
    raise RuntimeError('Refusing to rename/merge collision meshes; missing: ' + ', '.join(missing))

# Keep roof shingles readable, but reduce the excessive hidden underside edges.
# These are visual meshes, not the collision surfaces used by the game.
changed = []
for obj in meshes:
    name = obj.name.lower()
    tris = sum(max(0, len(poly.vertices) - 2) for poly in obj.data.polygons)
    ratio = None
    if 'four_slope_overlapping_concrete_clay_roof_tiles' in name and tris > 10000:
        ratio = 0.14
    elif ('barbed_wire' in name or 'concertina' in name or 'crossed_spikes' in name) and tris > 3000:
        ratio = 0.22
    elif any(k in name for k in ('leaf', 'leaves', 'flower', 'grass', 'canopy', 'mango', 'plantain', 'ixora', 'bougainvillea', 'croton', 'palm', 'frond', 'petiole', 'understory')) and tris > 1800:
        ratio = 0.42
    if ratio is None:
        continue
    mod = obj.modifiers.new(name='Web_Lightweight_Detail', type='DECIMATE')
    mod.decimate_type = 'COLLAPSE'
    mod.ratio = ratio
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)
    new_tris = sum(max(0, len(poly.vertices) - 2) for poly in obj.data.polygons)
    changed.append((obj.name, tris, new_tris))

# Merge all non-collidable static detail. The named collision meshes stay separate
# so Godot can still build the house walls, floor and roof collisions exactly as before.
decor = [o for o in bpy.context.scene.objects if o.type == 'MESH' and o.name not in COLLISION_MESHES]
if not decor:
    raise RuntimeError('No decorative meshes found to combine')
bpy.ops.object.select_all(action='DESELECT')
for obj in decor:
    obj.select_set(True)
active = decor[0]
bpy.context.view_layer.objects.active = active
bpy.ops.object.join()
active.name = 'Alimosho_Static_Detail_Combined'
active.data.name = 'Alimosho_Static_Detail_Combined_Mesh'

# Remove imported camera/lights; they are not used by the game scene.
for obj in list(bpy.context.scene.objects):
    if obj.type in {'CAMERA', 'LIGHT'}:
        bpy.data.objects.remove(obj, do_unlink=True)

# Keep the original material library and image textures unchanged.
os.makedirs(os.path.dirname(os.path.abspath(dst)), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=dst,
    export_format='GLB',
    export_apply=True,
    export_image_format='JPEG',
    export_image_quality=88,
    export_materials='EXPORT',
    export_cameras=False,
    export_lights=False,
    export_animations=False,
    export_yup=True,
)

# Report enough evidence for CI logs and local validation.
new_meshes = [o for o in bpy.context.scene.objects if o.type == 'MESH']
tri_total = sum(sum(max(0, len(p.vertices)-2) for p in o.data.polygons) for o in new_meshes)
print('WEB_MODEL_OPTIMIZATION:')
print('  preserved_collision_meshes:', len(COLLISION_MESHES))
print('  decorative_meshes_merged:', len(decor))
print('  decimated_meshes:', len(changed))
print('  output_mesh_objects:', len(new_meshes))
print('  output_triangles:', tri_total)
print('  output_bytes:', os.path.getsize(dst))
for name, before, after in sorted(changed, key=lambda x: x[1], reverse=True)[:12]:
    print(f'  simplified {name}: {before:,} -> {after:,} triangles')
[exit status 0]