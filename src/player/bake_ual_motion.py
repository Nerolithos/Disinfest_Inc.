#!/usr/bin/env python3
"""Sample the CC0 Quaternius UAL glTF into model-space locomotion curves."""
import bisect
import json
import math
from pathlib import Path
import struct
import sys

source, destination = map(Path, sys.argv[1:3])
g = json.loads(source.read_text())
data = (source.parent / g["buffers"][0]["uri"]).read_bytes()
nodes = g["nodes"]
index = {n["name"]: i for i,n in enumerate(nodes)}
parent = {}
for i,n in enumerate(nodes):
    for c in n.get("children", ()):
        parent[c] = i

def mul(a,b):
    x,y,z,w=a
    X,Y,Z,W=b
    return (w*X+x*W+y*Z-z*Y, w*Y-x*Z+y*W+z*X,
            w*Z+x*Y-y*X+z*W, w*W-x*X-y*Y-z*Z)

def rot(q,v):
    x,y,z,w=q
    return mul(mul(q,(*v,0)),(-x,-y,-z,w))[:3]

def add(a,b): return tuple(x+y for x,y in zip(a,b))
def sub(a,b): return tuple(x-y for x,y in zip(a,b))
def mix(a,b,t): return tuple(x+(y-x)*t for x,y in zip(a,b))
def unit(a):
    d=math.sqrt(sum(x*x for x in a))
    return tuple(x/d for x in a)

def interpq(a,b,t):
    if sum(x*y for x,y in zip(a,b)) < 0:
        b=tuple(-x for x in b)
    return unit(mix(a,b,t))

def load_acc(n):
    a=g["accessors"][n]
    assert a["componentType"]==5126 and "sparse" not in a
    v=g["bufferViews"][a["bufferView"]]
    f=struct.Struct("<"+"f"*{"SCALAR":1,"VEC3":3,"VEC4":4}[a["type"]])
    start=v.get("byteOffset",0)+a.get("byteOffset",0)
    stride=v.get("byteStride",f.size)
    return [f.unpack_from(data,start+i*stride) for i in range(a["count"])]

def sampler(anim):
    channels = {}
    for c in anim["channels"]:
        key=(c["target"]["node"],c["target"]["path"])
        if key[1] not in ("rotation","translation"): continue
        s=anim["samplers"][c["sampler"]]
        mode=s.get("interpolation","LINEAR")
        assert mode in {"STEP","LINEAR"}
        channels[key]=([x[0] for x in load_acc(s["input"])],load_acc(s["output"]),mode)
    return channels, max(max(t) for (t,_,_) in channels.values())

def fk(channels,t):
    cache={}
    def component(i,path,default):
        if (i,path) not in channels: return nodes[i].get(path,default)
        times,values,mode=channels[i,path]
        b=bisect.bisect_right(times,t)
        if b==0: return values[0]
        if b>=len(times): return values[-1]
        a=b-1
        if mode=="STEP": return values[a]
        k=(t-times[a])/(times[b]-times[a])
        return (interpq if path=="rotation" else mix)(values[a],values[b],k)
    def joint(i):
        if i not in cache:
            p=component(i,"translation",(0,0,0))
            q=component(i,"rotation",(0,0,0,1))
            if i in parent:
                pp,qp=joint(parent[i])
                p,q=add(pp,rot(qp,p)),mul(qp,q)
            cache[i]=(p,q)
        return cache[i]
    return lambda n: joint(index[n])[0]

rest=fk({},0)
front=1.0 if sub(rest("DEF-toe.L"),rest("DEF-foot.L"))[2]>0 else -1.0
assert rest("DEF-thigh.L")[0]>rest("DEF-thigh.R")[0]
print("source forward Z sign",front)

def angle(joint,s0,s1,kind):
    a=sub(joint(s0),joint(s1))
    return math.atan2(a[2]*front,a[1]) if kind=="lean" else math.atan2(-a[2]*front,a[0]) if kind=="yaw" else math.atan2(a[1],a[0])

