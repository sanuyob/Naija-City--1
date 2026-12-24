"""Phone version of the Alimosho compound: same layout, a fraction of the cost.

    blender -b --python build-inputs/build_alimosho_lite.py -- SOURCE.glb OUT.glb

SOURCE is the unpacked Alimosho_Compound_v10 GLB. The output keeps the four
collision mesh names that scripts/main.gd looks for, uses one flat
vertex-colour material and no textures.
"""
import sys

import bmesh
import bpy
from mathutils import Vector

source, target = sys.argv[sys.argv.index("--") + 1:]
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=source)

KEEP = ["House_Main_Architectural_Shell", "04_Roof_Combined_Mesh",
        "06_Compound_Wall_And_Gates_Combined_Mesh", "03_Entrance_And_Balcony_Combined_Mesh"]
LEAFY = ("leaf", "leaves", "canopy", "frond", "grass", "petiole", "midrib", "flower", "blade", "papaya", "banana", "bracts", "young_tips", "croton", "understory", "scatter", "ixora")
# Collapse ratio for the heavy architectural parts.
RATIO = {"06_Compound_Wall_And_Gates_Combined_Mesh": 0.16, "03_Entrance_And_Balcony_Combined_Mesh": 0.18,
         "05_Windows_And_Security_Combined_Mesh": 0.1, "08_Utilities_Combined_Mesh": 0.14,
         "04_Roof_Combined_Mesh": 0.45, "02_Facade_Details_Combined_Mesh": 1.0}
# The roof slabs already give the roof its shape; these are decoration on top.
DROP = ("four_slope_overlapping", "barbed_wire_concertina", "crossed_spikes")


def linear(value):
    return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4


def material_colour(material):
    """A single linear colour standing in for a textured material."""
    name = material.name.lower()
    for key, colour in (("roof", (0.42, 0.19, 0.13)), ("brick", (0.55, 0.25, 0.17)),
                        ("paver", (0.45, 0.44, 0.42)), ("plaster", (0.80, 0.66, 0.44)),
                        ("sand", (0.50, 0.27, 0.16)), ("glass", (0.09, 0.14, 0.18)),
                        ("tank", (0.03, 0.03, 0.035)), ("led", (1.0, 0.85, 0.55)),
                        ("foliage", (0.17, 0.34, 0.12)), ("asphalt", (0.16, 0.16, 0.17))):
        if key in name:
            return [linear(c) for c in colour] + [1.0]
    if material.use_nodes:
        for node in material.node_tree.nodes:
            if node.type == "BSDF_PRINCIPLED":
                return list(node.inputs["Base Color"].default_value)
    return list(material.diffuse_color)


def paint(obj):
    """Writes one corner colour layer named Color from whatever the part used."""
    mesh = obj.data
    existing = mesh.color_attributes[0] if mesh.color_attributes else None
    colours = []
    for polygon in mesh.polygons:
        material = mesh.materials[polygon.material_index] if mesh.materials else None
        vertex_painted = existing is not None and material is not None and "vertexcolor" in material.name.lower()
        for loop in polygon.loop_indices:
            if vertex_painted:
                index = loop if existing.domain == "CORNER" else mesh.loops[loop].vertex_index
                colours.append(list(existing.data[index].color))
            else:
                colours.append(material_colour(material) if material else [0.5, 0.5, 0.5, 1.0])
    while mesh.color_attributes:
        mesh.color_attributes.remove(mesh.color_attributes[0])
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    for index, colour in enumerate(colours):
        layer.data[index].color = colour


def bounds(obj):
    points = [obj.matrix_world @ Vector(c) for c in obj.bound_box]
    low = Vector([min(p[i] for p in points) for i in range(3)])
    high = Vector([max(p[i] for p in points) for i in range(3)])
    return low, high


def add(name, bm, colour):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    layer = mesh.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    for item in layer.data:
        item.color = [linear(c) for c in colour] + [1.0]
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def select_only(obj):
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


meshes = [o for o in bpy.context.scene.objects if o.type == "MESH"]
for obj in meshes:  # bake parent transforms so parts can be joined
    select_only(obj)
    bpy.ops.object.parent_clear(type="CLEAR_KEEP_TRANSFORM")
    if obj.data.users > 1:
        obj.data = obj.data.copy()

