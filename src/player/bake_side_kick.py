#!/usr/bin/env python3
"""Bake the licensed ACCAD left-leading side kick, mirrored onto the game's right leg.

Usage: bake_side_kick.py KINEMIQ_SOURCE.glb assets/animations/accad_side_kick.gd
Only numerical rig-relative samples are distributed; no source root travel or skin.
"""
import bisect
import math
import sys
from pathlib import Path

from bake_slide_motion import Clip, body, sub

clip = Clip(sys.argv[1])
rest = clip.sample(0, True)
source_length = math.dist(rest("thigh_l"), rest("calf_l")) + math.dist(rest("calf_l"), rest("foot_l"))
times = (0.00, 0.20, 0.40, 0.52, 0.72, 1.00)
source_phases = (0.15, 0.28, 0.3667, 0.403, 0.53, 0.75)
rows = []
for i in range(41):
    phase = i / 40
    at = min(len(times) - 2, max(0, bisect.bisect_right(times, phase) - 1))
    t = (phase - times[at]) / (times[at + 1] - times[at])
    original = source_phases[at] + (source_phases[at + 1] - source_phases[at]) * t
    pose = clip.sample(clip.length * original)
    lateral, lift, thrust = sub(pose("foot_l"), pose("thigh_l"))
    # Mirror the source left armature onto the character's right and
    # reorient forward extension into the side-on avatar's long axis.
    ratio = 0.73 / source_length
    body_axes = body(pose)
    clamped = lambda v: max(-0.9, min(0.9, v))
    rows.append([round(v, 5) for v in (
        thrust * ratio, lift * ratio, lateral * ratio, math.hypot(thrust, lateral) * ratio,
        clamped(body_axes[3]), clamped(-body_axes[5]),
    )])

text = (
    "extends RefCounted\n"
    "## ACCAD / The Ohio State University Open Motion Project, CC BY 3.0.\n"
    "## Left-leading side kick mirrored to the visible right leg; no source travel.\n"
    f"## Preview GLB SHA256 {clip.sha}\n"
    "const FRAMES = [\n" + "\n".join(f"\t{row}," for row in rows) + "\n]\n"
)
Path(sys.argv[2]).write_text(text)