names={"Walk":"Walk_Loop","Run":"Sprint_Loop","Crouch_Walk":"Crouch_Fwd_Loop"}
length_scale=0.733/(0.40031+0.42948)
def aval(x): return round(x,5)
result={}
for key,name in names.items():
    ch,duration=sampler(next(a for a in g["animations"] if a["name"]==name))
    stride=[]
    size=64
    for i in range(size):
        j=fk(ch,duration*i/size)
        stride.append({s:j("DEF-foot."+s) for s in "LR"})
    # Match the leading left foot at phase 0 across all three source cycles.
    shift=max(range(size),key=lambda i: stride[i]["L"][2]*front)
    ground={s:min(d[s][1] for d in stride) for s in "LR"}
    z_center={s:(min(d[s][2] for d in stride)+max(d[s][2] for d in stride))*0.5 for s in "LR"}
    rows=[]
    for k in range(size):
        i=(k+shift)%size
        j=fk(ch,duration*i/size)
        hips=sub(j("DEF-hips"),rest("DEF-hips"))
        pelvis_y=max(-0.13,min(0.115,hips[1]*length_scale))
        if key=="Crouch_Walk":
            pelvis_y += 0.21 # live stance has already lowered the avatar
        row=[hips[0]*length_scale,pelvis_y]
        row += [angle(j,"DEF-neck","DEF-hips","lean") - angle(rest,"DEF-neck","DEF-hips","lean"),
                angle(j,"DEF-thigh.L","DEF-thigh.R","yaw") - angle(rest,"DEF-thigh.L","DEF-thigh.R","yaw"),
                angle(j,"DEF-thigh.L","DEF-thigh.R","roll") - angle(rest,"DEF-thigh.L","DEF-thigh.R","roll"),
                angle(j,"DEF-upper_arm.L","DEF-upper_arm.R","yaw") - angle(rest,"DEF-upper_arm.L","DEF-upper_arm.R","yaw")]
        for s in "LR":
            foot=stride[i][s]
            x=(foot[0]-rest("DEF-foot."+s)[0])*length_scale
            y=(foot[1]-ground[s])*length_scale
            z=(foot[2]-z_center[s])*front*length_scale
            v=sub(j("DEF-toe."+s),j("DEF-foot."+s))
            r=sub(rest("DEF-toe."+s),rest("DEF-foot."+s))
            pitch=math.atan2(v[1],v[2]*front)-math.atan2(r[1],r[2]*front)
            row += [x,y,z,-pitch]
        for s in "LR":
            for upper,lower in (("upper_arm","forearm"),("forearm","hand")):
                d=unit(sub(j("DEF-"+lower+"."+s),j("DEF-"+upper+"."+s)))
                row+= [d[0],d[1],d[2]*front]
        rows.append([aval(x) for x in row])
    result[key]={"source":name,"duration":aval(duration),"frames":rows}
    print(key,name,"%.3f s"%duration,"height",*[round(max(f[7+4*i] for f in rows),3) for i in range(2)],
          "stride",*[round(max(f[8+4*i] for f in rows)-min(f[8+4*i] for f in rows),3) for i in range(2)],
          "pitch",round(min(f[2] for f in rows),2),round(max(f[2] for f in rows),2),
          "hip",round(min(f[1] for f in rows),2),round(max(f[1] for f in rows),2))
# Idle clips use excursions around each clip's own mean posture so the
# reference mannequin's wider stance and larger torso do not offset VRoid.
idle_names={"Rest":"Idle_Loop", "Torch":"Idle_Torch_Loop",
            "Pistol":"Pistol_Idle_Loop", "Crouch":"Crouch_Idle_Loop"}
