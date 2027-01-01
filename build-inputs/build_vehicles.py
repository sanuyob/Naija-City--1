# Builds the district's vehicles, boats and aircraft as GLB files.
#   blender --background --python build-inputs/build_vehicles.py
# Every model is generated here from measurements, so there is no third-party
# art to license. Coordinates below are the game's: x right, y up, front at -z.
# Parts that the game moves or breaks are separate objects, named for it.
import bpy, bmesh, math, os, sys
from mathutils import Vector

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "godot-project", "assets", "vehicles")

LOOKS = {
    # name: (rgb, metallic, roughness, alpha, emission)
    "glass": ((0.04, 0.08, 0.11), 0.6, 0.08, 0.72, 0),
    "dark": ((0.025, 0.027, 0.03), 0.3, 0.55, 1, 0),
    "rubber": ((0.012, 0.012, 0.012), 0.0, 0.92, 1, 0),
    "chrome": ((0.6, 0.62, 0.65), 0.95, 0.22, 1, 0),
    "head": ((0.95, 0.93, 0.8), 0.2, 0.15, 1, 1.2),
    "tail": ((0.55, 0.02, 0.02), 0.2, 0.25, 1, 0.5),
    "amber": ((0.9, 0.42, 0.02), 0.2, 0.25, 1, 0.6),
    "blue": ((0.03, 0.16, 0.85), 0.2, 0.2, 1, 1.5),
    "red": ((0.62, 0.035, 0.025), 0.45, 0.32, 1, 0),
    "white": ((0.82, 0.82, 0.8), 0.35, 0.3, 1, 0),
    "black": ((0.015, 0.016, 0.018), 0.55, 0.25, 1, 0),
    "silver": ((0.42, 0.44, 0.46), 0.8, 0.28, 1, 0),
    "grey": ((0.16, 0.17, 0.18), 0.4, 0.45, 1, 0),
    "navy": ((0.015, 0.035, 0.16), 0.55, 0.28, 1, 0),
    "yellow": ((0.95, 0.56, 0.0), 0.3, 0.33, 1, 0),
    "green": ((0.0, 0.2, 0.07), 0.3, 0.4, 1, 0),
    "olive": ((0.085, 0.1, 0.045), 0.1, 0.8, 1, 0),
    "skyblue": ((0.05, 0.3, 0.62), 0.35, 0.3, 1, 0),
    "orange": ((0.85, 0.22, 0.0), 0.3, 0.4, 1, 0),
    "wine": ((0.19, 0.012, 0.035), 0.6, 0.25, 1, 0),
    "wood": ((0.26, 0.13, 0.05), 0.0, 0.7, 1, 0),
    "plate": ((0.75, 0.77, 0.72), 0.0, 0.5, 1, 0),
}

def look(name):
    found = bpy.data.materials.get(name)
    if found:
        return found
    rgb, metal, rough, alpha, glow = LOOKS[name]
    material = bpy.data.materials.new(name)
    material.use_nodes = True
    node = material.node_tree.nodes["Principled BSDF"]
    node.inputs["Base Color"].default_value = (*rgb, 1)
    node.inputs["Metallic"].default_value = metal
    node.inputs["Roughness"].default_value = rough
    node.inputs["Alpha"].default_value = alpha
    if alpha < 1:
        material.blend_method = "BLEND"
    if glow:
        node.inputs["Emission Color" if "Emission Color" in node.inputs else "Emission"].default_value = (*rgb, 1)
        node.inputs["Emission Strength"].default_value = glow
    return material

def B(x, y, z):
    return Vector((x, -z, y))

class Model:
    """Gathers shapes under part names; each part becomes one object."""
    def __init__(self, name, folder):
        self.name, self.folder, self.parts = name, folder, {}

    def part(self, name, origin=(0, 0, 0)):
        if name not in self.parts:
            self.parts[name] = [bmesh.new(), [], Vector(origin)]
        return self.parts[name]

    def add(self, part, verts, faces, material):
        mesh, mats, origin = self.part(part)
        if material not in mats:
            mats.append(material)
        slot = mats.index(material)
        made = [mesh.verts.new(B(*(Vector(v) - origin))) for v in verts]
        for face in faces:
            try:
                f = mesh.faces.new([made[i] for i in face])
                f.material_index = slot
            except ValueError:
                pass

    def save(self):
        bpy.ops.wm.read_factory_settings(use_empty=True) if False else None
        for obj in list(bpy.data.objects):
            bpy.data.objects.remove(obj)
        for name, (mesh, mats, origin) in self.parts.items():
            bmesh.ops.recalc_face_normals(mesh, faces=mesh.faces)
            data = bpy.data.meshes.new(name)
            mesh.to_mesh(data)
            mesh.free()
            for m in mats:
                data.materials.append(look(m))
            obj = bpy.data.objects.new(name, data)
            obj.location = B(*origin)
            bpy.context.collection.objects.link(obj)
        folder = os.path.join(ROOT, self.folder)
        os.makedirs(folder, exist_ok=True)
        bpy.ops.export_scene.gltf(filepath=os.path.join(folder, self.name + ".glb"), export_format="GLB", export_apply=True)
        tris = sum(len(p.loop_indices) - 2 for o in bpy.data.objects for p in o.data.polygons)
        print("BUILT", self.folder, self.name, tris)

# ---------------------------------------------------------------- shapes

def loft(m, part, sections, material, caps=True):
    """sections: [(z, [(x, y), ...]), ...] with equal point counts."""
    n = len(sections[0][1])
    verts, faces = [], []
    for z, ring in sections:
        verts += [(x, y, z) for x, y in ring]
    for s in range(len(sections) - 1):
        for i in range(n):
            a, b = s * n + i, s * n + (i + 1) % n
            faces.append((a, b, b + n, a + n))
    if caps:
        faces.append(tuple(range(n)))
        faces.append(tuple(range((len(sections) - 1) * n, len(sections) * n)))
    m.add(part, verts, faces, material)

def ring(width, low, high, chamfer=0.12, top=None, cx=0.0):
    """An eight sided cross section: a box with its corners taken off."""
    w, t = width / 2, (width if top is None else top) / 2
    c = min(chamfer, w * 0.5, (high - low) * 0.45)
    return [(cx - w + c, low), (cx + w - c, low), (cx + w, low + c), (cx + t, high - c), (cx + t - c, high),
            (cx - t + c, high), (cx - t, high - c), (cx - w, low + c)]

def hull(m, part, stations, material, chamfer=0.12, cx=0.0):
    """stations: (z, width, low, high[, top width]) from front to back."""
    loft(m, part, [(s[0], ring(s[1], s[2], s[3], chamfer, s[4] if len(s) > 4 else None, cx)) for s in stations], material)

def box(m, part, at, size, material, chamfer=0.02):
    x, y, z = at
    w, h, d = size
    hull(m, part, [(z - d / 2, w, y - h / 2, y + h / 2), (z + d / 2, w, y - h / 2, y + h / 2)], material, chamfer, x)

def quad(m, part, points, material):
    m.add(part, points, [(0, 1, 2, 3)], material)

def cylinder(m, part, at, radius, length, material, axis="x", sides=16, radius2=None):
    r2 = radius if radius2 is None else radius2
    verts = []
    for end, r in ((-0.5, radius), (0.5, r2)):
        for i in range(sides):
            a = i / sides * math.tau
            u, v = math.cos(a) * r, math.sin(a) * r
            p = {"x": (end * length, u, v), "y": (u, end * length, v), "z": (u, v, end * length)}[axis]
            verts.append(tuple(at[k] + p[k] for k in range(3)))
    faces = [(i, (i + 1) % sides, (i + 1) % sides + sides, i + sides) for i in range(sides)]
    faces += [tuple(range(sides)), tuple(range(sides, sides * 2))]
    m.add(part, verts, faces, material)

def beam(m, part, a, b, thick, material):
    a, b = Vector(a), Vector(b)
    along = (b - a).normalized()
    side = along.cross(Vector((0, 1, 0)))
    side = side.normalized() if side.length > 0.01 else Vector((1, 0, 0))
    up = side.cross(along)
    verts = []
    for end in (a, b):
        for u, v in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            verts.append(tuple(end + side * u * thick / 2 + up * v * thick / 2))
    m.add(part, verts, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], material)

