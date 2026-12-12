#!/usr/bin/env python3
"""Original deterministic foley synthesis for Disinfest Inc. Python stdlib only."""
from array import array
from math import sin, cos, pi, exp, tanh
from pathlib import Path
from random import Random
import sys, wave
RATE=32000
TAU=2*pi
DEST=Path(__file__).resolve().parent
def env(t,d,attack=.015,release=.06):
    return max(0,min(1,t/attack,(d-t)/release))
def osc(b,start,duration,fn):
    a=int(start*RATE)
    for i in range(max(0,a), min(len(b),a+int(duration*RATE))):
        b[i]+=fn((i-a)/RATE)
def friction(buf,start,dur,rng,center=1400,force=.42,striation=41):
    slow=0.; lower=0.; phase=rng.random()*TAU
    def f(t):
        nonlocal slow,lower
        this=rng.uniform(-1,1)
        slow+=min(.64,center/RATE*3.0)*(this-slow)
        lower+=min(.24,center/RATE*.66)*(slow-lower)
        flutter=(0.68+0.32*sin(phase+TAU*striation*t+2*sin(t*49)))**2
        arc=min(1.0,max(0.,sin(pi*t/dur))*2.4)
        return (slow-lower)*flutter*arc*force
    osc(buf,start,dur,f)
def tap(buf,t,f,rng,strength=.4,wood=.04):
    h0=rng.uniform(.6,1.6)
    h1=rng.uniform(1.7,2.5)
    h2=rng.uniform(2.6,4.8)
    osc(buf,t,.14,lambda x: strength*((.55*sin(TAU*f*x)*exp(-x*62)+.26*sin(TAU*f*h1*x)*exp(-x*128)+.19*sin(TAU*f*h2*x)*exp(-x*204))*(1-exp(-x*2800)) + wood*sin(TAU*f*h0*.22*x)*exp(-x*39)))
    friction(buf,t,.029,rng,center=f*4,force=strength*.37,striation=64)
def spring(buf,at,d,rng,hz,force=.25,ratios=(1,2.183,2.91),glide=6):
    detune=rng.uniform(.95,1.055)
    phases=[rng.random()*.15 for _ in ratios]
    def note(t):
        a=TAU*(hz*detune*t + .5*glide*t*t)
        return sum(sin(a*r+phases[i])*exp(-t*(9.4+6.7*i))/(i+1.35) for i,r in enumerate(ratios))*force*env(t,d,.008,.10)
    osc(buf,at,d,note)
def bubbling(buf,at,d,rng,hz,force=.3):
    depth=rng.uniform(.81,1.17)
    osc(buf,at,d,lambda t: force*env(t,d,.007,.043)*exp(-t*7)*sin(TAU*(hz*t+depth*hz*d*(1-exp(-t/d*3.0))*.44)+.42*sin(t*199))* (0.63+0.34*sin(TAU*17*t)))
    friction(buf,at,d,rng,center=580,force=.22,striation=17)
def throat(buf,at,d,rng,f0=101,force=.30, inh=False):
    # Band-limited formant glottal oscillators and aspirate noise. No actor,
    # voices or recordings. Strong curvature, short vowels, slight flutter.
    phase=0.; shade=0.; air_low=0.
    phases=[rng.random()*.11 for _ in range(41)]
    drift=rng.uniform(11,26)
    def f(t):
        nonlocal phase,shade,air_low
        x=t/d
        p=(f0+drift*sin(pi*x)-18*x+3.9*sin(TAU*(16+6*x)*t)+1.55*sin(TAU*28.5*t))
        phase+=TAU*p/RATE
        mouth=(318+105*sin(x*2.0),1135+274*sin(pi*x*.83),2243+105*sin(2.2*x))
        voce=0.
        for n in range(1,31):
            hz=p*n
            g=(.32*exp(-((hz-mouth[0])/145)**2) +.43*exp(-((hz-mouth[1])/220)**2)+.19*exp(-((hz-mouth[2])/380)**2)+.06)
            voce+=g*sin(phase*n+phases[n])*(3./(n+3.)**.82)
        noise=rng.uniform(-1,1);shade+=.32*(noise-shade);air_low+=.072*(shade-air_low)
        contour=(sin(pi*x)**.72)*(.68+.32*max(0,sin(pi*x*1.6)))
        return (voce*(.24 if inh else .82)+(shade-air_low)*(.49 if inh else .29))*force*contour
    osc(buf,at,d,f)

