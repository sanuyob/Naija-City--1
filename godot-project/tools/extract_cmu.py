#!/usr/bin/env python3
"""Cuts the parkour moves out of Carnegie Mellon motion capture (BVH) into the
small JSON file tools/retarget_ara.gd bakes onto the characters.

    git clone --depth 1 https://github.com/una-dinosauria/cmu-mocap
    python3 tools/extract_cmu.py cmu-mocap/data assets/mocap/cmu_moves.json
"""
import json
import sys
import numpy as np

# name: (capture, from second, to second)
MOVES = {
    "Backflip": ("88_01", 0.10, 1.30),
    "Side_Flip": ("90_08", 1.30, 2.40),
    "Cartwheel": ("49_07", 0.70, 2.35),
    "Dive_Roll": ("127_23", 0.25, 2.00),
    "Gap_Jump": ("127_25", 0.35, 1.40),
    "Precision_Leap": ("75_01", 0.80, 1.90),
    "Front_Handspring": ("90_14", 3.75, 5.30),
    "Dismount": ("82_02", 9.90, 11.20),
    "Shoulder_Roll": ("128_10", 0.30, 2.00),
}
# capture joint -> character bone
BONES = {"Hips": "Hips", "LowerBack": "Spine", "Spine": "Spine1", "Spine1": "Spine2", "Neck1": "Neck", "Head": "Head"}
for side in ("Left", "Right"):
    for bone in ("Shoulder", "Arm", "ForeArm", "Hand", "UpLeg", "Leg", "Foot", "ToeBase"):
        BONES[side + bone] = side + bone
# The direction each bone points in, as (from joint, to joint) in the rest pose.
AIMS = {"LowerBack": "Spine", "Spine": "Spine1", "Spine1": "Neck1", "Neck1": "Head"}
for side in ("Left", "Right"):
    AIMS.update({side + "Shoulder": side + "Arm", side + "Arm": side + "ForeArm", side + "ForeArm": side + "Hand",
                 side + "UpLeg": side + "Leg", side + "Leg": side + "Foot", side + "Foot": side + "ToeBase"})
FPS = 30.0


def load(path):
    tok = open(path).read().split()
    i, names, parents, offsets, channels, stack, end = 0, [], [], [], [], [], False
    while tok[i] != "MOTION":
        t = tok[i]
        if t in ("ROOT", "JOINT"):
            names.append(tok[i + 1])
            parents.append(stack[-1] if stack else -1)
            offsets.append(np.zeros(3))
            channels.append([])
            i += 2
        elif t == "End":
            end, i = True, i + 2
        elif t == "{":
            if not end:
                stack.append(len(names) - 1)
            i += 1
        elif t == "}":
            if end:
                end = False
            else:
                stack.pop()
            i += 1
        elif t == "OFFSET":
            if not end:
                offsets[-1] = np.array([float(x) for x in tok[i + 1:i + 4]])
            i += 4
        elif t == "CHANNELS":
            n = int(tok[i + 1])
            channels[-1] = tok[i + 2:i + 2 + n]
            i += 2 + n
        else:
            i += 1
    count, step = int(tok[i + 2]), float(tok[i + 5])
    data = np.array(tok[i + 6:], float).reshape(count, -1)
    return names, parents, offsets, channels, data, step


def turn(axis, angle):
    k = "XYZ".index(axis)
    u, v = (k + 1) % 3, (k + 2) % 3
    m = np.zeros((len(angle), 3, 3))
    m[:, k, k] = 1
    m[:, u, u] = m[:, v, v] = np.cos(angle)
    m[:, v, u] = np.sin(angle)
    m[:, u, v] = -np.sin(angle)
    return m


def solve(names, parents, offsets, channels, data):
    n, column, basis, place = len(data), 0, [], []
    for j in range(len(names)):
        r, t = np.tile(np.eye(3), (n, 1, 1)), np.tile(offsets[j], (n, 1))
        for channel in channels[j]:
            values = data[:, column]
            column += 1
            if channel.endswith("position"):
                t[:, "XYZ".index(channel[0])] = values
            else:
                r = r @ turn(channel[0], np.radians(values))
        p = parents[j]
        basis.append(r if p < 0 else basis[p] @ r)
        place.append(t if p < 0 else place[p] + np.einsum("nij,nj->ni", basis[p], t))
    return np.stack(basis, 1), np.stack(place, 1)


def quaternion(m):
    w = np.sqrt(max(0.0, 1 + m[0, 0] + m[1, 1] + m[2, 2])) / 2
    x = np.sqrt(max(0.0, 1 + m[0, 0] - m[1, 1] - m[2, 2])) / 2
    y = np.sqrt(max(0.0, 1 - m[0, 0] + m[1, 1] - m[2, 2])) / 2
    z = np.sqrt(max(0.0, 1 - m[0, 0] - m[1, 1] + m[2, 2])) / 2
    x = np.copysign(x, m[2, 1] - m[1, 2])
    y = np.copysign(y, m[0, 2] - m[2, 0])
    z = np.copysign(z, m[1, 0] - m[0, 1])
    return [round(float(v), 4) for v in (x, y, z, w)]


def main(source, out):
    result = {"fps": FPS, "bones": list(BONES.values()), "aims": {}, "moves": {}}
    for name, (capture, start, stop) in MOVES.items():
        subject = capture.split("_")[0].zfill(3)
        names, parents, offsets, channels, data, step = load(f"{source}/{subject}/{capture}.bvh")
        index = {n: i for i, n in enumerate(names)}
        # Frame one of this conversion is a T pose; the rest pose is all zeros.
        _, rest = solve(names, parents, offsets, channels, np.zeros((1, data.shape[1])))
        toes = [index["LeftToeBase"], index["RightToeBase"]]
        result["aims"] = {BONES[a]: [round(float(v), 4) for v in rest[0, index[b]] - rest[0, index[a]]] for a, b in AIMS.items()}
        result["rest_hips"] = round(float(rest[0, 0, 1] - rest[0, toes, 1].min()), 4)
        basis, place = solve(names, parents, offsets, channels, data[1:])
        floor = np.percentile(place[:, toes, 1].min(axis=1), 5)
        frames = np.arange(int(start / step), min(len(basis), int(stop / step)), 1 / (step * FPS)).astype(int)
        first = frames[0]
        travel = place[frames[-1], 0] - place[first, 0]
        if np.hypot(travel[0], travel[2]) < 12.0:
            left = place[first, index["LeftUpLeg"]] - place[first, index["RightUpLeg"]]
            travel = np.cross(left, [0, 1, 0])
        yaw = -np.arctan2(travel[0], travel[2])
        face = turn("Y", np.array([yaw]))[0]
        poses = []
        for f in frames:
            pose = [quaternion(face @ basis[f, index[joint]]) for joint in BONES]
            poses.append({"h": round(float(place[f, 0, 1] - floor), 3), "q": pose})
        result["moves"][name] = poses
        print(f"{name}: {capture} {start}-{stop}s, {len(poses)} frames")
    json.dump(result, open(out, "w"), separators=(",", ":"))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
