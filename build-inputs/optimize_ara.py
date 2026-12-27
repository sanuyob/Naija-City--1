"""Makes the Ara character GLBs light enough for a phone, without touching looks.

    python3 build-inputs/optimize_ara.py FOLDER_WITH_GLBS

* face parts and body become two meshes, so blend shapes are stored only for
  the face instead of being padded across every piece of clothing;
* speech shapes and animation clips the game never plays are dropped;
* half of the beard's hair cards are removed on the two heavy beards;
* mouth maps go to 256, eyes and fabric bumps to 512 (256 on enemies).
  Skin stays at 2048.
Safe to run twice.
"""
import io
import json
import struct
import sys
from pathlib import Path

from PIL import Image

CLIPS = {
    "Idle", "Walk", "Run", "Walk backwards", "Jump (in air)", "Jump land", "Fighting stance",
    "Block (unarmed)", "Knockdown", "Rifle idle (low ready)", "Rifle aim idle", "Rifle fire (single)",
    "Rifle reload", "Rifle run", "Rifle sprint", "Rifle hit from front", "Rifle death (fall forward)",
    "Crouch aim idle", "Strafe left", "Strafe right", "Rifle walk (aiming)", "Rifle walk back (aiming)",
    "Rifle strafe left (aiming)", "Rifle strafe right (aiming)", "Side dodge left", "Side dodge right",
    "Fall", "Stumble and recover", "Hit from front", "Hit from back", "Hit from left", "Hit from right",
    "Rifle hit from back", "Rifle death (fall backward)",
    "Crouch walk (aiming)", "Get up (from back)", "Get up (from front)", "Punch combo (jab, cross, hook)",
}
FACE = ("Skin", "Eyes", "Eyebrows", "Eyelashes", "Teeth", "Tongue")
HERO_SHAPES = ["eyeBlinkLeft", "eyeBlinkRight", "eyeWideLeft", "eyeWideRight", "eyeSquintLeft", "eyeSquintRight",
               "browDownLeft", "browDownRight", "browInnerUp", "jawOpen", "mouthSmile", "mouthFrown", "mouthPress"]
ENEMY_SHAPES = ["eyeBlinkLeft", "eyeBlinkRight", "browDownLeft", "browDownRight", "jawOpen", "mouthFrown"]
SMALL_MAPS = ("teeth_", "tongue_")  # hidden inside the mouth


def read(path):
    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    doc = json.loads(data[20:20 + length])
    return doc, data[20 + length + 8:]


def write(path, doc, views):
    blob = bytearray()
    for view, payload in zip(doc["bufferViews"], views):
        blob += b"\0" * (-len(blob) % 4)
        view["byteOffset"], view["byteLength"], view["buffer"] = len(blob), len(payload), 0
        blob += payload
    blob += b"\0" * (-len(blob) % 4)
    doc["buffers"] = [{"byteLength": len(blob)}]
    text = json.dumps(doc, separators=(",", ":")).encode()
    text += b" " * (-len(text) % 4)
    out = struct.pack("<III", 0x46546C67, 2, 28 + len(text) + len(blob))
    out += struct.pack("<II", len(text), 0x4E4F534A) + text
    out += struct.pack("<II", len(blob), 0x004E4942) + bytes(blob)
    path.write_bytes(out)


def thin_hair(doc, views, prim):
    """Beards are thousands of six-triangle cards; every second one is enough."""
    accessor = doc["accessors"][prim["indices"]]
    code = {5123: "H", 5125: "I"}[accessor["componentType"]]
    start = accessor.get("byteOffset", 0)
    ids = struct.unpack_from(f"<{accessor['count']}{code}", views[accessor["bufferView"]], start)
    if len(ids) // 3 < 8000:
        return
    parent = {}

    def root(i):
        while parent.setdefault(i, i) != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for t in range(0, len(ids), 3):
        parent[root(ids[t])] = root(ids[t + 1])
        parent[root(ids[t + 2])] = root(ids[t + 1])
    cards = {}
    for t in range(0, len(ids), 3):
        cards.setdefault(root(ids[t]), []).extend(ids[t:t + 3])
    kept = [i for n, card in enumerate(cards.values()) if n % 2 == 0 for i in card]
    doc["bufferViews"].append({"buffer": 0, "byteLength": 0, "target": 34963})
    views.append(struct.pack(f"<{len(kept)}{code}", *kept))
    doc["accessors"].append({"bufferView": len(views) - 1, "componentType": accessor["componentType"], "count": len(kept), "type": "SCALAR"})
    prim["indices"] = len(doc["accessors"]) - 1


