#!/usr/bin/env python3
"""Convert the supplied, self-contained VRM 1.0 avatar to ordinary Godot glTF.

Only non-glTF VRM metadata and material extensions are stripped. The humanoid
skinning/bind poses, POSITION/NORMAL morphs and embedded textures stay intact.
Never writes back to the source. From the game directory:
  python3 src/world/prepare_frontdesk.py ../frontdesk.vrm assets/characters/frontdesk-avatar.glb
"""
import argparse
import json
from pathlib import Path
import struct

HEADER = struct.Struct("<4sII")
CHUNK = struct.Struct("<I4s")
NR_MORPHS = {"Fcl_MTH_" + x for x in ("A", "I", "U", "E", "O")}
REQUIRES_RIG = {"J_Bip_C_Head", "J_Bip_C_Chest", "J_Bip_R_UpperArm", "J_Bip_R_LowerArm", "J_Bip_R_Hand"}
def strip_extensions(value):
    if isinstance(value, dict):
        for key in ("extensions", "extensionsUsed", "extensionsRequired"):
            if key in value:
                items = value[key]
                if isinstance(items, dict):
                    value[key] = {k: v for k, v in items.items() if not k.startswith(("VRM", "VRMC_"))}
                else:
                    value[key] = [x for x in items if not x.startswith(("VRM", "VRMC_"))]
                if not value[key]:
                    del value[key]
        for item in value.values():
            strip_extensions(item)
    elif isinstance(value, list):
        for item in value:
            strip_extensions(item)

def convert(source, destination):
    if source.resolve() == destination.resolve():
        raise ValueError("refusing to modify original avatar")
    raw = source.read_bytes()
    if HEADER.unpack_from(raw) != (b"glTF", 2, len(raw)):
        raise ValueError("expected a GLB v2 container")
    jn, typ = CHUNK.unpack_from(raw, HEADER.size)
    if typ != b"JSON":
        raise ValueError("missing JSON chunk")
    doc = json.loads(raw[20:20+jn])
    nb, typ = CHUNK.unpack_from(raw, 20+jn)
    if typ != b"BIN\0" or nb != len(raw)-28-jn:
        raise ValueError("expected one fully embedded binary chunk")
    if "VRMC_vrm" not in doc.get("extensions", {}):
        raise ValueError("expected a VRM 1.0 avatar")
    names = {n.get("name", "") for n in doc["nodes"]}
    if not REQUIRES_RIG.issubset(names):
        raise ValueError("avatar lacks the expected arm/head rig")
    shapes = {n for m in doc["meshes"] for n in m.get("extras", {}).get("targetNames", [])}
    if not NR_MORPHS.issubset(shapes) or "Fcl_EYE_Close" not in shapes:
        raise ValueError("avatar lacks the expected vowel and blink shapes")
    metadata = doc["extensions"]["VRMC_vrm"].get("meta", {})
    # Preserve the source's attribution and avatar-usage terms, including
    # distinct permissions, while removing references to VRM-only features.
    doc["asset"].setdefault("extras", {})["vrmSourceAttribution"] = {
        k: v for k, v in metadata.items() if k != "thumbnailImage"
    }
    strip_extensions(doc)
    encoded = json.dumps(doc, ensure_ascii=False, separators=(",", ":")).encode()
    encoded += b" " * (-len(encoded) % 4)
    destination.write_bytes(HEADER.pack(b"glTF", 2, 28+len(encoded)+nb)
                            + CHUNK.pack(len(encoded), b"JSON") + encoded + raw[20+jn:])
    print(f"{destination}: {len(doc['skins'])} skinned group(s), {len(shapes)} morph targets, {nb:,} embedded bytes")

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    convert(args.source, args.destination)
