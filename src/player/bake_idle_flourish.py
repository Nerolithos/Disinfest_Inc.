"""Bake two attributed BVH mocap excerpts into compact Godot direction tracks.

Run with Python 3 (no Blender dependency): python3 bake_idle_flourish.py
  path/to/141_13.bvh path/to/StayStill-scratch.bvh --output staystill_idle.gd
Neither downloaded dataset nor its original skeleton is needed at runtime.
"""
import argparse
import math
import re
from pathlib import Path

I = ((1., 0., 0.), (0., 1., 0.), (0., 0., 1.))

def dot(a, b):
    return sum(x*y for x,y in zip(a,b))

def norm(v):
    return tuple(x / max(1e-8, math.sqrt(dot(v,v))) for x in v)

def sub(a,b):
    return tuple(x-y for x,y in zip(a,b))

def add(a,b):
    return tuple(x+y for x,y in zip(a,b))

def mv(m,v):
    return tuple(dot(row,v) for row in m)

def mm(a,b):
    return tuple(tuple(dot(row,col) for col in zip(*b)) for row in a)

def rot(axis, angle):
    c,s=math.cos(angle),math.sin(angle)
    return {'X': ((1,0,0),(0,c,-s),(0,s,c)),
            'Y': ((c,0,s),(0,1,0),(-s,0,c)),
            'Z': ((c,-s,0),(s,c,0),(0,0,1))}[axis]

def read_bvh(path):
    header, motion=Path(path).read_text().split("MOTION",1)
    tokens=iter(re.findall(r'[{}]|[^\s{}]+', header))
    joints=[]
    def joint(parent, name):
        i=len(joints)
        record=[parent,name,(0.,0.,0.),[]]
        joints.append(record)
        assert next(tokens) == "{"
        for t in tokens:
            if t == "}": return
            if t == "OFFSET": record[2]=tuple(float(next(tokens)) for _ in range(3))
            if t == "CHANNELS": record[3]=[next(tokens) for _ in range(int(next(tokens)))]
            if t in ("JOINT","End"): joint(i,next(tokens))
    assert next(tokens) == "HIERARCHY" and next(tokens) == "ROOT"
    joint(-1,next(tokens))
    lines=[l for l in motion.splitlines() if l.strip()]
    dt=float(lines[1].split()[-1])
    frames=[]
    for row in lines[2:]:
        values=iter(map(float,row.split()))
        world=[]
        for parent,name,offset,channels in joints:
            local=I
            off=list(offset)
            for ch in channels:
                v=next(values)
                if ch.endswith("rotation"):
                    local=mm(local,rot(ch[0],math.radians(v)))
                else:
                    off["XYZ".index(ch[0])]+=v
            gm,gp=world[parent] if parent>=0 else (I,(0,0,0))
            world.append((mm(gm,local),add(gp,mv(gm,off))))
        frames.append({j[1].lower():p for j,p in zip(joints,world)})
    return frames,dt

def parts(frame):
    keys=(["leftarm","leftforearm","lefthand","rightarm","rightforearm","righthand"]
          if "leftarm" in frame else ["lupperarm","llowerarm","lhand","rupperarm","rlowerarm","rhand"])
    return [frame[k][1] for k in keys]

def tracks(frames):
    out=[]
    rest_up=rest_forward=None
    for frame in frames:
        la,le,lh,ra,re,rh=parts(frame)
        x=norm((la[0]-ra[0],0,la[2]-ra[2]))
        # +X means performer left and +Z means front, same axes as VRoid.
        z=(-x[2],0,x[0])
        def model(v): return (dot(v,x), v[1],dot(v,z))
        dirs=[model(norm(sub(le,la))),model(norm(sub(lh,le))),
              model(norm(sub(re,ra))),model(norm(sub(rh,re)))]
        head=frame["head"]
        if rest_up is None:
            inv=tuple(zip(*head[0]))
            rest_up=mv(inv,(0,1,0))
            rest_forward=mv(inv,z)
        head_up=model(mv(head[0],rest_up))
        head_front=model(mv(head[0],rest_forward))
        angles=(math.atan2(head_up[2],head_up[1]),math.atan2(head_front[0],head_front[2]),-math.atan2(head_up[0],head_up[1]))
        out.append((dirs,angles, min(math.dist(lh,head[1]),math.dist(rh,head[1])) / max(.001,math.dist(le,lh)),
                    math.dist(lh,head[1]) < math.dist(rh,head[1])))
    return out

def sample(path, first, last, name):
    motion,dt=read_bvh(path)
    if first < 0 or last >= len(motion) or last <= first:
        raise ValueError((first,last,len(motion)))
    motion=motion[first:last+1]
    first,last=0,len(motion)-1
    rows=tracks(motion)
    if name=="Scratch" and sum(bool(row[3]) for row in rows[first:last+1]) > (last-first)/2:
        raise ValueError("scratch source must use right hand, or be mirrored before baking")
    base=rows[first][1]
    duration=(last-first)*dt
    count=math.ceil(duration*24)+1
    result=[]
    for i in range(count):
        j=round(first+i*(last-first)/(count-1))
        vectors,angles,_,_=rows[j]
        head=[max(-.45,min(.45, math.remainder(a-b,math.tau))) for a,b in zip(angles,base)]
        result.append([round(v,5) for vect in [*vectors,head] for v in vect])
    return duration,result

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("yawn")
    parser.add_argument("scratch")
    parser.add_argument("--yawn-frames", nargs=2, type=int, required=True)
    parser.add_argument("--scratch-frames", nargs=2, type=int, required=True)
    parser.add_argument("--output",type=Path,required=True)
    a=parser.parse_args()
    lines=["extends RefCounted","## Generated clips. See AVATAR_MOTION.md for source and license.", "const DATA := {"]
    for name,path,span in [("Yawn",a.yawn,a.yawn_frames),("Scratch",a.scratch,a.scratch_frames)]:
        duration,data=sample(path,*span,name)
        lines.append(f'\t"{name}": {{"duration": {duration:.5f}, "frames": [')
        lines.extend(f"\t\t{row}," for row in data)
        lines.append("\t]},")
    a.output.write_text("\n".join([*lines,"}",""]))

if __name__ == "__main__":
    main()