def wheel(m, name, x, y, z, radius, width, rim="chrome"):
    m.part(name, (x, y, z))
    side = 1 if x >= 0 else -1
    # Tyre with rounded shoulders, then a dished rim with five spokes.
    profile = [(-width / 2, radius * 0.62), (-width / 2, radius * 0.9), (-width * 0.3, radius), (width * 0.3, radius), (width / 2, radius * 0.9), (width / 2, radius * 0.62)]
    sides = 18
    verts, faces = [], []
    for i in range(sides):
        a = i / sides * math.tau
        verts += [(x + px, y + math.cos(a) * r, z + math.sin(a) * r) for px, r in profile]
    n = len(profile)
    for i in range(sides):
        for k in range(n - 1):
            a, b = i * n + k, ((i + 1) % sides) * n + k
            faces.append((a, b, b + 1, a + 1))
    m.add(name, verts, faces, "rubber")
    cylinder(m, name, (x + side * width * 0.18, y, z), radius * 0.62, width * 0.45, "dark")
    for i in range(5):
        a = i / 5 * math.tau
        beam(m, name, (x + side * width * 0.43, y, z), (x + side * width * 0.43, y + math.cos(a) * radius * 0.58, z + math.sin(a) * radius * 0.58), radius * 0.13, rim)
    cylinder(m, name, (x + side * width * 0.45, y, z), radius * 0.17, width * 0.12, rim, sides=10)

def arch(m, part, x, y, z, radius, width, material):
    """The lip over a wheel."""
    pts = [(math.cos(a) * radius, math.sin(a) * radius) for a in [math.radians(d) for d in range(0, 181, 20)]]
    for (z0, y0), (z1, y1) in zip(pts, pts[1:]):
        beam(m, part, (x, y + y0, z + z0), (x, y + y1, z + z1), width, material)

def lamps(m, width, front_z, rear_z, front_y, rear_y, size=(0.3, 0.13)):
    for side, tag in ((-1, "L"), (1, "R")):
        x = side * (width / 2 - size[0] / 2 - 0.1)
        box(m, "Light_F" + tag, (x, front_y, front_z - 0.01), (size[0], size[1], 0.07), "head")
        box(m, "Light_B" + tag, (x, rear_y, rear_z + 0.01), (size[0], size[1], 0.07), "tail")

def plates(m, front_z, rear_z, y):
    box(m, "Bumper_F", (0, y, front_z - 0.055), (0.46, 0.13, 0.02), "plate", 0.005)
    box(m, "Bumper_B", (0, y, rear_z + 0.055), (0.46, 0.13, 0.02), "plate", 0.005)

def panes(m, sections, belt_gap=0.04):
    """Glass on each face of a greenhouse, one object per window so that each can
    break by itself. sections: (z, half width at sill, half width at roof, sill,
    roof) running front to back; the first and last span windscreen and rear."""
    front, a, b, rear = sections
    quad(m, "Glass_F", [(-front[1], front[3], front[0]), (front[1], front[3], front[0]), (a[2], a[4], a[0]), (-a[2], a[4], a[0])], "glass")
    quad(m, "Glass_B", [(-b[2], b[4], b[0]), (b[2], b[4], b[0]), (rear[1], rear[3], rear[0]), (-rear[1], rear[3], rear[0])], "glass")
    for side, tag in ((-1, "L"), (1, "R")):
        mid = (a[0] + b[0]) / 2
        quad(m, "Glass_F" + tag, [(side * front[1], front[3], front[0] + 0.1), (side * a[1], a[3], mid - belt_gap), (side * a[2], a[4], mid - belt_gap), (side * a[2], a[4], a[0] + 0.05)], "glass")
        quad(m, "Glass_B" + tag, [(side * b[1], b[3], mid + belt_gap), (side * rear[1], rear[3], rear[0] - 0.1), (side * b[2], b[4], b[0] - 0.05), (side * b[2], b[4], mid + belt_gap)], "glass")

# ---------------------------------------------------------------- road cars

def car(name, paint, length, width, height, wheel_r, base, nose=0.72, bonnet=1.15, cabin_back=0.55, boot=0.7, ground=0.22, extras=None):
    """A car of any shape. bonnet: length ahead of the windscreen; cabin_back: how
    far the roof runs towards the tail (1 makes an estate); boot: tail height."""
    m = Model(name, "land")
    f, r = -length / 2, length / 2
    belt = ground + (height - ground) * 0.55
    nose_y = ground + (belt - ground) * nose
    screen = f + bonnet
    hull(m, "Body", [(f, width * 0.86, ground + 0.08, nose_y - 0.1), (f + 0.25, width * 0.97, ground, nose_y),
        (screen, width, ground, belt), (r - 0.55, width, ground, belt), (r - 0.12, width * 0.97, ground + 0.02, ground + (belt - ground) * (boot + 0.3)),
        (r, width * 0.9, ground + 0.12, ground + (belt - ground) * boot)], paint, 0.14)
    roof_front = screen + (height - belt) * 1.05
    roof_back = roof_front + (r - 0.15 - roof_front) * cabin_back
    tail = min(r - 0.1, roof_back + (height - belt) * (0.9 if cabin_back < 0.75 else 0.25))
    half, top = width * 0.47, width * 0.38
    panes(m, [(screen, half, top, belt, height), (roof_front, half, top, belt, height - 0.04), (roof_back, half, top, belt, height - 0.04), (tail, half, top, belt, height)])
    hull(m, "Body", [(roof_front - 0.05, top * 2 + 0.06, height - 0.09, height - 0.01), ((roof_front + roof_back) / 2, top * 2 + 0.08, height - 0.07, height + 0.03),
        (roof_back + 0.05, top * 2 + 0.06, height - 0.09, height - 0.01)], paint, 0.05)
    mid = (roof_front + roof_back) / 2
    for side, tag in ((-1, "L"), (1, "R")):
        x = side * half
        for z0, z1 in ((screen, roof_front), (mid, mid), (tail, roof_back)):
            beam(m, "Body", (x, belt, z0), (side * top, height - 0.05, z1), 0.07, "dark" if z0 == z1 else paint)
        beam(m, "Body", (x, belt, screen), (x, belt, tail), 0.04, "chrome")
        for k, (z0, z1) in enumerate(((screen + 0.05, mid - 0.03), (mid + 0.03, min(tail + 0.05, base / 2 - wheel_r * 1.15)))):
            door = "Door_" + ("F" if k == 0 else "B") + tag
            box(m, door, (side * (width / 2 + 0.012), (belt + ground) / 2 + 0.03, (z0 + z1) / 2), (0.03, belt - ground - 0.14, z1 - z0), paint, 0.008)
            box(m, door, (side * (width / 2 + 0.035), belt - 0.12, z1 - 0.18), (0.025, 0.035, 0.16), "chrome", 0.006)
        box(m, "Mirror_" + tag, (side * (width / 2 + 0.11), belt + 0.08, screen + 0.12), (0.2, 0.12, 0.09), paint)
        box(m, "Body", (side * (width / 2 - 0.02), ground + 0.06, 0), (0.08, 0.13, base - wheel_r * 2.3), "dark")
        for z, axle in ((-base / 2, "F"), (base / 2, "B")):
            wheel(m, "Wheel_" + axle + tag, side * (width / 2 - 0.1), wheel_r, z, wheel_r, 0.25)
            arch(m, "Body", side * (width / 2 + 0.005), wheel_r, z, wheel_r * 1.14, 0.075, "dark")
    hull(m, "Bumper_F", [(f - 0.05, width * 0.82, ground + 0.04, ground + 0.26), (f + 0.14, width * 1.0, ground, ground + 0.3)], "dark", 0.06)
    hull(m, "Bumper_B", [(r - 0.14, width * 1.0, ground + 0.04, ground + 0.34), (r + 0.05, width * 0.84, ground + 0.08, ground + 0.3)], "dark", 0.06)
    box(m, "Body", (0, nose_y - 0.2, f - 0.012), (width * 0.38, 0.15, 0.03), "dark")
    for i in range(3):
        box(m, "Body", (0, nose_y - 0.245 + i * 0.045, f - 0.03), (width * 0.36, 0.012, 0.01), "chrome", 0.002)
    lamps(m, width, f, r, nose_y - 0.16, ground + (belt - ground) * boot - 0.12)
    plates(m, f, r, ground + 0.2)
    if extras:
        extras(m, dict(f=f, r=r, width=width, height=height, belt=belt, screen=screen, roof_front=roof_front, roof_back=roof_back, ground=ground))
    m.save()

def roof_sign(text_colour):
    def add(m, d):
        box(m, "Extra", (0, d["height"] + 0.12, (d["roof_front"] + d["roof_back"]) / 2), (0.55, 0.18, 0.24), text_colour, 0.04)
    return add

def beacon(m, d, z, width=1.1):
    box(m, "Extra", (0, d["height"] + 0.07, z), (width + 0.1, 0.05, 0.28), "dark")
    for side, colour in ((-1, "red"), (1, "blue")):
        box(m, "Extra", (side * width * 0.27, d["height"] + 0.15, z), (width * 0.45, 0.12, 0.24), colour, 0.04)

