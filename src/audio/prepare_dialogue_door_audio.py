import array, math, pathlib, subprocess as sp, sys
SRC=pathlib.Path(sys.argv[1])
GAME=pathlib.Path(sys.argv[2])
FF=sys.argv[3] if len(sys.argv)>3 else 'ffmpeg'
rate=32000
def cut(source, out, hi, lo, peak_db, fragment=None, trim=True):
    args=[FF,'-v','error']
    if fragment: args+=['-ss',str(fragment[0])]
    args+=['-i',str(source)]
    if fragment: args+=['-t',str(fragment[1]-fragment[0])]
    args+=['-af',f'highpass=f={hi},lowpass=f={lo}', '-ar',str(rate),'-ac','1','-f','s16le','-']
    sam=array.array('h')
    sam.frombytes(sp.check_output(args))
    if trim:
        n=int(rate*.008)
        w=[max(map(abs,sam[i:i+n])) for i in range(0,len(sam),n)]
        gate=max(w)*.035
        a=next(i for i,v in enumerate(w) if v>=gate)
        b=max(i for i,v in enumerate(w) if v>=gate)
        sam=sam[max(0,(a-2)*n):min(len(sam),(b+4)*n)]
    amp=32767*10**(peak_db/20)/max(map(abs,sam))
    for i,v in enumerate(sam):
        fade=max(0,min(1,i/(rate*.007),(len(sam)-1-i)/(rate*.024)))
        sam[i]=round(v*amp*fade)
    out.parent.mkdir(exist_ok=True,parents=True)
    sp.run([FF,'-v','error','-y','-f','s16le','-ar',str(rate),'-ac','1','-i','-','-c:a','libvorbis','-q:a','5',str(out)],input=sam.tobytes(),check=True)
    print(f'{out.name:24} {len(sam)/rate:.3f}s')
player=GAME/'assets/audio/player'
doors=GAME/'assets/audio/doors'
light=SRC/'Free Voice Clips Pack - Bright Female'
action=SRC/'RPG Voice Starter Pack'/'Type 1'
for take in range(3):
    cut(light/f'{take+1:02}-hello.wav',player/f'greeting_{take}.ogg',100,7200,-8)
    cut(action/f'damaged{take+1}.wav',player/f'hurt_{take}.ogg',130,7800,-8)
for i,num in enumerate((1,3)):
    cut(light/f'{num:02}-anime gasp.wav',player/f'hurt_{3+i}.ogg',135,7400,-9.5)
for i,num in enumerate((2,3)):
    cut(action/f'damaged{num}.wav',player/f'hurt_heavy_{i}.ogg',110,7600,-6.8)
door_src=SRC/'qubodup-DoorSet/flac'
for suffix,case_name,offset,span in [
    ('open','Open',0,(2.36,3.94)),('close','Close',0,(8.38,9.57))
]:
    cut(SRC/'metal-open-close.mp3',doors/f'metal_{suffix}_0.ogg',95,6400,-8.5,span,False)
    for i,number in enumerate((7,8),1):
        cut(door_src/f'qubodup-Door{case_name}{number:02}.flac',doors/f'metal_{suffix}_{i}.ogg',100,6700,-8.5)
    for i,number in enumerate((1,2,3)):
        cut(door_src/f'qubodup-Door{case_name}{number:02}.flac',doors/f'wood_{suffix}_{i}.ogg',125,6000,-10)
