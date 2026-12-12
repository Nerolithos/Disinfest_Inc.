#!/usr/bin/env python3
"""Extract elbow-pole and upper-body motion from Godot's CC BY 3.0 TPS demo.

Sample only animation channels (not the robot, props, textures or collision).
Usage: python3 src/player/bake_prop_carriage.py player.glb assets/animations/godot_tps_carriage.gd
Source: https://github.com/godotengine/tps-demo/tree/a82f15448e9b015440d3bbdf5e10801b260c4e9f/player/model
"""
from __future__ import annotations

import bisect
import json
from math import atan2, sqrt
from pathlib import Path
from struct import Struct, unpack_from
import sys

source, destination = map(Path, sys.argv[1:])
blob = source.read_bytes()
magic, version, length, js_size, js_type = unpack_from("<4s4I", blob)
assert (magic, version, length, js_type) == (b'glTF', 2, len(blob), 0x4e4f534a)
doc = json.loads(blob[20:20+js_size])
binary = memoryview(blob)[28+js_size:]
nodes = doc["nodes"]
node_ids = {n["name"]: i for i, n in enumerate(nodes)}
parents = {child: i for i, n in enumerate(nodes) for child in n.get("children", [])}


def add(a, b): return tuple(x + y for x, y in zip(a, b))
def sub(a, b): return tuple(x - y for x, y in zip(a, b))
def dot(a, b): return sum(x*y for x, y in zip(a, b))
def times(a, k): return tuple(x*k for x in a)
def unit(a): return times(a, 1/sqrt(dot(a,a)))
def mix(a, b, t): return add(times(a, 1-t), times(b, t))


def mul(a, b):
    x, y, z, w = a
    u, v, s, p = b
    return (w*u+x*p+y*s-z*v, w*v-x*s+y*p+z*u,
            w*s+x*v-y*u+z*p, w*p-x*u-y*v-z*s)


def rot(q, v):
    x, y, z, w = q
    return mul(mul(q, (*v, 0)), (-x, -y, -z, w))[:3]


def acc(i):
    a = doc["accessors"][i]
    assert a["componentType"] == 5126 and "sparse" not in a
    view = doc["bufferViews"][a["bufferView"]]
    f = Struct("<" + "f" * {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]])
    start = view.get("byteOffset", 0) + a.get("byteOffset", 0)
    return [f.unpack_from(binary, start + k * view.get("byteStride", f.size)) for k in range(a["count"])]


def tracks(name):
    a = next(x for x in doc["animations"] if x["name"] == name)
    channels = {}
    for c in a["channels"]:
        dst = c["target"]
        if dst["path"] not in ("translation", "rotation"):
            continue
        s = a["samplers"][c["sampler"]]
        assert s.get("interpolation", "LINEAR") == "LINEAR"
        channels[dst["node"], dst["path"]] = ([t[0] for t in acc(s["input"])], acc(s["output"]))
    return channels, max(t[-1] for t, _ in channels.values())


def pose(channels, t):
    cache = {}

    def part(i, name, fallback):
        pair = channels.get((i, name))
        if pair is None:
            return nodes[i].get(name, fallback)
        key, values = pair
        j = bisect.bisect_right(key, t)
        if j == 0 or j == len(key):
            return values[0 if j == 0 else -1]
        a, b = values[j-1], values[j]
        if name == "rotation" and dot(a, b) < 0:
            b = times(b, -1)
        result = mix(a, b, (t-key[j-1]) / (key[j]-key[j-1]))
        return unit(result) if name == "rotation" else result

    def joint(i):
        if i not in cache:
            p = part(i, "translation", (0, 0, 0))
            q = part(i, "rotation", (0, 0, 0, 1))
            if i in parents:
                origin, basis = joint(parents[i])
                p, q = add(origin, rot(basis, p)), mul(basis, q)
            cache[i] = p, q
        return cache[i]
    return lambda n: joint(node_ids[n])[0]


rest = pose({}, 0.0)
z_sign = 1.0 if sub(rest("toe.L"), rest("foot.L"))[2] > 0 else -1.0
x_sign = 1.0 if rest("upper_arm.L")[0] > rest("upper_arm.R")[0] else -1.0


def local(v):
    return (v[0] * x_sign, v[1], v[2] * z_sign)


def frame(j):
    vertical = local(sub(j("neck"), j("spine1")))
    across = local(sub(j("upper_arm.L"), j("upper_arm.R")))
    out = [atan2(vertical[2], vertical[1]), atan2(-across[2], across[0]),
           atan2(across[1], across[0])]
    for s in ("L", "R"):
        arm = j("upper_arm." + s)
        chord = unit(sub(j("hand." + s), arm))
        elbow = sub(j("forearm." + s), arm)
        out.extend(local(unit(sub(elbow, times(chord, dot(chord, elbow))))))
    return out


all_clips = {}
for key, name in [("Rest", "Idlecombatrest-cycle"), ("Walk", "walking_gun-cycle"),
                  ("Run", "running_gun-cycle"), ("Focus", "Idlecombat-cycle"),
                  ("Transfer", "Cannon_activation-noexp")]:
    curves, length = tracks(name)
    n = 32
    if key in ("Walk", "Run"):
        stride = [pose(curves,length*i/n)("foot.L")[2]*z_sign for i in range(n)]
        start = max(range(n), key=stride.__getitem__)
    else:
        start = 0
    rows = [frame(pose(curves,length*((i+start)%n)/n)) for i in range(n)]
    means = [sum(r[k] for r in rows)/n for k in range(3)]
    rows = [[round(x - (means[k] if k < 3 else 0.0),5) for k,x in enumerate(r)] for r in rows]
    all_clips[key] = {"source": name, "duration": round(length,5), "frames": rows}
    print(key, name, length, means, rows[0])
lines = ['extends RefCounted',
         '## Godot TPS demo motion assets © 2018 Juan Linietsky, Fernando Miguel Calabró (CC BY 3.0).',
         '## Modified: reduced, centered body angles and elbow poles; no source meshes or root motion.',
         '## Regenerate with src/player/bake_prop_carriage.py. See AVATAR_MOTION.md.', 'const CLIPS := {']
for role, clip in all_clips.items():
    lines.append('    "%s": {"source": "%s", "duration": %s, "frames": [' %
                 (role, clip["source"], clip["duration"]))
    lines.extend("        " + json.dumps(row,separators=(",",":")) + "," for row in clip["frames"])
    lines.append("    ]},")
lines.append("}")
destination.write_text("\n".join(lines)+"\n")