def stripes(colour, y_share=0.62):
    def add(m, d):
        y = d["ground"] + (d["belt"] - d["ground"]) * y_share
        for side in (-1, 1):
            box(m, "Extra", (side * (d["width"] / 2 + 0.032), y, 0), (0.012, 0.14, (d["r"] - d["f"]) * 0.72), colour, 0.002)
    return add

def both(*fns):
    def add(m, d):
        for fn in fns:
            fn(m, d)
    return add

def police_bar(m, d):
    beacon(m, d, d["roof_front"] + 0.35)

def pickup(name, paint, extras=None, length=5.3, width=1.95, height=1.85):
    def bed(m, d):
        # An open load bed behind the cab.
        r, belt = d["r"], d["belt"]
        start = d["roof_back"] + 0.45
        for side in (-1, 1):
            box(m, "Body", (side * (width / 2 - 0.05), belt + 0.13, (start + r - 0.08) / 2), (0.1, 0.26, r - 0.08 - start), paint)
        box(m, "Door_Tail", (0, belt + 0.13, r - 0.06), (width - 0.1, 0.26, 0.08), paint)
        box(m, "Body", (0, belt + 0.01, (start + r) / 2), (width - 0.2, 0.02, r - start - 0.1), "dark")
        if extras:
            extras(m, d)
    car(name, paint, length, width, height, 0.42, 3.3, nose=0.85, bonnet=1.3, cabin_back=0.3, boot=1.0, ground=0.34, extras=bed)

# ------------------------------------------------------------- buses, vans

def bus(name, paint, length, width, height, wheel_r=0.45, floor=0.42, nose=0.0, windows=5, band=None, double=False, roof_load=False, door_open=False):
    """nose: a short bonnet ahead of the windscreen (vans); 0 for a flat front."""
    m = Model(name, "land")
    f, r = -length / 2, length / 2
    belt = floor + (height - floor) * 0.42
    front = f + nose
    if nose > 0:
        hull(m, "Body", [(f, width * 0.9, floor + 0.05, belt - 0.35), (f + 0.2, width * 0.98, floor, belt - 0.14), (front, width, floor, belt)], paint, 0.14)
    hull(m, "Body", [(front, width, floor, belt), (r - 0.1, width, floor, belt), (r, width * 0.95, floor + 0.08, belt - 0.02)], paint, 0.14)
    rake = 0.45 if nose > 0 else 0.14
    half, top_w = width * 0.485, width * 0.445
    glass_top = height - 0.24
    hull(m, "Body", [(front + rake, width * 0.9, glass_top, height - 0.04, width * 0.84), (front + rake + 0.5, width * 0.95, glass_top, height, width * 0.86),
        (r - 0.4, width * 0.95, glass_top, height, width * 0.86), (r - 0.05, width * 0.9, glass_top, height - 0.06, width * 0.84)], paint, 0.12)
    quad(m, "Glass_F", [(-half, belt, front), (half, belt, front), (top_w, glass_top + 0.03, front + rake), (-top_w, glass_top + 0.03, front + rake)], "glass")
    quad(m, "Glass_B", [(-top_w, glass_top + 0.03, r - 0.07), (top_w, glass_top + 0.03, r - 0.07), (half, belt, r - 0.02), (-half, belt, r - 0.02)], "glass")
    start, end = front + rake + 0.1, r - 0.14
    step = (end - start) / windows
    for side, tag in ((-1, "L"), (1, "R")):
        beam(m, "Body", (side * half, belt, front), (side * top_w, glass_top + 0.05, front + rake), 0.11, paint)
        beam(m, "Body", (side * half, belt, r - 0.03), (side * top_w, glass_top + 0.05, r - 0.08), 0.13, paint)
        for i in range(windows):
            z0, z1 = start + i * step + 0.045, start + (i + 1) * step - 0.045
            quad(m, "Glass_%s%d" % (tag, i), [(side * (half + 0.004), belt + 0.02, z0), (side * (half + 0.004), belt + 0.02, z1),
                 (side * (top_w + 0.012), glass_top, z1), (side * (top_w + 0.012), glass_top, z0)], "glass")
            if i:
                beam(m, "Body", (side * half, belt, start + i * step), (side * top_w, glass_top + 0.05, start + i * step), 0.09, "dark")
        for z, axle in ((f + max(0.95, length * 0.17), "F"), (r - max(1.05, length * 0.2), "B")):
            wheel(m, "Wheel_" + axle + tag, side * (width / 2 - 0.15), wheel_r, z, wheel_r, 0.3, "silver")
            arch(m, "Body", side * (width / 2 + 0.004), wheel_r, z, wheel_r * 1.14, 0.08, "dark")
        box(m, "Mirror_" + tag, (side * (width / 2 + 0.17), belt + 0.3, front + 0.25), (0.14, 0.34, 0.09), "dark")
        beam(m, "Mirror_" + tag, (side * width / 2, belt + 0.2, front + 0.3), (side * (width / 2 + 0.15), belt + 0.35, front + 0.25), 0.03, "dark")
        if band:
            box(m, "Extra", (side * (width / 2 + 0.01), floor + (belt - floor) * 0.56, (front + r) / 2), (0.015, 0.13, r - front - 0.2), band, 0.002)
            box(m, "Extra", (side * (width / 2 + 0.01), floor + (belt - floor) * 0.3, (front + r) / 2), (0.015, 0.13, r - front - 0.2), band, 0.002)
    box(m, "Door_FR", (width / 2 + 0.016, (floor + glass_top) / 2 if nose == 0 else (floor + belt) / 2, front + 0.75), (0.03, (glass_top - floor - 0.1) if nose == 0 else belt - floor - 0.1, 0.85), "dark" if nose == 0 else paint, 0.008)
    box(m, "Door_BR", (width / 2 + 0.016, (floor + belt) / 2, start + step * 2.0), (0.03, belt - floor - 0.1, step * 0.95), "dark" if door_open else paint, 0.008)
    hull(m, "Bumper_F", [(f - 0.07, width * 0.88, floor - 0.06, floor + 0.2), (f + 0.12, width * 1.01, floor - 0.1, floor + 0.22)], "dark", 0.06)
    hull(m, "Bumper_B", [(r - 0.12, width * 1.01, floor - 0.1, floor + 0.22), (r + 0.07, width * 0.9, floor - 0.06, floor + 0.18)], "dark", 0.06)
    box(m, "Body", (0, belt - 0.45, f - 0.015), (width * 0.45, 0.2, 0.03), "dark")
    lamps(m, width, f, r, floor + 0.36, floor + 0.5)
    plates(m, f, r, floor + 0.08)
    if roof_load:
        for x in (-width * 0.36, width * 0.36):
            beam(m, "Extra", (x, height + 0.1, front + 0.9), (x, height + 0.1, r - 0.4), 0.04, "dark")
        for i, (dz, colour) in enumerate(((0.0, "wood"), (0.75, "navy"), (1.45, "wine"))):
            box(m, "Extra", (0.1 * (i - 1), height + 0.28, dz), (width * 0.6, 0.3, 0.62), colour, 0.08)
    if double:
        box(m, "Extra", (0, height + 0.11, 0), (width * 0.55, 0.2, 2.4), "grey", 0.07)
    d = dict(f=f, r=r, width=width, height=height, belt=belt, front=front, ground=floor, roof_front=front + rake + 0.5, roof_back=r - 0.5)
    return m, d

def make_bus(*args, extras=None, **kwargs):
    m, d = bus(*args, **kwargs)
    if extras:
        extras(m, d)
    m.save()

# ----------------------------------------------------------- two and three

