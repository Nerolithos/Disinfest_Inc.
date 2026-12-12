"""Rebuild trimmed licensed player cues from the unpacked archives in the credits.

Usage: python3 src/audio/prepare_player_audio.py SOURCE_DIRECTORY
Requires ffmpeg. Source archives and unused recordings are not shipped.
"""
from pathlib import Path
import re
import subprocess
import sys

root = Path(sys.argv[1])
dest = Path(__file__).resolve().parents[2] / "assets/audio/player"
dest.mkdir(parents=True, exist_ok=True)

def make(name, source, start=0, duration=0, filters="highpass=f=65", peak=-5):
    command = ["ffmpeg", "-nostdin", "-hide_banner", "-y", "-loglevel", "info"]
    if start: command.extend(["-ss", str(start)])
    if duration: command.extend(["-t", str(duration)])
    command.extend(["-i", str(source)])
    norm = subprocess.run(command + ["-af",filters+",volumedetect","-ac","1","-ar","24000","-f","null","-"],check=True,stderr=subprocess.PIPE,text=True)
    match = re.search(r"max_volume: (-?[0-9.]+) dB", norm.stderr)
    if match is None: raise RuntimeError(f"No audio peak: {source}")
    gain = min(15., max(-18., peak-float(match[1])))
    length = duration or float(subprocess.check_output(["ffprobe","-v","error","-show_entries","format=duration","-of","csv=p=0",str(source)],text=True))
    fade = min(.061, length*.20)
    shaped = f"{filters},volume={gain:.2f}dB,afade=t=in:st=0:d=0.004,afade=t=out:st={length-fade:.5f}:d={fade:.5f}"
    subprocess.run(command + ["-loglevel","error","-af",shaped,"-ac","1","-ar","24000","-c:a","libvorbis","-q:a","4",str(dest/(name+".ogg"))],check=True)

for label, folder, ids, lpf in [
    ("tile","tile",[0,3,6,8],7300), ("grass","grass",[0,2,4,7],5300),
    ("wood","wood",[0,2,4,8],6200), ("concrete","boots",[0,2,4,7],6500),
    ("asphalt","boots",[1,3,5,8],4350), ("carpet","boots",[1,2,5,6],1180),
    ("metal","metal",[0,2,4,7],7200), ("water","water",[0,1,3,4],4900),
]:
    for i, cue in enumerate(ids):
        make(f"step_{label}_{i}", root/f"footsteps/{folder}/{cue}.ogg", filters=f"highpass=f=58,lowpass=f={lpf}", peak=-8)

dirt = [p for p in sorted((root/"dirt").rglob("Footstep_Dirt_*.wav")) if "__MACOSX" not in p.parts]
if len(dirt) < 4:
    raise RuntimeError("Unpack the original WAV dirt steps from Fantasy Sound Library in dirt/")
for i,take in enumerate(dirt[:4]):
    make(f"step_dirt_{i}", take, filters="highpass=f=62,lowpass=f=5300", peak=-8)

for i,(st,ed) in enumerate([(0.424,1.17),(2.087,2.77),(3.700,4.17),(7.324,8.15),(9.375,10.33)]):
    make(f"hurt_{i}", root/"hurt.ogg", st, ed-st, "highpass=f=100,lowpass=f=7050", -5)
for i,(st,ed) in enumerate([(4.935,6.18),(11.678,12.61)]):
    make(f"hurt_heavy_{i}", root/"hurt.ogg", st, ed-st, "highpass=f=92,lowpass=f=7200", -5)

for i,(st,ed) in enumerate([(0.953,1.51),(2.159,2.66),(3.273,3.79),(4.264,4.69)]):
    make(f"breath_run_{i}", root/"breath_odington.wav", st, ed-st, "highpass=f=160,lowpass=f=5100", -12)
for i,(sample,st,ed) in enumerate([
    ("audione",0.03,0.96), ("audione",1.033,2.04),
    ("odington",0.942,1.57), ("odington",2.163,2.74),
    ("odington",3.273,3.86),
]):
    make(f"breath_recovery_{i}", root/f"breath_{sample}.wav", st, ed-st, "highpass=f=135,lowpass=f=6900", -8)

for kind, ids in [("light",[1,2,3,4]),("heavy",[7,8,9,11])]:
    for i,cue in enumerate(ids):
        make(f"swing_{kind}_{i}", root/f"swishes/swish-{cue}.wav", filters="highpass=f=105,lowpass=f=7300", peak=-7)
print(f"{len(list(dest.glob('*.ogg')))} licensed player cues")
