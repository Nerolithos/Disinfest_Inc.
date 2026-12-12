#!/usr/bin/env python3
"""Offline original 2-cue game score. Only numpy + stdlib; no samples, models or game files."""
import json, math, sys, wave
from pathlib import Path
import numpy as np

SR=48000
BPM=176.0
T=60/BPM
BAR=4*T
N=round(64*BAR*SR)
TAU=2*np.pi
rng=np.random.default_rng(467203)
OUT=Path(sys.argv[1]) if len(sys.argv)>1 else Path("renders")
OUT.mkdir(exist_ok=True,parents=True)

def freq(m): return 440.0*2**((m-69)/12)
def spl(t): return np.sin(TAU*t)
def curve(t,a=.009,r=.19):
    take=np.minimum(1,t/max(a,1e-5))*np.minimum(1,(t[-1]-t)/max(r,1e-5))
    return (np.maximum(0,take)**2*(3-2*np.maximum(0,take))).astype(np.float32)
def seconds(s): return np.arange(max(3,int(s*SR)),dtype=np.float32)/SR
def noise(t,lo,hi,seed):
    r=np.random.default_rng(seed).standard_normal(t.size)
    f=np.fft.rfftfreq(t.size,1/SR)
    filt=(1-np.exp(-(f/max(lo,1))**4))*np.exp(-(f/max(hi,1))**4)
    y=np.fft.irfft(np.fft.rfft(r)*filt,n=t.size)
    return (y/(np.std(y)+1e-7)).astype(np.float32)
def add(stem,x,at,level=1.,pan=0.):
    a=np.asarray(x,np.float32)
    if a.ndim==1:
        pan=min(1,max(-1,pan)); z=(pan+1)*np.pi/4
        a=np.stack((a*np.cos(z),a*np.sin(z)),axis=1)
    j=int(round(at*SR))%N; v=len(a)
    if j+v <= N: stem[j:j+v]+=a*level
    else:
        b=N-j
        stem[j:]+=a[:b]*level
        stem[:v-b]+=a[b:]*level

def ep(m,dur,op=0):
    t=seconds(dur)
    f=freq(m)
    w=t*f+0.041*spl(t*1.6)+0.016*spl(t*4.2)
    trem=0.90+0.10*spl(t*3.0+0.17*op)
    sig=(.82*spl(w+(.19+.12*op)*np.exp(-t*6)*spl(w*2.001))+
         .21*spl(w*2.001)*np.exp(-t*2.5)+.15*spl(w*3.002)*np.exp(-t*6.5)
         +.06*spl(w*6.91)*np.exp(-t*19))
    return sig*trem*np.exp(-t/(dur*.63))*curve(t,.013,.20)

def pad(m,dur,cut=0):
    t=seconds(dur)
    f=freq(m)
    ph=t*f+0.12*spl(t*.133+.17*m)+0.037*spl(t*.672+m)
    det1=f*0.0024; det2=f*0.0031
    bright=np.exp(-cut*.45)
    e=curve(t,1.25,1.50)*(.76+.24*spl(t*.097+m*.142))
    a=.45*spl(ph)+.20*spl(ph*2+.31)+.075*bright*spl(ph*3-.11)
    l=a+.30*spl(ph-t*det1+.104*m)+.09*bright*spl(ph*2+t*det1+.36)
    r=a+.30*spl(ph+t*det2+.086*m)+.10*bright*spl(ph*2-t*det2-.32)
    return np.stack([l*e,r*e],axis=1)

def bass(m,dur,dirty,seed):
    t=seconds(dur)
    f=freq(m)
    q=t*f+0.024*spl(t*3.0+.143*seed)
    a=.84*spl(q)+(.21 if dirty else .085)*spl(q*2-.11)*np.exp(-t*1.2)+(.104 if dirty else .04)*spl(q*3)*np.exp(-t*3.2)
    if dirty: a+=.052*spl(q*5+.25*spl(t*5))*np.exp(-t*4.8)
    return a*curve(t,.021,.11)*(.79+.21*np.exp(-t*6.1))