def keke():
    m = Model("keke_napep", "land")
    hull(m, "Body", [(-1.3, 0.34, 0.5, 0.92), (-1.0, 0.7, 0.34, 1.08), (-0.62, 1.25, 0.3, 0.98), (1.25, 1.3, 0.3, 0.98), (1.32, 1.22, 0.38, 0.9)], "yellow", 0.14)
    hull(m, "Body", [(-0.95, 0.85, 1.72, 1.82), (-0.5, 1.28, 1.76, 1.9), (1.05, 1.28, 1.76, 1.9), (1.3, 1.2, 1.55, 1.8)], "yellow", 0.06)
    hull(m, "Body", [(1.18, 1.26, 0.9, 1.62), (1.32, 1.2, 0.9, 1.58)], "green", 0.08)
    quad(m, "Glass_F", [(-0.38, 1.08, -0.99), (0.38, 1.08, -0.99), (0.42, 1.74, -0.82), (-0.42, 1.74, -0.82)], "glass")
    for side, tag in ((-1, "L"), (1, "R")):
        beam(m, "Body", (side * 0.4, 1.0, -1.0), (side * 0.44, 1.78, -0.8), 0.05, "dark")
        beam(m, "Body", (side * 0.62, 0.95, 0.05), (side * 0.63, 1.78, 0.05), 0.05, "dark")
        box(m, "Door_B" + tag, (side * 0.645, 0.74, 0.62), (0.03, 0.34, 0.9), "green", 0.006)
        box(m, "Mirror_" + tag, (side * 0.55, 1.28, -0.95), (0.12, 0.16, 0.04), "dark")
        wheel(m, "Wheel_B" + tag, side * 0.6, 0.24, 0.85, 0.24, 0.15, "silver")
        arch(m, "Body", side * 0.645, 0.24, 0.85, 0.3, 0.06, "dark")
    wheel(m, "Wheel_F", 0.0, 0.24, -1.05, 0.24, 0.14, "silver")
    arch(m, "Body", 0.0, 0.24, -1.05, 0.3, 0.2, "yellow")
    box(m, "Body", (0, 0.72, 0.72), (1.05, 0.14, 0.45), "dark", 0.05)
    box(m, "Body", (0, 0.72, -0.28), (0.34, 0.12, 0.34), "dark", 0.05)
    beam(m, "Body", (-0.28, 1.02, -0.72), (0.28, 1.02, -0.72), 0.035, "dark")
    box(m, "Light_FL", (0, 0.86, -1.31), (0.2, 0.14, 0.05), "head", 0.04)
    for side, tag in ((-1, "L"), (1, "R")):
        box(m, "Light_B" + tag, (side * 0.5, 0.6, 1.33), (0.14, 0.12, 0.04), "tail")
    box(m, "Bumper_B", (0, 0.45, 1.34), (0.4, 0.13, 0.02), "plate", 0.005)
    m.save()

def okada(name, paint, box_colour=None):
    m = Model(name, "land")
    wheel(m, "Wheel_F", 0.0, 0.31, -0.68, 0.31, 0.11, "silver")
    wheel(m, "Wheel_B", 0.0, 0.31, 0.66, 0.31, 0.13, "silver")
    hull(m, "Body", [(-0.4, 0.16, 0.62, 0.86), (-0.22, 0.34, 0.6, 0.96), (0.14, 0.26, 0.62, 0.86), (0.2, 0.18, 0.66, 0.78)], paint, 0.07)
    hull(m, "Body", [(0.14, 0.24, 0.7, 0.84), (0.62, 0.22, 0.72, 0.85), (0.72, 0.14, 0.74, 0.82)], "dark", 0.05)
    hull(m, "Body", [(0.5, 0.2, 0.62, 0.72), (0.95, 0.12, 0.7, 0.8)], paint, 0.03)
    box(m, "Body", (0, 0.45, -0.04), (0.24, 0.28, 0.42), "dark", 0.06)
    cylinder(m, "Body", (0.15, 0.34, 0.45), 0.05, 0.75, "chrome", axis="z", sides=10)
    for side in (-1, 1):
        beam(m, "Body", (side * 0.09, 0.31, -0.68), (side * 0.09, 0.98, -0.42), 0.04, "chrome")
        beam(m, "Body", (side * 0.09, 0.31, 0.66), (side * 0.07, 0.56, 0.1), 0.045, "dark")
        beam(m, "Body", (0, 1.04, -0.42), (side * 0.36, 1.08, -0.36), 0.032, "dark")
        box(m, "Mirror_" + ("L" if side < 0 else "R"), (side * 0.37, 1.19, -0.38), (0.11, 0.08, 0.03), "dark")
    arch(m, "Body", 0.0, 0.31, -0.68, 0.36, 0.11, paint)
    box(m, "Light_FL", (0, 0.92, -0.5), (0.16, 0.14, 0.1), "head", 0.05)
    box(m, "Light_BL", (0, 0.77, 0.95), (0.1, 0.07, 0.05), "tail")
    box(m, "Bumper_B", (0, 0.66, 0.99), (0.18, 0.12, 0.02), "plate", 0.004)
    if box_colour:
        box(m, "Extra", (0, 1.1, 0.72), (0.5, 0.46, 0.46), box_colour, 0.08)
    m.save()

# ------------------------------------------------------------------ trucks

def cab(m, paint, front, width=2.45, floor=0.85, height=3.0):
    belt = floor + 0.85
    hull(m, "Body", [(front, width * 0.96, floor, belt), (front + 1.9, width, floor, belt)], paint, 0.16)
    hull(m, "Body", [(front + 0.16, width * 0.92, height - 0.3, height - 0.04, width * 0.86), (front + 0.6, width * 0.97, height - 0.3, height, width * 0.9), (front + 1.9, width * 0.97, height - 0.3, height, width * 0.9)], paint, 0.12)
    hull(m, "Body", [(front + 1.55, width * 0.96, belt, height - 0.25, width * 0.9), (front + 1.9, width * 0.96, belt, height - 0.25, width * 0.9)], paint, 0.06)
    half, top = width * 0.47, width * 0.44
    quad(m, "Glass_F", [(-half, belt + 0.04, front + 0.02), (half, belt + 0.04, front + 0.02), (top, height - 0.28, front + 0.16), (-top, height - 0.28, front + 0.16)], "glass")
    for side, tag in ((-1, "L"), (1, "R")):
        beam(m, "Body", (side * half, belt, front + 0.02), (side * top, height - 0.25, front + 0.18), 0.12, paint)
        quad(m, "Glass_F" + tag, [(side * (half + 0.01), belt + 0.05, front + 0.14), (side * (half + 0.01), belt + 0.05, front + 1.45), (side * (top + 0.02), height - 0.32, front + 1.45), (side * (top + 0.02), height - 0.32, front + 0.3)], "glass")
        box(m, "Door_F" + tag, (side * (width / 2 + 0.015), (floor + belt) / 2, front + 0.85), (0.035, belt - floor - 0.08, 1.2), paint, 0.008)
        box(m, "Mirror_" + tag, (side * (width / 2 + 0.22), belt + 0.45, front + 0.2), (0.12, 0.5, 0.1), "dark")
        beam(m, "Mirror_" + tag, (side * width / 2, belt + 0.55, front + 0.3), (side * (width / 2 + 0.2), belt + 0.55, front + 0.2), 0.035, "dark")
        box(m, "Body", (side * (width / 2 - 0.1), floor - 0.3, front + 1.35), (0.3, 0.12, 0.7), "dark")
    box(m, "Body", (0, floor + 0.35, front - 0.02), (width * 0.62, 0.42, 0.04), "dark")
    for i in range(4):
        box(m, "Body", (0, floor + 0.2 + i * 0.1, front - 0.045), (width * 0.58, 0.025, 0.012), "chrome", 0.003)
    box(m, "Bumper_F", (0, floor - 0.12, front + 0.02), (width, 0.26, 0.24), "grey", 0.07)
    lamps(m, width, front - 0.11, front, floor - 0.12, floor)

def truck(name, paint, length, body, axles=(1.0,), width=2.45, height=3.0, trailer_colour="white"):
    m = Model(name, "land")
    f, r = -length / 2, length / 2
    cab(m, paint, f, width, 0.85, height)
    for side in (-0.55, 0.55):
        box(m, "Body", (side, 0.82, (f + 1.0 + r) / 2), (0.16, 0.24, length - 1.3), "dark")
    positions = [("F", f + 1.0)] + [("B%d" % i, r - 0.95 - i * 1.3) for i in range(len(axles))]
    for tag, z in positions:
        for side, s in ((-1, "L"), (1, "R")):
            wheel(m, "Wheel_%s%s" % (tag, s), side * (width / 2 - 0.2), 0.55, z, 0.55, 0.34 if tag == "F" else 0.55, "silver")
            box(m, "Body", (side * (width / 2 - 0.2), 1.17, z), (0.55, 0.08, 1.2), "dark")
    body(m, f + 2.1, r, width)
    box(m, "Light_BL", (-width / 2 + 0.3, 0.9, r + 0.02), (0.3, 0.14, 0.06), "tail")
    box(m, "Light_BR", (width / 2 - 0.3, 0.9, r + 0.02), (0.3, 0.14, 0.06), "tail")
    box(m, "Bumper_B", (0, 0.7, r - 0.05), (width, 0.14, 0.12), "grey")
    m.save()

def flatbed(m, a, b, w):
    box(m, "Body", (0, 1.28, (a + b) / 2), (w, 0.14, b - a), "wood")
    box(m, "Body", (0, 1.75, a + 0.05), (w, 0.85, 0.08), "grey")
    for side in (-1, 1):
        for i in range(5):
            box(m, "Body", (side * (w / 2 - 0.04), 1.52, a + 0.3 + i * (b - a - 0.5) / 4), (0.07, 0.4, 0.07), "grey")