def create(kind,v,warning):
    r=Random(820321+kind*9821+v*89+warning*34841)
    if warning==2:
        duration=1.31+v*.20
    elif warning:
        duration=[.43,.34,.49,.58,.56,.52,.82][kind]+v*.035
    else:
        duration=[.94,.95,.98,1.22,1.07,1.18,1.37][kind]+v*.061
    b=[0.]*(round(duration*RATE))
    if kind==0:
        for i in range(4 if not warning else 3):
            at=(.044 if warning else .099)+i*(.105 if warning else .177)+r.uniform(-.021,.015)
            friction(b,at,.12 if warning else .23,r,r.uniform(1260,2480),.41 if warning else .28,36+15*i)
            if i%2==0 or warning:tap(b,at+.022,r.uniform(430,635),r,.14,.55)
        if warning:spring(b,.19,.23,r,102,.16,(1,2.13,4.6),-30)
    elif kind==1:
        ticks=([.038,.110,.184,.260] if warning else [[.066,.133,.216,.332,.516,.608],[.081,.162,.300,.369,.433,.682],[.041,.114,.178,.253,.566,.644,.740]][v])
        for j,at in enumerate(ticks):
            tap(b,at+r.uniform(-.014,.014),r.uniform(570,1020),r, (.50 if warning else .37)*r.uniform(.58,1.06))
            if j%3==0:friction(b,at+.012,.10,r,r.uniform(400,730),.30,17+j)
        friction(b,.017 if warning else .014,.279,r,1050,.23,26)
    elif kind==2:
        spring(b,.055,.44,r,104 if warning else 74,.38,(1,1.61,2.04,3.07),-42)
        spring(b,.119,.56,r,133,.20,(1,2.14,3.63),28)
        friction(b,.065,.35,r,490,.50,61)
        if warning:tap(b,.225,357,r,.29,.44)
        else:
            tap(b,.39,311,r,.18,.53)
            throat(b,.464,.35,r,70,.32,True)
    elif kind==3:
        if warning:
            throat(b,.034,.31,r,139+v*17,.72,True)
            spring(b,.244,.31,r,187+v*13,.27,(1,1.47,2.90,4.26),-68)
            friction(b,.247,.20,r,2400,.42,45)
        else:
            throat(b,.075,.168,r,103+8*v,.49,True)
            beats=[[.192,.393,.606],[.240,.489,.692],[.168,.340,.629,.788]][v]
            for i,at in enumerate(beats):
                throat(b,at,.18+r.random()*.035,r,99+i*6+v*13,.66-i*.12)
            # The uncertain second reflection is built from the same take.
            orig=b[:];delay=int((.143+v*.021)*RATE)
            for i in range(delay,len(b)):b[i]+=orig[i-delay]*.106
    elif kind==4:
        for i in range(5 if warning else 7):
            at=.03+i*(.081 if warning else .128)+r.uniform(-.03,.023)
            friction(b,at,.19,r,r.uniform(1700,3270),r.uniform(.15,.41),31+i*5)
            if i%2==0:tap(b,at+.03,r.uniform(285,480),r,.11,.83)
        if warning:spring(b,.21,.29,r,141,.20,(1,1.79,2.43,4.64),-80)
    elif kind==5:
        count=5 if warning else 9
        for i in range(count):
            at=.031+i*(.070 if warning else .107)+r.uniform(-.022,.027)
            end=.14+r.uniform(.02,.12)
            bubbling(b,at,end,r,r.uniform(103,453)*(.68 if i%3 else 1),.27)
        if warning:throat(b,.04,.43,r,68+v*13,.37,True)
        else:friction(b,.02,.73,r,510,.36,14)
    elif kind==6:
        # A low room-pressure fundamental with beating porcelain edge modes.
        for i,hz in enumerate(([72,83,139,182] if warning==2 else ([51,72,137,203] if warning else [46,62,111,211]))):
            note=hz+r.uniform(-2.5,2.5)
            at=.02+.027*i
            ln=duration-at-.029
            osc(b,at,ln,lambda t,h=note,n=i,d=ln: (0.49/(1+n*.87))*env(t,d,.15 if not warning else .046,.24)*sin(TAU*(h*t+(19 if warning==2 else -8)*t*t*.36)+.73*sin(TAU*(7+n)*t))*exp(-t*(1.2 if warning else 1.9)))
        throat(b,.19,duration*.60,r,54+v*9,.34,True)
        friction(b,.021,duration*.80,r,500,.19,17)
    # Source definition remains portable and assets are safe for looping import.
    filt=0.0;outside=0.0
    for i,x in enumerate(b):
        filt+=.67*(tanh(x*1.18)-filt)
        outside+=.006*(filt-outside)
        b[i]=(filt-outside)*min(1,i/300,(len(b)-1-i)/1070)
    peak=max(abs(x) for x in b) or 1
    target=([.66,.74,.65,.68,.62,.64,.72][kind] if warning else [.52,.60,.54,.59,.52,.53,.61][kind])
    data=array('h',(int(x*32767*target/peak) for x in b))
    if sys.byteorder!='little':data.byteswap()
    return data

KINDS="audit spider cabinet observer hedge echo chief".split()
if __name__=='__main__':
    for i,name in enumerate(KINDS):
        for flag,flavor,count in [(0,"presence",3),(1,"warn",2)]+([(2,"phase",2)] if name=="chief" else []):
            for m in range(count):
                path=DEST/f"{name}_{flavor}_{m}.wav"
                with wave.open(str(path),'wb') as f:
                    f.setnchannels(1); f.setsampwidth(2);f.setframerate(RATE);f.writeframes(create(i,m,flag).tobytes())