def drum(kind,variant=0):
    ms={"kick":.29,"snare":.24,"hat":.065,"open":.155,"ghost":.105,"rim":.076,"fill":.19}[kind]
    t=seconds(ms)
    n=lambda low,high,code: noise(t,low,high,193+variant*13+code)
    if kind=="kick":
        time_const=.019
        p=(50+variant*.9)*t + 84*time_const*(1-np.exp(-t/time_const))
        a=.95*spl(p)*np.exp(-t*(19+variant*.47))+.13*spl(2*p)*np.exp(-t*39)+.042*n(1500,6500,0)*np.exp(-t*93)
        return a*curve(t,.001,.023)
    if kind in ("snare","ghost","fill"):
        body=(.31*spl((171+variant*3)*t+.062*(1-np.exp(-t*48)))+.12*spl((235+variant)*t))*np.exp(-t*29)
        snap=(.32*n(720,8700,2)+.065*n(4200,10500,4))*np.exp(-t*(16 if kind=="snare" else 31))
        a=body+snap+np.roll(snap,int(.005*SR))*.16
        return np.tanh(a)*curve(t,.002,.032)
    if kind=="rim":
        a=(.16*spl(t*(670+variant*10))+.085*spl(t*1397+0.19)+.11*n(3200,8800,8))*np.exp(-t*64)
    else:
        a=(.34*n(5700+variant*210,14000,3)+.065*n(2600,5300,5))*(np.exp(-t*(30 if kind=="open" else 77)))
    return a*curve(t,.0018,.022)