def boxed(colour, stripe=None):
    def body(m, a, b, w):
        hull(m, "Body", [(a, w * 1.02, 1.15, 3.35), (b, w * 1.02, 1.15, 3.35)], colour, 0.08)
        box(m, "Door_Tail", (0, 2.2, b + 0.015), (w * 0.9, 1.9, 0.03), "grey")
        if stripe:
            for side in (-1, 1):
                box(m, "Extra", (side * (w * 0.51 + 0.008), 1.75, (a + b) / 2), (0.012, 0.35, b - a - 0.3), stripe, 0.002)
    return body

def tank(colour):
    def body(m, a, b, w):
        cylinder(m, "Body", (0, 2.15, (a + b) / 2), 1.08, b - a - 0.4, colour, axis="z", sides=24)
        for end, z in ((-1, a + 0.2), (1, b - 0.2)):
            cylinder(m, "Body", (0, 2.15, z + end * 0.1), 1.08 if end < 0 else 0.8, 0.2, colour, axis="z", sides=24, radius2=0.8 if end < 0 else 1.08)
        for i in range(3):
            cylinder(m, "Body", (0, 3.25, a + 1.0 + i * (b - a - 2.0) / 2), 0.22, 0.12, "dark", axis="y")
        for z in (a + 0.8, (a + b) / 2, b - 0.8):
            box(m, "Body", (0, 1.15, z), (1.7, 0.4, 0.22), "dark")
    return body

def refuse(m, a, b, w):
    hull(m, "Body", [(a, w, 1.15, 3.2), (b - 0.9, w, 1.15, 3.2), (b - 0.2, w * 0.98, 0.95, 2.9), (b + 0.15, w * 0.9, 1.2, 2.2)], "green", 0.3)
    for i in range(5):
        z = a + 0.45 + i * (b - a - 1.4) / 4
        for side in (-1, 1):
            box(m, "Body", (side * (w / 2 + 0.02), 2.15, z), (0.06, 1.9, 0.12), "grey")

def tipper(m, a, b, w):
    hull(m, "Body", [(a, w * 0.9, 1.45, 2.5, w), (b, w * 0.9, 1.35, 2.35, w)], "orange", 0.05)
    hull(m, "Extra", [(a + 0.2, w * 0.8, 2.3, 2.75, w * 0.2), (b - 0.25, w * 0.8, 2.2, 2.6, w * 0.2)], "wood", 0.1)
    cylinder(m, "Body", (0, 1.2, a + 0.5), 0.14, 0.8, "chrome", axis="y")

def tow(m, a, b, w):
    box(m, "Body", (0, 1.28, (a + b) / 2), (w, 0.18, b - a), "grey")
    beam(m, "Extra", (0, 1.3, a + 0.6), (0, 3.0, b - 0.3), 0.22, "yellow")
    beam(m, "Extra", (0, 1.3, a + 1.6), (0, 2.1, a + 1.9), 0.12, "chrome")
    beam(m, "Extra", (0, 3.0, b - 0.3), (0, 1.5, b + 0.1), 0.035, "dark")
    box(m, "Extra", (0, 1.4, b + 0.15), (0.35, 0.18, 0.18), "dark")

def fire_body(m, a, b, w):
    hull(m, "Body", [(a, w * 1.02, 1.1, 2.75), (b, w * 1.02, 1.1, 2.75)], "red", 0.1)
    for side in (-1, 1):
        for i in range(4):
            box(m, "Body", (side * (w * 0.51 + 0.01), 1.9, a + 0.6 + i * (b - a - 1.2) / 3), (0.02, 1.2, 0.85), "silver", 0.004)
        beam(m, "Extra", (side * 0.35, 3.0, a - 0.6), (side * 0.35, 3.0, b + 0.3), 0.08, "chrome")
    for i in range(12):
        z = a - 0.5 + i * (b - a + 0.7) / 11
        beam(m, "Extra", (-0.35, 3.0, z), (0.35, 3.0, z), 0.05, "chrome")
    cylinder(m, "Extra", (0, 2.82, a + 0.6), 0.35, 0.2, "grey", axis="y")
    for side, colour in ((-0.7, "red"), (0.7, "blue")):
        box(m, "Extra", (side, 3.08, a - 1.6), (0.4, 0.13, 0.24), colour, 0.04)

def lorry():
    def trailer(m, a, b, w):
        hull(m, "Body", [(a + 0.9, w * 1.02, 1.45, 3.7), (b, w * 1.02, 1.45, 3.7)], "skyblue", 0.08)
        for i in range(14):
            z = a + 1.3 + i * (b - a - 1.7) / 13
            for side in (-1, 1):
                box(m, "Body", (side * (w * 0.51 + 0.012), 2.55, z), (0.025, 2.05, 0.1), "skyblue", 0.004)
        box(m, "Body", (0, 1.25, a + 0.4), (1.3, 0.16, 1.6), "dark")
    truck("articulated_lorry", "red", 13.5, trailer, axles=(1, 1, 1))

# ------------------------------------------------------------- earthmoving

def tracks(m, width, length, height=0.85):
    for side, tag in ((-1, "L"), (1, "R")):
        x = side * width / 2
        hull(m, "Track_" + tag, [(-length / 2, 0.45, 0.25, height - 0.25), (-length / 2 + 0.4, 0.5, 0.02, height), (length / 2 - 0.4, 0.5, 0.02, height), (length / 2, 0.45, 0.25, height - 0.25)], "rubber", 0.06, x)
        for i in range(int(length / 0.22)):
            box(m, "Track_" + tag, (x, height + 0.005, -length / 2 + 0.35 + i * 0.22) if -length / 2 + 0.35 + i * 0.22 < length / 2 - 0.3 else (x, height, 0), (0.52, 0.035, 0.09), "dark", 0.004)
        for z in (-length / 2 + 0.45, 0, length / 2 - 0.45):
            cylinder(m, "Track_" + tag, (x + side * 0.24, height / 2, z), height * 0.3, 0.05, "grey")

def excavator():
    m = Model("excavator", "land")
    tracks(m, 2.1, 4.0)
    box(m, "Body", (0, 0.95, 0), (2.0, 0.25, 1.7), "dark")
    hull(m, "Body", [(-0.7, 2.4, 1.1, 2.0), (1.9, 2.4, 1.1, 2.1), (2.25, 2.1, 1.2, 1.9)], "yellow", 0.2)
    hull(m, "Body", [(-0.9, 0.95, 1.95, 3.15), (0.45, 0.95, 1.95, 3.15)], "yellow", 0.08, -0.62)
    for x, z, w, d in ((-0.62, -0.915, 0.82, 0.02), (-1.105, -0.22, 0.02, 1.12)):
        box(m, "Glass_F" if d < 0.1 else "Glass_FL", (x, 2.62, z), (w, 0.82, d), "glass", 0.001)
    beam(m, "Extra", (0.3, 1.8, -0.6), (0.3, 4.0, -2.5), 0.38, "yellow")
    beam(m, "Extra", (0.3, 4.0, -2.5), (0.3, 1.7, -4.0), 0.28, "yellow")
    beam(m, "Extra", (0.3, 1.9, -0.95), (0.3, 3.1, -1.9), 0.13, "chrome")
    beam(m, "Extra", (0.3, 4.15, -2.6), (0.3, 3.1, -3.4), 0.11, "chrome")
    hull(m, "Extra", [(-4.55, 1.0, 0.85, 1.25), (-4.0, 1.0, 0.8, 1.85), (-3.6, 1.0, 1.25, 1.85)], "grey", 0.06, 0.3)
    for i in range(4):
        box(m, "Extra", (-0.05 + i * 0.24, 0.92, -4.68), (0.09, 0.09, 0.3), "chrome")
    cylinder(m, "Body", (0.8, 2.4, 1.4), 0.1, 0.8, "dark", axis="y")
    lamps(m, 2.4, -0.72, 2.26, 1.85, 1.6)
    m.save()

def bulldozer():
    m = Model("bulldozer", "land")
    tracks(m, 2.0, 4.2, 0.95)
    hull(m, "Body", [(-2.0, 1.2, 0.8, 1.75), (-0.5, 1.4, 0.8, 1.95), (1.8, 1.7, 0.8, 1.6)], "yellow", 0.15)
    hull(m, "Body", [(-0.2, 1.5, 2.95, 3.1), (1.5, 1.5, 2.95, 3.1)], "yellow", 0.05)
    for x in (-0.68, 0.68):
        for z in (-0.12, 1.4):
            beam(m, "Body", (x, 1.7, z), (x, 2.98, z), 0.09, "dark")
    box(m, "Glass_F", (0, 2.45, -0.14), (1.28, 0.9, 0.02), "glass", 0.001)
    cylinder(m, "Body", (0.4, 2.3, -0.8), 0.11, 1.0, "dark", axis="y")
    hull(m, "Extra", [(-3.0, 3.4, 0.1, 1.55), (-2.75, 3.3, 0.25, 1.4)], "yellow", 0.12)
    box(m, "Extra", (0, 0.15, -3.02), (3.42, 0.14, 0.08), "chrome")
    for x in (-1.3, 1.3):
        beam(m, "Extra", (x * 0.8, 0.7, -0.3), (x, 0.7, -2.8), 0.16, "grey")
    lamps(m, 1.6, -2.02, 1.82, 1.55, 1.35)
    m.save()

