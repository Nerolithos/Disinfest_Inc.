#!/usr/bin/env python3
"""Set texture caps in a disposable Godot Web build checkout."""
from pathlib import Path
import re
import sys
root=Path(sys.argv[1])
changes=0
for p in (root/"assets").rglob("*.import"):
    s=p.read_text()
    if 'importer="texture"' not in s:
        continue
    rel=p.relative_to(root).as_posix().lower()
    cap=512 if "/models/" in rel else 1024
    if any(s in rel for s in ("/backgrounds/","greenhouse","projection","street","sky")):
        cap=1024
    def capped(m):
        before=int(m[1]); return "process/size_limit="+str(min(before,cap) if before else cap)
    result, found=re.subn(r"(?m)^process/size_limit=(\d+)$", capped, s)
    if not found:
        result=s.rstrip()+f"\nprocess/size_limit={cap}\n"
    if s!=result:
        p.write_text(result)
        changes+=1
print(f"Web texture caps applied to {changes} import settings.")