def merge_colours(doc, views, primitives):
    """Parts that differ only in plain colour become one draw call: the colour
    moves into the vertices and every other material setting is unchanged."""
    groups = {}
    for prim in primitives:
        material = json.loads(json.dumps(doc["materials"][prim["material"]]))
        material.pop("name")
        material.get("pbrMetallicRoughness", {}).pop("baseColorFactor", None)
        groups.setdefault(json.dumps(material, sort_keys=True), []).append(prim)

    def indices(prim):
        accessor = doc["accessors"][prim["indices"]]
        code = {5123: "H", 5125: "I"}[accessor["componentType"]]
        return struct.unpack_from(f"<{accessor['count']}{code}", views[accessor["bufferView"]], accessor.get("byteOffset", 0))

    def add(data, component, count, kind, target, **extra):
        views.append(data)
        doc["bufferViews"].append({"buffer": 0, "byteLength": 0, "target": target})
        doc["accessors"].append(dict(bufferView=len(views) - 1, componentType=component, count=count, type=kind, **extra))
        return len(doc["accessors"]) - 1

    merged = []
    for group in groups.values():
        if len(group) == 1:
            merged.append(group[0])
            continue
        total = doc["accessors"][group[0]["attributes"]["POSITION"]]["count"]
        colours = [65535] * (total * 4)
        owner, joined = {}, []
        for prim in group:
            material = doc["materials"][prim["material"]]
            factor = material.get("pbrMetallicRoughness", {}).get("baseColorFactor", [1, 1, 1, 1])
            for i in indices(prim):
                if owner.setdefault(i, factor) != factor:
                    sys.exit("two colours share a vertex; refusing to merge")
                colours[i * 4:i * 4 + 4] = [round(min(max(c, 0), 1) * 65535) for c in factor]
                joined.append(i)
        first = doc["materials"][group[0]["material"]]
        first.get("pbrMetallicRoughness", {}).pop("baseColorFactor", None)
        one = dict(group[0], attributes=dict(group[0]["attributes"]))
        one["indices"] = add(struct.pack(f"<{len(joined)}I", *joined), 5125, len(joined), "SCALAR", 34963)
        one["attributes"]["COLOR_0"] = add(struct.pack(f"<{total * 4}H", *colours), 5123, total, "VEC4", 34962, normalized=True)
        merged.append(one)
    return merged