def crane():
    def body(m, a, b, w):
        box(m, "Body", (0, 1.35, (a + b) / 2), (w, 0.4, b - a), "yellow")
        cylinder(m, "Body", (0, 1.75, b - 1.9), 0.8, 0.4, "dark", axis="y")
        hull(m, "Body", [(b - 2.6, w * 0.8, 1.95, 2.7), (b - 0.6, w * 0.8, 1.95, 2.7)], "yellow", 0.15)
        beam(m, "Extra", (0, 2.6, b - 1.2), (0, 3.6, a - 2.6), 0.42, "yellow")
        beam(m, "Extra", (0, 3.6, a - 2.6), (0, 3.95, a - 4.2), 0.3, "yellow")
        beam(m, "Extra", (0, 2.3, b - 2.2), (0, 3.05, b - 4.2), 0.18, "chrome")
        beam(m, "Extra", (0, 3.92, a - 4.2), (0, 2.2, a - 4.2), 0.03, "dark")
        box(m, "Extra", (0, 2.1, a - 4.2), (0.3, 0.3, 0.2), "dark")
        for side in (-1, 1):
            for z in (a + 0.3, b - 0.3):
                box(m, "Body", (side * (w / 2 + 0.05), 1.15, z), (0.25, 0.3, 0.35), "dark")
    truck("crane", "yellow", 8.6, body, axles=(1, 1), height=2.9)

# ------------------------------------------------------------------- boats

def boat_hull(m, length, width, depth, paint, keel="dark", bow=0.35):
    """Sits with the waterline at y = 0."""
    f, r = -length / 2, length / 2
    def cross(share, low, high):
        w = width * share / 2
        return [(-w * 0.35, low), (w * 0.35, low), (w * 0.85, low * 0.4), (w, 0.08), (w * 1.02, high), (-w * 1.02, high), (-w, 0.08), (-w * 0.85, low * 0.4)]
    stations = [(f, cross(0.04, -depth * 0.2, depth * 0.85)), (f + length * bow * 0.45, cross(0.62, -depth * 0.8, depth * 0.72)),
                (f + length * bow, cross(0.94, -depth, depth * 0.62)), (f + length * 0.72, cross(1.0, -depth, depth * 0.6)), (r, cross(0.88, -depth * 0.8, depth * 0.6))]
    loft(m, "Body", stations, paint)
    loft(m, "Body", [(z, [(x * 1.015, y) for x, y in ((p[5][0], p[5][1] + 0.01), (p[4][0], p[4][1] + 0.01), (p[4][0], p[4][1] + 0.09), (p[5][0], p[5][1] + 0.09))]) for z, p in stations], keel)

def cabin(m, part, z0, z1, width, y0, y1, paint, windows=4):
    hull(m, part, [(z0, width * 0.92, y0, y1, width * 0.82), (z0 + 0.4, width, y0, y1, width * 0.9), (z1, width, y0, y1, width * 0.9)], paint, 0.1)
    step = (z1 - z0 - 0.6) / windows
    for side, tag in ((-1, "L"), (1, "R")):
        for i in range(windows):
            box(m, "Glass_%s%d" % (tag, i), (side * (width * 0.475 + 0.012), y0 + (y1 - y0) * 0.6, z0 + 0.5 + step * (i + 0.5)), (0.015, (y1 - y0) * 0.38, step * 0.78), "glass", 0.001)
    box(m, "Glass_F", (0, y0 + (y1 - y0) * 0.62, z0 - 0.012), (width * 0.74, (y1 - y0) * 0.36, 0.02), "glass", 0.001)

def railing(m, z0, z1, width, y):
    for side in (-1, 1):
        x = side * width / 2
        beam(m, "Extra", (x, y + 0.9, z0), (x, y + 0.9, z1), 0.05, "chrome")
        for i in range(int((z1 - z0) / 1.2) + 1):
            beam(m, "Extra", (x, y, z0 + i * 1.2), (x, y + 0.9, z0 + i * 1.2), 0.035, "chrome")

def outboard(m, z, y):
    box(m, "Extra", (0, y + 0.25, z + 0.18), (0.4, 0.45, 0.35), "dark", 0.1)
    beam(m, "Extra", (0, y + 0.1, z + 0.18), (0, y - 0.55, z + 0.22), 0.11, "dark")