foliage = []   # (low, high) of each plant clump
detail = []
for obj in meshes:
    name = obj.name.lower()
    low, high = bounds(obj)
    size = high - low
    if any(key in name for key in DROP):
        bpy.data.objects.remove(obj)
    elif obj.name not in KEEP and any(key in name for key in LEAFY):
        if max(size) > 0.8 and size.z > 0.4:
            foliage.append((low, high))
        bpy.data.objects.remove(obj)
    elif "paver" in name and size.z < 0.1 and max(size) > 3:
        bm = bmesh.new()
        corners = [(low.x, low.y), (high.x, low.y), (high.x, high.y), (low.x, high.y)]
        bm.faces.new([bm.verts.new((x, y, high.z)) for x, y in corners])
        bpy.data.objects.remove(obj)
        detail.append(add("paving", bm, (0.45, 0.44, 0.42)))
    elif obj.name not in KEEP and max(size) < 0.35:
        bpy.data.objects.remove(obj)
    else:
        paint(obj)
        if obj.name not in KEEP:
            detail.append(obj)

# Plants become a few faceted clumps in the same places.
merged = []
for low, high in sorted(foliage, key=lambda f: -(f[1] - f[0]).length):
    centre = (low + high) / 2
    if any((centre - other).length < 1.3 for other in merged):
        continue
    merged.append(centre)
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.5)
    size = high - low
    for vertex in bm.verts:
        vertex.co = Vector((vertex.co.x * size.x, vertex.co.y * size.y, vertex.co.z * size.z)) * 0.9 + centre
    detail.append(add("clump", bm, (0.16, 0.33, 0.12) if len(merged) % 2 else (0.22, 0.40, 0.15)))

# Coils of wire become two thin strands along the top of the wall.
for height in (2.95, 3.2):
    for x0, x1, y0, y1 in ((-13.6, 13.6, 11.55, 11.6), (-13.6, -13.55, -13.1, 11.6), (13.55, 13.6, -13.1, 11.6),
                           (-13.6, -4.0, -13.15, -13.1), (7.6, 13.6, -13.15, -13.1)):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for vertex in bm.verts:
            vertex.co = Vector(((x0 + x1) / 2 + vertex.co.x * max(x1 - x0, 0.05),
                                (y0 + y1) / 2 + vertex.co.y * max(y1 - y0, 0.05), height + vertex.co.z * 0.04))
        detail.append(add("wire", bm, (0.5, 0.52, 0.55)))

# Simplify the heavy parts.
for obj in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
    ratio = RATIO.get(obj.name, 1.0)
    if ratio < 1.0:
        select_only(obj)
        modifier = obj.modifiers.new("lite", "DECIMATE")
        modifier.ratio = ratio
        bpy.ops.object.modifier_apply(modifier=modifier.name)

for obj in detail:
    n = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    if n > 600:
        print("DETAIL", n, obj.name)

bpy.ops.object.select_all(action="DESELECT")
for obj in detail:
    obj.select_set(True)
bpy.context.view_layer.objects.active = detail[0]
bpy.ops.object.join()
detail[0].name = "Alimosho_Static_Detail"

flat = bpy.data.materials.new("Alimosho_Flat")
flat.use_nodes = True
shader = flat.node_tree.nodes["Principled BSDF"]
shader.inputs["Roughness"].default_value = 0.85
colour = flat.node_tree.nodes.new("ShaderNodeVertexColor")
colour.layer_name = "Color"
flat.node_tree.links.new(colour.outputs["Color"], shader.inputs["Base Color"])

total = 0
for obj in [o for o in bpy.context.scene.objects if o.type == "MESH"]:
    obj.data.materials.clear()
    obj.data.materials.append(flat)
    for polygon in obj.data.polygons:
        polygon.material_index = 0
    for layer in list(obj.data.uv_layers):
        obj.data.uv_layers.remove(layer)
    count = sum(len(p.vertices) - 2 for p in obj.data.polygons)
    total += count
    print("PART", obj.name, count)
for obj in list(bpy.context.scene.objects):
    if obj.type != "MESH":
        bpy.data.objects.remove(obj)
print("PART total", total)
bpy.ops.export_scene.gltf(filepath=target, export_format="GLB", export_apply=True, export_yup=True,
                          export_animations=False, export_cameras=False, export_lights=False)
