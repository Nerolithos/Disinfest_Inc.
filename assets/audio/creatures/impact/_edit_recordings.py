#!/usr/bin/env python3
"""Rebuild the edited CC0 enemy impacts. Source names/links: docs/ENEMY_AUDIO_CREDITS.md.
Usage: python3 _edit_recordings.py /path/to/previews (cloth.mp3, wood.mp3, ...).
All layers are from recordings; no synthesized material, original source files
or dependency needed in the game. Requires ffmpeg only for this offline edit.
"""
import array
from math import sqrt
from pathlib import Path
import subprocess
import sys
import wave

RATE=32000
DEST=Path(__file__).resolve().parent
PALETTE={
'audit': [(('cloth',.63,.92,0),('grunt1',.48,.86,.010)), (('wood',.43,.81,0),('cloth',.62,1.06,.003),('grunt2',.39,.92,.012))],
'spider': [(('metal',.60,1.44,0),('wood',.48,1.36,.004),('wet',.13,1.19,.019)), (('metal',.62,1.21,0),('wood',.43,1.53,.007))],
'cabinet': [(('wood',.68,.79,0),('metal',.53,.90,.013)), (('metal',.63,.79,0),('wood',.34,.86,.004),('cloth',.34,1.17,.012))],
'observer': [(('grunt1',.68,.70,0),('cloth',.32,1.18,.009),('wet',.26,.83,.041)), (('grunt2',.74,.79,0),('water',.23,1.05,.039))],
'hedge': [(('cloth',.55,1.38,0),('wet',.47,1.16,.013),('wood',.16,1.51,.008)), (('cloth',.51,1.51,0),('water',.49,1.12,.033),('wood',.26,1.24,.010))],
'echo': [(('water',.69,1.30,0),('cloth',.26,1.20,.007),('wet',.44,1.05,.016)), (('wet',.62,1.12,0),('water',.52,.97,.017))],
'chief': [(('metal',.62,.59,0),('wood',.46,.66,.004),('grunt1',.32,.62,.025)), (('metal',.65,.69,0),('wood',.28,.68,.009),('grunt2',.39,.63,.019))],
}
BED={
 'cloth':(.26,160,7350),'wood':(.25,85,6200),'metal':(.24,215,5750),
 'wet':(.26,135,5950),'water':(.29,155,6700),'grunt1':(.295,165,5450),'grunt2':(.278,150,5150),
}

def decode(source):
 duration,high,low=BED[source]
 raw=subprocess.check_output(['ffmpeg','-nostdin','-v','error','-i',str(Path(sys.argv[1])/(source+'.mp3')),
  '-af',f'highpass=f={high},lowpass=f={low}','-ac','1','-ar',str(RATE),'-f','f32le','-'])
 y=array.array('f');y.frombytes(raw)
 if sys.byteorder!='little':y.byteswap()
 win=int(RATE*.009)
 env=[sqrt(sum(s*s for s in y[i:i+win])/win) for i in range(0,len(y)-win,win)]
 best=max(range(len(env)),key=lambda i:env[i]) if env else 0
 # Find the attack, not a fixed timestamp or the middle of the accented event.
 thresh=env[best]*(.115 if source.startswith('grunt') else .155)
 start=best
 while start>0 and best-start<21 and env[start-1]>thresh:start-=1
 begin=max(0,start*win-int(.009*RATE))
 y=list(y[begin:begin+int(duration*RATE)])
 peak=max(abs(v) for v in y)
 assert peak>.012,source
 return [v/peak for v in y],begin/RATE

if __name__=='__main__':
 src={}
 for name in BED:
  src[name],offset=decode(name)
  print('CC0_SOURCE',name,'selected_start',round(offset,4),'duration',round(len(src[name])/RATE,4))
 for family,variants in PALETTE.items():
  for i,layers in enumerate(variants):
   size=int(RATE*(.38 if family in ('chief','observer') else .28))
   mix=[0.]*size
   for name,gain,speed,delay in layers:
    original=src[name]; m=int(delay*RATE)
    for j in range(m,size):
     x=(j-m)*speed
     t=int(x)
     if t+1>=len(original):break
     v=original[t]+(original[t+1]-original[t])*(x-t)
     edge=min(1.,(j-m+1)/(RATE*.004),(len(original)-t)/(RATE*.040))
     mix[j]+=v*gain*edge
   peak=max(abs(v) for v in mix)
   data=array.array('h',(int(v*(26600 if family in ('chief','cabinet') else 25200)/peak*
      min(1,(j+1)/(RATE*.003),(size-j)/(RATE*.053))) for j,v in enumerate(mix)))
   if sys.byteorder!='little':data.byteswap()
   with wave.open(str(DEST/f'{family}_{i}.wav'),'wb') as f:
    f.setnchannels(1);f.setsampwidth(2);f.setframerate(RATE);f.writeframes(data.tobytes())
