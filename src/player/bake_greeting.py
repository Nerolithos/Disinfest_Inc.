"""Build an attributed, mirrored left-arm excerpt from CMU Wave Hello (141_16)."""
import json
import sys
from pathlib import Path
from bake_idle_flourish import read_bvh, tracks

source, destination = map(Path, sys.argv[1:3])
frames, dt = read_bvh(source)
first, last = 13, 105
rows = tracks(frames[first:last + 1])
sampled = []
for index in range(28):
    arm, head, _, _ = rows[round(index * (last - first) / 27)]
    # Performer uses the right arm. Flip directions into the avatar's left.
    mirrored = [(-x, y, z) for x, y, z in arm[2:4]]
    sampled.append([round(x, 5) for v in mirrored for x in v]
                   + [round(max(-0.10, min(0.10, -head[2] * 0.38)), 5)])
destination.write_text('extends RefCounted\n## CMU 141_16 Wave Hello; transformed upper-limb directions only.\n'
                       'const SOURCE_SECONDS := %.6f\nconst FRAMES := '%((last-first)*dt)
                       +json.dumps(sampled, separators=(',', ':'))+'\n')