idles={}
for key,name in idle_names.items():
    ch,duration=sampler(next(a for a in g["animations"] if a["name"]==name))
    rows=[]
    for i in range(48):
        j=fk(ch,duration*i/48)
        head=sub(j("DEF-head"),j("DEF-neck"))
        hips=j("DEF-hips")
        rows.append([hips[0]*length_scale, hips[1]*length_scale,
                     angle(j,"DEF-neck","DEF-hips","lean"),
                     angle(j,"DEF-upper_arm.L","DEF-upper_arm.R","yaw"),
                     angle(j,"DEF-thigh.L","DEF-thigh.R","roll"),
                     math.atan2(head[2]*front,head[1])])
    baseline=[sum(row[k] for row in rows)/len(rows) for k in range(6)]
    idles[key]={"source":name,"duration":aval(duration),
                "frames":[[aval(x-y) for x,y in zip(row,baseline)] for row in rows]}
    print(key,name,"%.3f s"%duration)
if destination.suffix==".gd":
    def emit_clips(curves):
        clips=[]
        for key,clip in curves.items():
            header=json.dumps({k:v for k,v in clip.items() if k!="frames"},separators=(",",":"))[:-1]
            rows=",\n".join("        "+json.dumps(row,separators=(",",":")) for row in clip["frames"])
            clips.append("    "+json.dumps(key)+": "+header+', "frames": [\n'+rows+"\n    ]}")
        return "{\n"+",\n".join(clips)+"\n}"
    destination.write_text('extends RefCounted\n## CC0 sample curves; regenerate with bake_ual_motion.py.\n\nconst CLIPS = '+emit_clips(result)+'\n\nconst IDLES = '+emit_clips(idles)+'\n')
else:
    destination.write_text(json.dumps({"format":1,"clips":result,"idles":idles},separators=(",",":"))+"\n")



# Optional supplemental, independently imported ground-action templates.
if len(sys.argv) == 5 and sys.argv[3] == "--ground-actions":
    actions = {}
    for key, name, t0, t1 in (("Glide", "Jump_Land", 0.015, 0.40),
                               ("Sweep", "Sword_Attack", 0.06, 1.29)):
        ch, duration = sampler(next(a for a in g["animations"] if a["name"] == name))
        assert 0 <= t0 < t1 <= duration
        rows = []
        for i in range(24):
            j = fk(ch, t0+(t1-t0)*i/23.0)
            rows.append((j("DEF-hips")[1], angle(j,"DEF-neck","DEF-hips","lean"),
                         angle(j,"DEF-upper_arm.L","DEF-upper_arm.R","yaw")))
        baseline = rows[0]
        actions[key] = {"source":name, "source_seconds":[t0,t1],
                        "frames":[[aval((x-y)*(length_scale if k==0 else 1.0))
                                   for k,(x,y) in enumerate(zip(f,baseline))] for f in rows]}
    gd = 'extends RefCounted\n## Quaternius Universal Animation Library (CC0); body accents, never root motion.\nconst ACTIONS = '
    swim = {}
    for key, name in (("Tread","Swim_Idle_Loop"), ("Stroke","Swim_Fwd_Loop")):
        ch, duration = sampler(next(a for a in g["animations"] if a["name"] == name))
        rows = []
        for i in range(32):
            j = fk(ch, duration*i/32)
            row=[]
            for side in "LR":
                for a,b in (("upper_arm","forearm"),("forearm","hand"),
                            ("thigh","shin"),("shin","foot")):
                    x,y,z=unit(sub(j("DEF-"+b+"."+side),j("DEF-"+a+"."+side)))
                    z *= front
                    # Move the horizontal source into its local, upright bone frame.
                    # Godot tilts only the artwork in the water; the collider stays vertical.
                    row.extend((x,z,-y) if key=="Stroke" else (x,y,z))
            rows.append([aval(x) for x in row])
        swim[key]={"source":name,"duration":aval(duration),"frames":rows}
    Path(sys.argv[4]).write_text(gd+json.dumps(actions,indent=2)
        +'\n\nconst SWIM = '+json.dumps(swim,separators=(",",":"))+'\n')
