#!/usr/bin/env python3
"""Bake Quaternius UAL2 Slide_Start/Loop/Exit from CC0 KinemIQ GLB previews.
Usage: bake_slide_motion.py START.glb LOOP.glb EXIT.glb OUTPUT.gd
Only local pose curves are bundled, no skeleton assets or source root travel.
"""
import bisect, hashlib, json, math, struct, sys
from pathlib import Path


def dot(a, b): return sum(x*y for x, y in zip(a, b))
def unit(v):
    q = math.sqrt(dot(v, v))
    return [x/q for x in v]
def sub(a,b): return [x-y for x,y in zip(a,b)]
def add(a,b): return [x+y for x,y in zip(a,b)]
def mul(a, k): return [x*k for x in a]
def mix(a,b,t): return [x+(y-x)*t for x,y in zip(a,b)]


def qmul(a,b):
    x,y,z,w=a
    X,Y,Z,W=b
    return [w*X+x*W+y*Z-z*Y, w*Y-x*Z+y*W+z*X, w*Z+x*Y-y*X+z*W, w*W-x*X-y*Y-z*Z]


def rot(q,v): return qmul(qmul(q,[*v,0]),[-q[0],-q[1],-q[2],q[3]])[:3]


class Clip:
    def __init__(self, p):
        glb = Path(p).read_bytes()
        self.sha = hashlib.sha256(glb).hexdigest()
        assert glb[:4] == b"glTF"
        n=struct.unpack_from("<I",glb,12)[0]
        self.g=json.loads(glb[20:20+n])
        self.data=glb[28+n:]
        self.nodes=self.g["nodes"]
        self.index={n["name"]:i for i,n in enumerate(self.nodes)}
        self.parent={i:j for j,n in enumerate(self.nodes) for i in n.get("children",[])}
        self.channels={}
        anim=self.g["animations"][0]
        for c in anim["channels"]:
            dest=c["target"]
            path=dest["path"]
            if path not in ("translation","rotation"):continue
            s=anim["samplers"][c["sampler"]]
            assert s.get("interpolation","LINEAR")=="LINEAR"
            self.channels[dest["node"],path]=([x[0] for x in self.acc(s["input"])],self.acc(s["output"]))
        self.length=max(ts[-1] for ts,v in self.channels.values())

    def acc(self,i):
        a=self.g["accessors"][i]
        assert a["componentType"]==5126 and "sparse" not in a
        view=self.g["bufferViews"][a["bufferView"]]
        f=struct.Struct("<"+"f"*{"SCALAR":1,"VEC3":3,"VEC4":4}[a["type"]])
        offset=view.get("byteOffset",0)+a.get("byteOffset",0)
        return [f.unpack_from(self.data,offset+k*view.get("byteStride",f.size)) for k in range(a["count"])]

    def sample(self,t,rest=False):
        cache={}
        def component(i,path,default):
            c=self.channels.get((i,path))
            if c is None or rest:return self.nodes[i].get(path,default)
            ts,vals=c
            q=bisect.bisect_right(ts,t)
            if q==0:return vals[0]
            if q>=len(ts):return vals[-1]
            a,b=vals[q-1],vals[q]
            w=(t-ts[q-1])/(ts[q]-ts[q-1])
            if path=="translation":return mix(a,b,w)
            return unit(mix(a,mul(b,-1) if dot(a,b)<0 else b,w))
        def joint(i):
            if i not in cache:
                p=component(i,"translation",[0,0,0]);q=component(i,"rotation",[0,0,0,1])
                if i in self.parent:
                    v,r=joint(self.parent[i]);p=add(v,rot(r,p));q=qmul(r,q)
                cache[i]=(p,q)
            return cache[i]
        root,q=joint(self.index["root"])
        forward=rot(q,[0,0,1])
        ang=math.atan2(forward[0],forward[2])
        def get(key):
            p=sub(joint(self.index[key])[0],root);x,y,z=p
            return [math.cos(ang)*x-math.sin(ang)*z,y,math.sin(ang)*x+math.cos(ang)*z]
        return get


def body(j):
    hip=j("pelvis")
    a=sub(j("neck_01"),hip)
    b=sub(j("thigh_l"),j("thigh_r"))
    c=sub(j("upperarm_l"),j("upperarm_r"))
    return [hip[0],hip[1],hip[2],math.atan2(a[2],a[1]),math.atan2(-b[2],b[0]),math.atan2(b[1],b[0]),math.atan2(-c[2],c[0])]


def sample(clip,n):
    rest=clip.sample(0,True)
    origin=body(rest)
    unit_scale=0.733/(math.dist(rest("thigh_l"),rest("calf_l"))+math.dist(rest("calf_l"),rest("foot_l")))
    rows=[]
    for i in range(n):
        j=clip.sample(clip.length*i/(n-1))
        v=sub(body(j),origin)
        row=[v[0]*unit_scale,v[1]*unit_scale,0.,*v[3:]]
        for side in ("l","r"):
            f=side
            pos=mul(sub(j("foot_"+f),rest("foot_"+f)),unit_scale)
            pos[2] -= v[2]*unit_scale
            a=sub(j("ball_"+f),j("foot_"+f))
            b=sub(rest("ball_"+f),rest("foot_"+f))
            foot_pitch=-(math.atan2(a[1],a[2])-math.atan2(b[1],b[2]))
            row.extend([*pos,foot_pitch])
        for side in ("l","r"):
            for a,b in (("upperarm_","lowerarm_"),("lowerarm_","hand_")):
                row.extend(unit(sub(j(b+side),j(a+side))))
        rows.append([round(x,5) for x in row])
    return rows


def main():
    clips={k:Clip(p) for k,p in zip(["Start","Slide","Recover"],sys.argv[1:4])}
    out=Path(sys.argv[4])
    table={k:sample(c,29 if k=="Slide" else 25) for k,c in clips.items()}
    with out.open("w") as f:
        f.write("extends RefCounted\n## Quaternius Universal Animation Library 2 (CC0); KinemIQ preview extraction.\n")
        f.write("## FK-relative samples: pelvis/torso, left & right ankles/toes, upper/lower arm axes.\n")
        f.write("## The original root trajectory was discarded; only normalized poses are retained.\n")
        for k,c in clips.items():f.write("## "+k+" source sha256: "+c.sha+"\n")
        f.write("const CLIPS = {\n")
        for k,rows in table.items():
            f.write('\t"'+k+'": [\n')
            for row in rows:f.write("\t\t"+json.dumps(row)+",\n")
            f.write("\t],\n")
        f.write("}\n")
    for k,rows in table.items():
        print(k)
        for i in range(0,len(rows),4):
            row=rows[i];print("%.2f"%(i/(len(rows)-1)),row[:15])

if __name__=="__main__":main()
