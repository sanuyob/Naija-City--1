"""Second half of the civilians' slimming: after slim_civilians.py.

    python3 build-inputs/pack_civilians.py FOLDER

Opaque PNG maps become JPEG, maps come down to phone sizes, and the clips are
kept in one file (Chidi) only: every civilian shares one skeleton.
"""
import io
import sys
from pathlib import Path

from PIL import Image

import json
import struct


def read(path):
    data = path.read_bytes()
    length = struct.unpack_from("<I", data, 12)[0]
    return json.loads(data[20:20 + length]), data[20 + length + 8:]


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

CLIPS_IN = "Chidi"

for path in sorted(Path(sys.argv[1]).glob("*.glb")):
    doc, blob = read(path)
    views = [blob[v.get("byteOffset", 0):][:v["byteLength"]] for v in doc["bufferViews"]]
    for image in doc.get("images", []):
        index = image["bufferView"]
        picture = Image.open(io.BytesIO(views[index]))
        name = image.get("name", "")
        limit = 768 if name.startswith("skin_") and "rough" not in name else 128 if name.startswith(("teeth", "eyelash", "eyebrow", "eyes")) else 256
        if max(picture.size) > limit:
            picture.thumbnail((limit, limit), Image.LANCZOS)
        out = io.BytesIO()
        clear = picture.mode in ("RGBA", "LA", "P") and picture.convert("RGBA").getchannel("A").getextrema()[0] < 250
        if clear:
            picture.save(out, "PNG", optimize=True)
            image["mimeType"] = "image/png"
        else:
            picture.convert("RGB").save(out, "JPEG", quality=82)
            image["mimeType"] = "image/jpeg"
        views[index] = out.getvalue()
    if path.stem != CLIPS_IN and doc.get("animations"):
        used = {s[k] for a in doc["animations"] for s in a["samplers"] for k in ("input", "output")}
        del doc["animations"]
        # Their data is emptied in place, so no index has to move.
        for accessor in used:
            view = doc["accessors"][accessor]["bufferView"]
            stride = doc["bufferViews"][view]
            views[view] = b"\0" * 4
            stride.pop("byteStride", None)
        for i in used:
            doc["accessors"][i].update({"count": 1, "byteOffset": 0, "componentType": 5126, "type": "SCALAR"})
            for key in ("min", "max", "sparse"):
                doc["accessors"][i].pop(key, None)
    write(path, doc, views)
    print(path.stem, path.stat().st_size // 1024, "KB")
