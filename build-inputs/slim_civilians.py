"""Makes the civilians light enough to stand in a crowd on a phone.

    blender --background --python build-inputs/slim_civilians.py -- FOLDER

Each GLB is cut to about TARGET triangles and its maps shrunk (skin to 1024,
everything else to 512); skeleton, weights and clips are kept. Safe to run twice.
"""
import sys
from pathlib import Path

import bpy

TARGET = 13000

for path in sorted(Path(sys.argv[sys.argv.index("--") + 1]).glob("*.glb")):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=str(path))
    meshes = [o for o in bpy.data.objects if o.type == "MESH"]
    total = sum(len(p.vertices) - 2 for o in meshes for p in o.data.polygons)
    if total > TARGET * 1.15:
        for o in meshes:
            if o.data.shape_keys:
                bpy.context.view_layer.objects.active = o
                o.shape_key_clear()
            cut = o.modifiers.new("slim", "DECIMATE")
            cut.ratio = TARGET / total
            # Before the armature, so that it can be applied.
            bpy.context.view_layer.objects.active = o
            bpy.ops.object.modifier_move_to_index(modifier="slim", index=0)
            bpy.ops.object.modifier_apply(modifier="slim")
    for image in bpy.data.images:
        limit = 1024 if "skin" in image.name.lower() else 512
        if image.size[0] > limit or image.size[1] > limit:
            scale = limit / max(image.size)
            image.scale(int(image.size[0] * scale), int(image.size[1] * scale))
            image.pack()
    bpy.ops.export_scene.gltf(filepath=str(path), export_format="GLB", export_image_format="AUTO",
                              export_animation_mode="ACTIONS", export_force_sampling=False, export_morph=False,
                              export_jpeg_quality=80, export_optimize_animation_size=True)
    after = sum(len(p.vertices) - 2 for o in bpy.data.objects if o.type == "MESH" for p in o.data.polygons)
    print("SLIM", path.stem, total, "->", after, "tris", path.stat().st_size // 1024, "KB")
