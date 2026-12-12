"""Create Disinfest's breath banks from Alba MacKenna's CC BY 4.0 Universal Spurts.

Usage: python3 src/audio/prepare_breath_audio.py UNPACKED_ARCHIVE [GAME_PATH]
Requires FFmpeg. No runtime dependency. See docs/PLAYER_AUDIO_CREDITS.md.
"""
import argparse
import array
import math
from pathlib import Path
import subprocess
import sys

RATE = 32000
# Format: (cue kind, source file name, start s, duration s).
CUES = [
    ("run", "(breathing)_fast.wav", 1.09, 0.41),
    ("run", "(breathing)_fast.wav", 4.83, 0.38),
    ("run", "(breathing)_fast.wav", 6.67, 0.39),
    ("run", "(breathing)_fast.wav", 9.49, 0.40),
    ("recovery", "(breathing)_tired.wav", 2.49, 0.55),
    ("recovery", "(breathing)_tired.wav", 3.79, 0.54),
    ("recovery", "(breathing)_tired.wav", 5.13, 0.53),
    ("recovery", "(breathing)_tired.wav", 6.55, 0.62),
    ("recovery", "(breathing)_tired.wav", 7.93, 0.55),
]
RMS_DBFS = -26.55


def process(source, output, start, seconds):
    args = [
        "ffmpeg", "-v", "error", "-ss", str(start), "-i", str(source),
        "-t", str(seconds), "-af", "highpass=f=140,lowpass=f=6700",
        "-ar", str(RATE), "-ac", "1", "-f", "f32le", "-",
    ]
    pcm = array.array("f")
    pcm.frombytes(subprocess.check_output(args))
    if sys.byteorder != "little":
        pcm.byteswap()
    if len(pcm) < RATE * 0.18:
        raise ValueError(f"source cut too short: {source}")
    for i, sample in enumerate(pcm):
        fade = min(1.0, i / (RATE * 0.016), (len(pcm) - i - 1) / (RATE * 0.072))
        pcm[i] = sample * fade
    rms = math.sqrt(math.fsum(x * x for x in pcm) / len(pcm))
    if rms < 1e-5:
        raise ValueError(f"silent source cut: {source}")
    gain = 10 ** (RMS_DBFS / 20) / rms
    if max(map(abs, pcm)) * gain > 0.8:
        raise ValueError(f"source crest factor too high: {source}")
    for i in range(len(pcm)):
        pcm[i] *= gain
    if sys.byteorder != "little":
        pcm.byteswap()
    subprocess.run(
        [
            "ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE),
            "-ac", "1", "-i", "-", "-c:a", "libvorbis", "-q:a", "5", str(output),
        ],
        input=pcm.tobytes(), check=True,
    )


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("game", nargs="?", type=Path, default=Path(__file__).resolve().parents[2])
    args = parser.parse_args()
    dest = args.game / "assets" / "audio" / "player"
    counts = {"run": 0, "recovery": 0}
    for bank, filename, start, seconds in CUES:
        matches = list(args.source.rglob(filename))
        if len(matches) != 1:
            raise FileNotFoundError(f"expected exactly one {filename}, got {matches}")
        output = dest / f"breath_{bank}_{counts[bank]}.ogg"
        process(matches[0], output, start, seconds)
        counts[bank] += 1
        print(f"{output.name}: {filename}, {seconds:.3f}s, {RMS_DBFS} dBFS RMS before encoding")


if __name__ == "__main__":
    main()
