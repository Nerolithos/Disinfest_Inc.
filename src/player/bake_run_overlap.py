"""python3 bake_run_overlap.py 02_03.bvh > cmu_run.gd (CMU, subject 02)."""
import json
import sys
from pathlib import Path
from bake_idle_flourish import read_bvh, tracks

data, dt = read_bvh(Path(sys.argv[1]))
rows = tracks(data)
# Average opposite half cycles to close the take without a shoulder pop.
curve = []
for i in range(64):
    a = rows[round(34 + 94*i/64)][0]
    b = rows[round(34 + 94*((i+32)%64)/64)][0]
    curve.append([round((a[j][k]+b[(j+2)%4][k]*(-1 if k==0 else 1))/2,5)
                  for j in range(4) for k in range(3)])
print('## CMU Motion Capture Database 02_03, normalized shoulder and elbow directions.')
print('const ARMS = '+json.dumps(curve))