def optimise(path):
    doc, blob = read(path)
    if doc.get("asset", {}).get("extras", {}).get("phoneOptimised"):
        return
    views = [blob[v.get("byteOffset", 0):v.get("byteOffset", 0) + v["byteLength"]] for v in doc["bufferViews"]]

    doc["animations"] = [a for a in doc["animations"] if a["name"] in CLIPS]
    missing = CLIPS - {a["name"] for a in doc["animations"]}
    if missing:
        sys.exit(f"{path.name}: clips missing: {sorted(missing)}")

    mesh = doc["meshes"][0]
    names = mesh["extras"]["targetNames"]
    wanted = HERO_SHAPES if path.stem == "Mija" else ENEMY_SHAPES
    keep = [names.index(n) for n in wanted]
    face, body = [], []
    for prim in mesh["primitives"]:
        if doc["materials"][prim["material"]]["name"] == "Beard":
            thin_hair(doc, views, prim)
        if doc["materials"][prim["material"]]["name"].startswith(FACE):
            prim["targets"] = [prim["targets"][i] for i in keep]
            face.append(prim)
        else:
            prim.pop("targets", None)
            body.append(prim)
    body = merge_colours(doc, views, body)
    doc["meshes"] = [
        {"name": "Body", "primitives": body},
        {"name": "Face", "primitives": face, "extras": {"targetNames": wanted}, "weights": [0.0] * len(wanted)},
    ]
    index, node = next((i, n) for i, n in enumerate(doc["nodes"]) if n.get("mesh") == 0)
    node.pop("weights", None)
    node["name"] = "Body"
    twin = dict(node, name="Face", mesh=1)
    twin.pop("children", None)
    doc["nodes"].append(twin)
    for parent in doc["scenes"][0]["nodes"], *(n.get("children", []) for n in doc["nodes"]):
        if index in parent:
            parent.append(len(doc["nodes"]) - 1)
            break

    for image in doc["images"]:
        name = image["name"]
        if name.startswith(SMALL_MAPS):
            limit = 256
        elif name.startswith("eyes_") or name.startswith("look_"):
            limit = 512
        elif name.startswith("gen_") and name.endswith("_n"):
            limit = 512 if path.stem == "Mija" else 256  # cloth bumps only
        else:
            continue
        picture = Image.open(io.BytesIO(views[image["bufferView"]]))
        if picture.width > limit:
            out = io.BytesIO()
            picture.resize((limit, limit), Image.LANCZOS).save(out, "PNG" if image["mimeType"] == "image/png" else "JPEG", quality=92)
            views[image["bufferView"]] = out.getvalue()

    # Throw away whatever nothing points at any more.
    used_accessors = set()
    for m in doc["meshes"]:
        for prim in m["primitives"]:
            used_accessors.update(prim["attributes"].values())
            used_accessors.add(prim["indices"])
            for target in prim.get("targets", []):
                used_accessors.update(target.values())
    for animation in doc["animations"]:
        # Faces are driven by the game, not by the body clips.
        animation["channels"] = [c for c in animation["channels"] if c["target"]["path"] != "weights"]
        used = sorted({c["sampler"] for c in animation["channels"]})
        for channel in animation["channels"]:
            channel["sampler"] = used.index(channel["sampler"])
        animation["samplers"] = [animation["samplers"][i] for i in used]
        for sampler in animation["samplers"]:
            used_accessors.update((sampler["input"], sampler["output"]))
    used_accessors.update(s["inverseBindMatrices"] for s in doc["skins"])
    accessor_map = {old: new for new, old in enumerate(sorted(used_accessors))}
    doc["accessors"] = [doc["accessors"][i] for i in sorted(used_accessors)]
    for m in doc["meshes"]:
        for prim in m["primitives"]:
            prim["attributes"] = {k: accessor_map[v] for k, v in prim["attributes"].items()}
            prim["indices"] = accessor_map[prim["indices"]]
            prim["targets"] = [{k: accessor_map[v] for k, v in t.items()} for t in prim.get("targets", [])]
            if not prim["targets"]:
                del prim["targets"]
    for animation in doc["animations"]:
        for sampler in animation["samplers"]:
            sampler["input"], sampler["output"] = accessor_map[sampler["input"]], accessor_map[sampler["output"]]
    for skin in doc["skins"]:
        skin["inverseBindMatrices"] = accessor_map[skin["inverseBindMatrices"]]

    holders = []
    for accessor in doc["accessors"]:
        if "bufferView" in accessor:
            holders.append(accessor)
        if "sparse" in accessor:
            holders += [accessor["sparse"]["indices"], accessor["sparse"]["values"]]
    holders += doc["images"]
    order = sorted({h["bufferView"] for h in holders})
    view_map = {old: new for new, old in enumerate(order)}
    for holder in holders:
        holder["bufferView"] = view_map[holder["bufferView"]]
    doc["bufferViews"] = [doc["bufferViews"][i] for i in order]
    doc["asset"].setdefault("extras", {})["phoneOptimised"] = True
    before = path.stat().st_size
    write(path, doc, [views[i] for i in order])
    print(f"{path.name}: {before / 1e6:.1f} MB -> {path.stat().st_size / 1e6:.1f} MB")


for file in sorted(Path(sys.argv[1]).glob("*.glb")):
    optimise(file)
