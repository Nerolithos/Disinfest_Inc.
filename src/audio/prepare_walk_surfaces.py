"""Local floor variants; Pillow is only needed to rebuild the texture artwork."""
from pathlib import Path
from random import Random
from PIL import Image, ImageDraw
from math import sin, cos, tau

root = Path(__file__).resolve().parents[2]
out = root / "assets/textures/player_surfaces"
out.mkdir(parents=True, exist_ok=True)
s = 256
r = Random(244037)
for name, base, flora in [("grass",(111,122,76),True),("dirt",(130,102,78),False)]:
    a=Image.new("RGB",(s,s)); plane=a.load()
    for y in range(s):
        for x in range(s):
            wave=(sin(tau*x/s+sin(2*tau*y/s))*2+cos(tau*(3*x+2*y)/s))*6
            d=round(wave+r.triangular(-13,13))
            plane[x,y]=tuple(max(0,min(255,c+d)) for c in base)
    d=ImageDraw.Draw(a)
    for _ in range(1400 if flora else 870):
        x=r.randrange(s);y=r.randrange(s)
        col=tuple(max(0,min(255,c+r.randrange(-25,26))) for c in base)
        w=r.randrange(1,5);h=r.randrange(1,9 if flora else 4)
        for ox in (-s,0,s):
            for oy in (-s,0,s):
                if flora:
                    d.line((x+ox,y+oy,x+ox+w-2,y+oy-h),fill=col,width=r.choice([1,1,2]))
                    if h>6:d.line((x+ox+1,y+oy,x+ox-2,y+oy-h+2),fill=col,width=1)
                else:d.ellipse((x+ox,y+oy,x+ox+w,y+oy+h),fill=col)
    a.save(out/f"{name}.png", optimize=True)
src=Image.open(root/"assets/textures/polyhaven/wood_walnut/albedo.jpg").convert("RGB").resize((s,s))
a=Image.new("RGB",(s,s));p=a.load();v=src.load();boards=[0,-8,5,-12,1,9,-3,-8]
for y in range(s):
    for x in range(s):
        i, seam = divmod(x,32)
        c=v[x,(y+i*61)%s]
        edge = -26 if seam==0 else (5 if seam==1 else (-12 if seam==31 else 0))
        butt = -16 if (y+27*i)%s in (0,1) else 0
        p[x,y]=tuple(max(0,min(255, int(ch)+boards[i]+edge+butt)) for ch in c)
a.save(out/"boards.png", optimize=True)