def boats():
    m = Model("speedboat", "water")
    boat_hull(m, 6.4, 2.3, 0.5, "white", "red")
    box(m, "Body", (0, 0.34, 0.6), (1.9, 0.06, 3.6), "grey")
    hull(m, "Body", [(-1.9, 1.3, 0.34, 0.42), (-0.9, 1.9, 0.34, 0.68)], "white", 0.05)
    quad(m, "Glass_F", [(-0.85, 0.66, -0.92), (0.85, 0.66, -0.92), (0.7, 1.12, -0.55), (-0.7, 1.12, -0.55)], "glass")
    for x in (-0.45, 0.45):
        box(m, "Extra", (x, 0.56, 0.2), (0.5, 0.36, 0.5), "wine", 0.1)
    box(m, "Extra", (0, 0.56, 1.9), (1.6, 0.36, 0.5), "wine", 0.1)
    outboard(m, 3.2, 0.2)
    m.save()
    m = Model("fishing_boat", "water")
    boat_hull(m, 8.0, 1.7, 0.45, "wood", "yellow", bow=0.45)
    for i, colour in enumerate(("skyblue", "red", "green", "yellow")):
        box(m, "Extra", (0, 0.3, -2.0 + i * 1.3), (1.45, 0.07, 0.3), colour)
    box(m, "Extra", (0.2, 0.36, 0.9), (0.8, 0.2, 0.7), "green", 0.1)
    outboard(m, 4.0, 0.15)
    m.save()
    m = Model("small_cargo_boat", "water")
    boat_hull(m, 10.0, 3.2, 0.7, "navy", "white", bow=0.3)
    box(m, "Body", (0, 0.42, 0.3), (2.7, 0.08, 7.0), "wood")
    cabin(m, "Body", 2.4, 4.4, 2.2, 0.45, 2.1, "white", 2)
    for i, colour in enumerate(("orange", "grey", "wood", "skyblue", "wine", "wood")):
        box(m, "Extra", (-0.65 + (i % 2) * 1.3, 0.85, -2.4 + (i // 2) * 1.35), (1.05, 0.8, 1.15), colour, 0.05)
    m.save()
    m = Model("patrol_boat", "water")
    boat_hull(m, 12.0, 3.4, 0.8, "grey", "dark", bow=0.4)
    box(m, "Body", (0, 0.5, 0.5), (3.0, 0.08, 9.0), "dark")
    cabin(m, "Body", -1.4, 2.4, 2.4, 0.5, 2.4, "silver", 3)
    cylinder(m, "Extra", (0, 3.0, 1.6), 0.07, 1.4, "grey", axis="y")
    box(m, "Extra", (0, 3.65, 1.6), (1.3, 0.14, 0.2), "white", 0.05)
    for x, colour in ((-0.5, "red"), (0.5, "blue")):
        box(m, "Extra", (x, 2.5, -0.4), (0.4, 0.14, 0.25), colour, 0.04)
    railing(m, -4.2, -1.8, 2.2, 0.55)
    outboard(m, 6.0, 0.25)
    m.save()
    m = Model("harbour_tug", "water")
    boat_hull(m, 11.0, 4.2, 1.0, "black", "red", bow=0.28)
    box(m, "Body", (0, 0.62, 0.2), (3.7, 0.08, 8.6), "grey")
    cabin(m, "Body", -2.4, 0.8, 2.8, 0.65, 2.5, "red", 3)
    cabin(m, "Body", -2.0, 0.2, 2.2, 2.5, 4.1, "white", 2)
    for x in (-0.55, 0.55):
        cylinder(m, "Extra", (x, 3.3, 1.5), 0.28, 1.8, "black", axis="y")
    for i in range(7):
        for side in (-1, 1):
            cylinder(m, "Extra", (side * 2.17, 0.35, -3.0 + i * 1.3), 0.38, 0.22, "rubber")
    m.save()
    m = Model("passenger_ferry", "water")
    boat_hull(m, 18.0, 5.6, 1.1, "white", "skyblue", bow=0.3)
    box(m, "Body", (0, 0.68, 0.4), (5.0, 0.1, 15.0), "grey")
    cabin(m, "Body", -4.6, 6.6, 4.4, 0.72, 2.9, "white", 8)
    box(m, "Body", (0, 2.98, 1.4), (4.8, 0.12, 11.0), "skyblue")
    cabin(m, "Body", -3.6, -1.0, 2.6, 3.04, 4.5, "white", 2)
    railing(m, -0.4, 6.6, 4.6, 3.04)
    for i in range(6):
        for x in (-1.2, 0.2, 1.6):
            box(m, "Extra", (x, 3.34, 0.3 + i * 0.95), (0.9, 0.55, 0.45), "navy", 0.08)
    m.save()
    m = Model("passenger_vessel", "water")
    boat_hull(m, 32.0, 8.4, 1.8, "navy", "red", bow=0.3)
    box(m, "Body", (0, 1.12, 0.8), (7.6, 0.1, 26.0), "grey")
    cabin(m, "Body", -8.0, 12.0, 6.8, 1.15, 3.6, "white", 12)
    cabin(m, "Body", -6.5, 9.0, 5.6, 3.6, 5.9, "white", 9)
    cabin(m, "Body", -5.5, -1.5, 4.4, 5.9, 7.7, "white", 3)
    cylinder(m, "Extra", (0, 7.2, 4.0), 0.85, 2.6, "red", axis="y")
    cylinder(m, "Extra", (0, 8.7, 4.0), 0.9, 0.45, "black", axis="y")
    railing(m, -7.0, 12.0, 7.4, 3.62)
    m.save()

# ---------------------------------------------------------------- aircraft

def fuselage(m, stations, paint, sides=18, part="Body"):
    """stations: (z, radius, centre height)."""
    loft(m, part, [(z, [(math.cos(i / sides * math.tau) * r, cy + math.sin(i / sides * math.tau) * r) for i in range(sides)]) for z, r, cy in stations], paint)

def wing(m, part, side, root, tip, chord_root, chord_tip, paint, thick=0.14):
    """root, tip: (x, y, z of the leading edge)."""
    verts = []
    for (x, y, z), chord, t in ((root, chord_root, thick), (tip, chord_tip, thick * 0.45)):
        verts += [(side * x, y, z), (side * x, y + t / 2, z + chord * 0.3), (side * x, y, z + chord), (side * x, y - t / 2, z + chord * 0.3)]
    m.add(part, verts, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (0, 3, 2, 1), (4, 5, 6, 7)], paint)

def propeller(m, name, at, radius, blades=3):
    m.part(name, at)
    cylinder(m, name, at, radius * 0.11, 0.25, "chrome", axis="z", sides=10, radius2=radius * 0.13)
    for i in range(blades):
        a = i / blades * math.tau
        beam(m, name, at, (at[0] + math.cos(a) * radius, at[1] + math.sin(a) * radius, at[2]), radius * 0.09, "dark")

def gear(m, tag, x, z, wheel_y, top_y, radius):
    beam(m, "Gear", (x, wheel_y, z), (x * 0.7, top_y, z), 0.1, "chrome")
    wheel(m, "Wheel_" + tag, x, wheel_y, z, radius, radius * 0.65, "silver")

def plane(name, paint, trim, length, radius, span, high_wing=False, props=(), jets=0, tail_up=False, windows=6, cockpit=1.0, gear_r=0.3):
    """Stands on its wheels with the ground at y = 0."""
    m = Model(name, "air")
    f, r = -length / 2, length / 2
    cy = gear_r * 2.6 + radius
    fuselage(m, [(f, radius * 0.12, cy - radius * 0.2), (f + length * 0.06, radius * 0.62, cy - radius * 0.1), (f + length * 0.16, radius, cy),
        (f + length * 0.62, radius, cy), (r - length * 0.1, radius * 0.45, cy + radius * 0.35), (r, radius * 0.12, cy + radius * 0.55)], paint)
    for side, tag in ((-1, "L"), (1, "R")):
        quad(m, "Glass_F" + tag, [(side * radius * 0.08, cy + radius * 0.88, f + length * 0.12), (side * radius * 0.72, cy + radius * 0.56, f + length * 0.125),
            (side * radius * 0.78, cy + radius * 0.66, f + length * (0.125 + 0.04 * cockpit)), (side * radius * 0.08, cy + radius * 1.01, f + length * (0.12 + 0.04 * cockpit))], "glass")
        for i in range(windows):
            z = f + length * 0.22 + i * length * 0.38 / max(1, windows - 1)
            box(m, "Glass_%s%d" % (tag, i), (side * radius * 0.985, cy + radius * 0.22, z), (0.05, min(radius * 0.3, 0.45), min(length * 0.22 / windows, 0.35)), "glass", 0.01)
        box(m, "Extra", (side * radius * 0.97, cy - radius * 0.12, 0), (0.08, radius * 0.12, length * 0.55), trim, 0.01)
    wing_y = cy + radius * 0.82 if high_wing else cy - radius * 0.55
    wing_z = -length * 0.08
    chord = span * 0.16
    for side, tag in ((-1, "L"), (1, "R")):
        sweep = chord * (0.9 if jets else 0.12)
        tip_y = wing_y + (0.0 if high_wing else span * 0.03)
        wing(m, "Wing_" + tag, side, (radius * 0.5, wing_y, wing_z), (span / 2, tip_y, wing_z + sweep), chord, chord * 0.45, paint, radius * 0.22)
        wing(m, "Aileron_" + tag, side, (span * 0.3, wing_y + 0.005, wing_z + sweep * 0.6 + chord * 0.82), (span * 0.47, tip_y + 0.005, wing_z + sweep * 0.94 + chord * 0.46), chord * 0.2, chord * 0.14, trim, radius * 0.08)
        box(m, "Light_F" + tag, (side * span / 2, tip_y, wing_z + sweep + 0.15), (0.12, 0.09, 0.22), "red" if side < 0 else "green", 0.02)
        tail_y = cy + radius * (2.4 if tail_up else 0.45)
        wing(m, "Tailplane_" + tag, side, (radius * 0.1, tail_y, r - length * 0.12), (span * 0.19, tail_y, r - length * 0.055), chord * 0.55, chord * 0.3, paint, radius * 0.14)
    # Fin and rudder, drawn as wings turned on end.
    fz, fh = r - length * 0.16, radius * 2.5
    for part, z0, z1, c0, c1, colour in (("Body", fz, fz + length * 0.1, length * 0.11, length * 0.045, trim), ("Rudder", fz + length * 0.11, fz + length * 0.145, length * 0.045, length * 0.025, paint)):
        y0, y1, t = cy + radius * 0.4, cy + radius * 0.4 + fh, radius * 0.12
        verts = []
        for y, z, c in ((y0, z0, c0), (y1, z1, c1)):
            verts += [(0, y, z), (t / 2, y, z + c * 0.3), (0, y, z + c), (-t / 2, y, z + c * 0.3)]
        m.add(part, verts, [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (0, 3, 2, 1), (4, 5, 6, 7)], colour)
    for i, x in enumerate(props):
        z = f - 0.12 if x == 0 else wing_z - chord * 0.45
        y = cy - radius * 0.15 if x == 0 else wing_y
        if x != 0:
            fuselage_at = [(z + 0.05, radius * 0.22), (z + chord * 0.9, radius * 0.3)]
            cylinder(m, "Body", (x, y, z + chord * 0.45), radius * 0.3, chord * 0.85, paint, axis="z", sides=12, radius2=radius * 0.2)
        propeller(m, "Prop_%d" % i, (x, y, z), radius * 1.35 if x == 0 else radius * 1.05)
    for i in range(jets):
        side = -1 if i % 2 == 0 else 1
        x = side * (radius + span * 0.12 * (1 + i // 2))
        y = wing_y - radius * 0.42
        cylinder(m, "Engine_%d" % i, (x, y, wing_z + chord * 0.3), radius * 0.36, chord * 0.85, trim, axis="z", radius2=radius * 0.3)
        cylinder(m, "Engine_%d" % i, (x, y, wing_z + chord * 0.3 - chord * 0.44), radius * 0.28, 0.06, "dark", axis="z")
    gear(m, "F", 0.0, f + length * 0.13, gear_r, cy - radius * 0.8, gear_r * 0.85)
    gear(m, "BL", -radius * 1.35, wing_z + chord * 0.75, gear_r, cy - radius * 0.6, gear_r)
    gear(m, "BR", radius * 1.35, wing_z + chord * 0.75, gear_r, cy - radius * 0.6, gear_r)
    m.save()

def helicopter(name, paint, trim, scale=1.0):
    m = Model(name, "air")
    s = scale
    cy = 1.55 * s
    fuselage(m, [(-2.6 * s, 0.25 * s, cy - 0.15 * s), (-2.0 * s, 0.8 * s, cy), (-0.6 * s, 1.0 * s, cy + 0.08 * s), (1.0 * s, 0.85 * s, cy + 0.1 * s), (1.9 * s, 0.34 * s, cy + 0.35 * s)], paint)
    fuselage(m, [(1.7 * s, 0.34 * s, cy + 0.34 * s), (6.0 * s, 0.14 * s, cy + 0.55 * s)], paint)
    for side, tag in ((-1, "L"), (1, "R")):
        quad(m, "Glass_F" + tag, [(side * 0.06 * s, cy - 0.05 * s, -2.55 * s), (side * 0.72 * s, cy + 0.05 * s, -2.02 * s), (side * 0.8 * s, cy + 0.66 * s, -1.4 * s), (side * 0.06 * s, cy + 0.86 * s, -1.72 * s)], "glass")
        box(m, "Door_F" + tag, (side * 0.99 * s, cy, -0.5 * s), (0.05, 1.05 * s, 1.0 * s), trim)
        box(m, "Glass_B" + tag, (side * 1.01 * s, cy + 0.22 * s, -0.5 * s), (0.04, 0.5 * s, 0.8 * s), "glass", 0.01)
        beam(m, "Gear", (side * 0.95 * s, 0.07, -1.9 * s), (side * 0.95 * s, 0.07, 1.3 * s), 0.11 * s, "dark")
        for z in (-1.1, 0.6):
            beam(m, "Gear", (side * 0.95 * s, 0.07, z * s), (side * 0.55 * s, cy - 0.7 * s, z * s), 0.07 * s, "chrome")
    cylinder(m, "Body", (0, cy + 1.15 * s, 0), 0.16 * s, 0.55 * s, "dark", axis="y")
    hub = (0, cy + 1.5 * s, 0)
    m.part("Rotor", hub)
    cylinder(m, "Rotor", hub, 0.22 * s, 0.14 * s, "chrome", axis="y")
    for i in range(4):
        a = i / 4 * math.tau
        beam(m, "Rotor", hub, (math.cos(a) * 5.0 * s, hub[1], math.sin(a) * 5.0 * s), 0.05, "dark")
        beam(m, "Rotor", (math.cos(a) * 1.0 * s, hub[1], math.sin(a) * 1.0 * s), (math.cos(a) * 5.0 * s, hub[1] + 0.005, math.sin(a) * 5.0 * s), 0.22 * s, "dark")
    tail = (0.24 * s, cy + 0.55 * s, 5.9 * s)
    m.part("TailRotor", tail)
    for i in range(4):
        a = i / 4 * math.tau
        beam(m, "TailRotor", tail, (tail[0], tail[1] + math.cos(a) * 0.9 * s, tail[2] + math.sin(a) * 0.9 * s), 0.09 * s, "dark")
    for y1, z1 in ((1.45, 6.4), (-0.45, 6.1)):
        beam(m, "Body", (0, cy + 0.52 * s, 5.7 * s), (0, cy + (0.55 + y1) * s, z1 * s), 0.12 * s, trim)
    box(m, "Body", (0, cy + 0.5 * s, 4.7 * s), (2.0 * s, 0.07 * s, 0.45 * s), trim)
    box(m, "Light_BL", (0, cy + 2.05 * s, 6.4 * s), (0.1, 0.1, 0.1), "red")
    box(m, "Light_FL", (0, cy - 0.72 * s, -2.0 * s), (0.25, 0.1, 0.15), "head")
    m.save()

# ---------------------------------------------------------------- the fleet

def fleet():
    car("sedan", "silver", 4.6, 1.82, 1.45, 0.34, 2.75)
    car("hatchback", "red", 3.9, 1.72, 1.52, 0.32, 2.5, bonnet=0.9, cabin_back=0.92, boot=1.05)
    car("suv", "navy", 4.7, 1.93, 1.82, 0.4, 2.8, nose=0.85, cabin_back=0.9, boot=1.05, ground=0.32)
    car("luxury_suv", "black", 5.0, 2.02, 1.9, 0.43, 3.0, nose=0.9, bonnet=1.3, cabin_back=0.93, boot=1.05, ground=0.32)
    car("sports_car", "orange", 4.45, 1.96, 1.22, 0.36, 2.7, nose=0.55, bonnet=1.5, cabin_back=0.3, boot=0.95, ground=0.14)
    car("luxury_saloon", "wine", 5.2, 1.92, 1.48, 0.37, 3.15, bonnet=1.45, boot=0.85)
    car("family_mpv", "grey", 4.85, 1.9, 1.78, 0.36, 2.9, nose=0.8, bonnet=0.95, cabin_back=0.95, boot=1.05, ground=0.24)
    pickup("pickup", "white")
    car("lagos_taxi", "yellow", 4.5, 1.8, 1.47, 0.33, 2.65, extras=both(stripes("black", 0.55), roof_sign("black")))
    car("ride_hail_taxi", "white", 4.55, 1.8, 1.46, 0.33, 2.7, extras=roof_sign("green"))
    car("police_patrol", "navy", 4.75, 1.88, 1.6, 0.37, 2.85, extras=both(stripes("white"), police_bar))
    car("frsc_patrol", "white", 4.7, 1.93, 1.82, 0.4, 2.8, nose=0.85, cabin_back=0.9, boot=1.05, ground=0.32, extras=both(stripes("orange"), lambda m, d: beacon(m, d, d["roof_front"] + 0.4)))
    pickup("security_pickup", "black", both(lambda m, d: beacon(m, d, d["roof_front"] + 0.3, 0.9), stripes("amber")))
    pickup("road_maintenance", "orange", both(stripes("white"), lambda m, d: beacon(m, d, d["roof_front"] + 0.3, 0.8)))
    make_bus("danfo", "yellow", 4.7, 1.82, 2.2, 0.36, 0.42, nose=0.35, windows=4, band="black", roof_load=True, door_open=True)
    make_bus("minibus", "white", 5.3, 1.95, 2.45, 0.38, 0.44, nose=0.45, windows=5, band="skyblue")
    make_bus("passenger_van", "silver", 5.0, 1.95, 2.25, 0.37, 0.4, nose=0.8, windows=4)
    make_bus("brt_bus", "skyblue", 12.0, 2.55, 3.25, 0.5, 0.45, windows=10, band="white", double=True)
    make_bus("intercity_bus", "white", 11.5, 2.55, 3.5, 0.52, 0.55, windows=9, band="wine")
    make_bus("ambulance", "white", 5.4, 1.98, 2.55, 0.38, 0.46, nose=0.75, windows=3, band="red",
             extras=lambda m, d: (beacon(m, d, d["roof_front"]), [box(m, "Extra", (s * (d["width"] / 2 + 0.02), 1.55, 1.2), (0.012, w, h), "red", 0.001) for s in (-1, 1) for w, h in ((0.5, 0.16), (0.16, 0.5))]))
    make_bus("military_transport", "olive", 6.6, 2.4, 2.9, 0.55, 0.8, nose=1.2, windows=4)
    keke()
    okada("okada", "red")
    okada("delivery_bike", "black", "orange")
    truck("flatbed_truck", "skyblue", 7.6, flatbed, axles=(1,))
    truck("box_truck", "white", 7.4, boxed("white", "orange"), axles=(1,))
    truck("tanker", "green", 9.5, tank("silver"), axles=(1, 1))
    lorry()
    truck("refuse_truck", "white", 8.0, refuse, axles=(1, 1))
    truck("tow_truck", "yellow", 7.2, tow, axles=(1,))
    truck("tipper_truck", "orange", 7.4, tipper, axles=(1, 1))
    truck("fire_engine", "red", 8.4, fire_body, axles=(1, 1))
    excavator()
    bulldozer()
    crane()
    boats()
    helicopter("helicopter", "white", "skyblue")
    helicopter("police_helicopter", "navy", "white", 1.05)
    plane("propeller_plane", "white", "red", 8.2, 0.68, 11.0, high_wing=True, props=(0,), windows=3, cockpit=1.6)
    plane("training_plane", "yellow", "navy", 7.2, 0.6, 9.8, props=(0,), windows=2, cockpit=2.2)
    plane("private_jet", "white", "navy", 16.0, 0.95, 14.0, jets=2, tail_up=True, windows=6, gear_r=0.36)
    plane("airliner", "white", "green", 34.0, 2.0, 32.0, jets=2, windows=20, gear_r=0.65)
    plane("cargo_plane", "silver", "orange", 30.0, 2.35, 34.0, high_wing=True, jets=4, tail_up=True, windows=3, gear_r=0.65)
    plane("military_transport_plane", "olive", "dark", 26.0, 2.1, 33.0, high_wing=True, props=(-10.0, -5.0, 5.0, 10.0), windows=3, gear_r=0.6)

fleet()
