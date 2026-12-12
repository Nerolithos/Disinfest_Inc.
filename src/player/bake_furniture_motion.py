#!/usr/bin/env python3
"""Bake CC0 Quaternius tabletop and chair motions without glTF geometry/root motion."""
from pathlib import Path
import json
import sys
sys.dont_write_bytecode = True
from bake_slide_motion import Clip, sample

FILES = dict(Safety="safetyvault", Mantle="climbup_1m", Sit="sitting_enter",
             Seated="sitting_idle_loop", Stand="sitting_exit", Sip="consume")

def main(source: Path, dest: Path):
    with dest.open("w") as out:
        print("extends RefCounted\n## CC0 Quaternius UAL 1/2; see AVATAR_MOTION.md. In-place VRoid retarget samples.", file=out)
        clips = {name: Clip(source / (key + ".glb")) for name, key in FILES.items()}
        for name, clip in clips.items():
            print("## " + name + " SHA-256: " + clip.sha, file=out)
        print("const CLIPS := {", file=out)
        for name, clip in clips.items():
            rows = sample(clip, 25)
            print(f'\t"{name}": [', file=out)
            for row in rows:
                print("\t\t" + json.dumps(row) + ",", file=out)
            print("\t],", file=out)
        print("}", file=out)

if __name__ == "__main__":
    main(Path(sys.argv[1]), Path(sys.argv[2]))