DR={(k,i):drum(k,i) for k in ("kick","snare","hat","open","ghost","rim","fill") for i in range(8)}
# Modal color is stable across the switch: F#m9 / Dmaj7#11 / Aadd9/E / Bm9.
# Upper color voices are deliberately spaced instead of closing every chord to a triad.
HARM=[
 (30, [54,57,61,64,68], [69,73,76,80]),
 (26, [50,54,57,61,68], [69,73,78,80]),
 (28, [52,57,59,61,64], [68,71,76,81]),
 (35, [47,54,57,61,66], [66,69,73,76]),
 (30, [49,57,61,64,68], [69,73,76,80]),
 (26, [50,54,57,61,68], [69,73,78,80]),
 (32, [52,56,59,61,66], [68,71,73,78]),
 (28, [52,56,59,62,66], [66,68,71,74]),
]
MOTIF=[
 [(0.75,73,1.64),(3.0,76,1.45),(5.5,80,1.46),(7.0,81,2.1)],
 [(1.5,73,2.2),(4.0,76,1.3),(7.0,78,1.4)],
 [(0.5,73,1.55),(3.0,76,1.2),(5.25,80,1.38),(7.5,83,1.87)],
 [(0.0,73,1.45),(2.5,76,1.76),(4.0,69,2.0),(7.0,68,1.5)],
]
ROOMTAPS=[(.029,.19),(.041,.17),(.065,.14),(.089,.15),(.113,.10),(.157,.075),(.211,.060),(.249,.053),(.290,.039),(.437,.031),(.523,.026),(.660,.016),(.732,.011),(.901,.008),(1.09,.006)]
def mix(calm):
    name="night_service" if calm else "occupied_floors"
    padstem=np.zeros((N,2),np.float32)
    keys=np.zeros_like(padstem); low=np.zeros_like(padstem); beat=np.zeros_like(padstem)
    r=np.random.default_rng(8114 if calm else 39901)
    # Four musical paragraphs built from the same eight-bar harmonic fabric.
    for ix in range(32):
        at=ix*2*BAR
        root,voicing,top=HARM[ix%8]
        part=ix//8
        for vv,m in enumerate(voicing):
            gain=(.027 if calm else .023)*(1-.072*max(0,vv-1))
            if vv>=3 and part==2: gain*=1.30
            add(padstem,pad(m,2*BAR+1.72,0 if calm else .64),at-.53+.072*vv,gain)
        # Broad EP voicing in implied downbeat; never stabs over the game audio.
        onsets=[(0.,[0,2,3]),(2.75,[1,3,4]),(6.0,[1,2,4])] if calm else [(0.25,[0,2]),(3.5,[1,3]),(6.25,[2,4])]
        for b,vo in onsets:
            for j,ixv in enumerate(vo):
                m=voicing[ixv]+(12 if j==1 and ix%4==2 else 0)
                add(keys,ep(m,1.65 if calm else 1.30),at+T*b+.022*j,.031*(.94+.08*r.random()),(-.36, .24,-.09)[j])
        if ix%2==0:
            verse=MOTIF[(ix//2+part)%4]
            for j,(b,m,d) in enumerate(verse):
                add(keys,ep(m,d,1),at+b*T,.057 if calm else .049,(-.33,.32,.25,-.13)[j])
                # Dotted-swing filtered echo; room tails loop rather than being cut off.
                add(keys,ep(m,d*.79,0),at+(b+1.5)*T,.012,.36 if j%2==0 else -.39)
                if not calm and part in (1,3):
                    add(keys,ep(m-12,d*.67,0),at+b*T+.019,.014,.41)
        else:
            add(keys,ep(top[(ix//2)%4],2.0,0),at+3.25*T,.023 if calm else .022,-.37)
        if calm:
            add(low,bass(root,2*BAR-.16,False,ix),at+.13,.059 if part!=2 else .045)
        else:
            patt=[(0.,1.55,0),(1.75,.65,0),(2.75,1.01,0),(4.5,1.18,0),(6.,.53,12),(6.75,1.10,0)]
            if ix%4==3:patt=[(0.,1.27,0),(1.50,.88,0),(3.,1.15,0),(4.50,.68,7),(5.50,1.10,0),(7.0,.56,0)]
            for b,d,tr in patt: add(low,bass(root+tr,d*T+.08,True,ix),at+b*T,.09 if tr else .125)
    for bar in range(64):
        at=bar*BAR; phase=bar%8
        if calm:
            # Brushed, mostly implied 88-BPM backbeat. Intro stays near-silent;
            # percussion grows beside the atmosphere rather than as a dance drop.
            ge=.39 if bar<8 or bar>=58 else (.68 if bar in range(16,48) else .52)
            k=[(0,.18),(2.75,.055)] if phase%2==0 else [(0.53,.112),(3.26,.052)]
            sn=[(2,.15),(3.75,.045)] if phase%2==0 else [(2,.125)]
            hats=[(.75,.09),(1.48,.068),(2.75,.069),(3.42,.072)]
        else:
            ge=.92 if bar%16 in (0,1,8,9) else 1.0
            if phase>=6: ge*=.89
            k=[(0.,.47),(2.5,.41)]
            if phase in (1,4,7):k=[(0.,.48),(1.75,.195),(2.5,.38)]
            if phase in (3,7):k.append((3.72,.155))
            sn=[(1,.36),(3,.38),(2.77,.12)]
            if phase in (2,5,7):sn.extend([(.745,.14),(3.52,.085)])
            hats=[(i*.5,.155 if i%2 else .089) for i in range(8)]
            if phase in (3,7): hats.extend([(3.25,.083),(3.76,.061)])
        for b,g in k: add(beat,DR["kick",int(r.integers(8))],at+b*T+.001*r.normal(),g*ge,0.)
        for b,g in sn:
            v=int(r.integers(8)); typ="ghost" if g<.145 else "snare"
            add(beat,DR[typ,v],at+b*T+.005+.003*r.normal(),g*ge,float(r.uniform(-.11,.11)))
        for j,(b,g) in enumerate(hats):
            add(beat,DR["open" if j in (3,7) and not calm else "hat",int(r.integers(8))],at+b*T+(.010 if j%2 else .003)+.002*r.normal(),g*ge,(-1 if j%2 else 1)*(.32 if calm else .25))
        if not calm and phase in (3,7):
            for j,b in enumerate([3.22,3.48,3.70]):
                add(beat,DR["rim",int(r.integers(8))],at+b*T,(.082+j*.025)*ge,(-.29+j*.25))
    harmonic=padstem+keys
    wet=harmonic*.0
    for i,(d,g) in enumerate(ROOMTAPS):
        wet+=np.roll(harmonic[:,[1,0]] if i%3==1 else harmonic,int(d*SR),axis=0)*g
    # Smooth down the very bright transients in music; keep game UI and effects clear.
    direct=harmonic+(0.55 if calm else 0.42)*wet
    x=direct+low+beat
    f=np.fft.rfftfreq(N,1/SR)
    highpass=1-np.exp(-(f/(28 if calm else 30))**4)
    lowpass=1/np.sqrt(1+(f/(12200 if calm else 15000))**6)
    for ch in range(2):
        y=np.fft.rfft(x[:,ch]); y*=highpass*lowpass
        x[:,ch]=np.fft.irfft(y,n=N)
    target_rms=0.080 if calm else 0.113
    x*=target_rms/(np.sqrt(np.mean(x**2))+1e-7)
    # Gentle −1.5 dB ceiling without hard clipping.
    soft=.841*np.tanh(x/.84)
    data=np.clip(np.rint(soft*32767),-32767,32767).astype("<i2")
    with wave.open(str(OUT/(name+".wav")),"wb") as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR);w.writeframes(data.tobytes())
    result={"file":name,"seconds":len(x)/SR,"bpm":BPM,"stereo":True,"peak_db":20*np.log10(np.max(np.abs(soft))),"rms_db":20*np.log10(np.sqrt(np.mean(soft**2))),"loop_sample_jump":np.linalg.norm(soft[0]-soft[-1])/np.sqrt(2)}
    print(json.dumps(result,default=float),flush=True)

if __name__=="__main__":
    mix(True)
    mix(False)
