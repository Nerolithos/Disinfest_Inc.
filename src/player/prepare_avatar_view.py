#!/usr/bin/env python3
"""Derive the first-person forearm index view without modifying the source avatar."""
import json
from pathlib import Path
import struct
import sys

src, dst = map(Path, sys.argv[1:])
raw = src.read_bytes()
magic, version, total = struct.unpack_from("<4sII", raw)
assert (magic, version, total) == (b"glTF", 2, len(raw))
jn, jt = struct.unpack_from("<I4s", raw, 12)
assert jt == b"JSON"
doc = json.loads(raw[20:20+jn])
bn, bt = struct.unpack_from("<I4s", raw, 20+jn)
assert bt == b"BIN\0" and bn + 28 + jn == len(raw)
blob = bytearray(raw[28+jn:])
body = next(n for n in doc["nodes"] if n.get("name") == "Body" and "mesh" in n)
assert "skin" in body
mesh = doc["meshes"][body["mesh"]]
assert len(mesh["primitives"]) == 1
primitive = mesh["primitives"][0]
assert primitive.get("mode", 4) == 4 and not primitive.get("targets")

def read_accessor(index):
    a = doc["accessors"][index]
    assert "sparse" not in a
    v = doc["bufferViews"][a["bufferView"]]
    t = {5121:"B", 5123:"H", 5125:"I", 5126:"f"}[a["componentType"]]
    f = struct.Struct("<" + t * {"SCALAR":1, "VEC3":3, "VEC4":4}[a["type"]])
    stride = v.get("byteStride", f.size)
    start = v.get("byteOffset",0) + a.get("byteOffset",0)
    return [f.unpack_from(blob, start + stride*i) for i in range(a["count"])]

weights = read_accessor(primitive["attributes"]["WEIGHTS_0"])
joints = read_accessor(primitive["attributes"]["JOINTS_0"])
positions = read_accessor(primitive["attributes"]["POSITION"])
skin_names = [doc["nodes"][i].get("name","") for i in doc["skins"][body["skin"]]["joints"]]
arm_joint = [any(term in name for term in (
    "LowerArm","Hand","Thumb","Index","Middle","Ring","Little"
)) for name in skin_names]
# T-pose cutoff at the elbow: retains real rolled sleeve lining and forearms while
# excluding all torso, neck, hair and facial geometry from camera-near rendering.
arm_vertex = [abs(x) > 0.303 and sum(w for w,j in zip(ww,jj) if arm_joint[j]) > sum(ww)*0.58
              for (x,_,_),ww,jj in zip(positions,weights,joints)]
triangles = [a[0] for a in read_accessor(primitive["indices"])]
view_indices = [i for a in range(0,len(triangles),3)
                if all(arm_vertex[i] for i in triangles[a:a+3]) for i in triangles[a:a+3]]
assert 2000 < len(view_indices) < len(triangles)*0.85
assert any(positions[i][0] < 0 for i in view_indices) and any(positions[i][0] > 0 for i in view_indices)
index_data = struct.pack("<" + "H"*len(view_indices),*view_indices)
blob.extend(b"\0"*(-len(blob)%4))
v = len(doc["bufferViews"])
doc["bufferViews"].append(dict(buffer=0, byteOffset=len(blob), byteLength=len(index_data), target=34963))
blob.extend(index_data)
blob.extend(b"\0"*(-len(blob)%4))
doc["buffers"][0]["byteLength"] = len(blob)
a = len(doc["accessors"])
doc["accessors"].append(dict(bufferView=v, byteOffset=0, componentType=5123, count=len(view_indices),
                             type="SCALAR", min=[min(view_indices)], max=[max(view_indices)]))
m = len(doc["meshes"])
doc["meshes"].append(dict(name="FirstPersonHands", primitives=[dict(primitive, indices=a)]))
n = len(doc["nodes"])
doc["nodes"].append(dict(body, name="FirstPersonHands", mesh=m))
doc["scenes"][doc.get("scene",0)]["nodes"].append(n)
encoded = json.dumps(doc,ensure_ascii=False,separators=(",",":")).encode()
encoded += b" "*(-len(encoded)%4)
dst.write_bytes(struct.pack("<4sII", b"glTF",2,28+len(encoded)+len(blob))
                + struct.pack("<I4s",len(encoded),b"JSON")+encoded
                + struct.pack("<I4s",len(blob),b"BIN\0")+blob)
print(f"Prepared forearm view: {len(view_indices)//3:,} of {len(triangles)//3:,} source triangles.")

