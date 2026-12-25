"""Reads and writes .ogg and .mp3 with Blender's own audio library, because plain Python can't.
Called by make_sfx.py and make_music.py:
  blender -b --factory-startup -P tools/sound_files.py -- read <folder> <out.npz>     every .ogg and .wav below the folder, 44100 Hz; mono, or as it is with "stereo" at the end
  blender -b --factory-startup -P tools/sound_files.py -- write <list.txt>            lines: samples.npy|out.ogg|kbit
"""
import os
import sys
import numpy as np

SR = 44100
args = sys.argv[sys.argv.index("--") + 1:]
import aud

if args[0] == "read":
    out = {}
    for base, _dirs, files in os.walk(args[1]):
        for f in sorted(files):
            if f.lower().endswith((".ogg", ".wav")):
                s = aud.Sound(os.path.join(base, f))
                rate = s.specs[0]
                if rate != SR:
                    s = s.resample(SR, 2)
                x = np.array(s.data(), dtype=np.float32)
                keep = len(args) > 3 and args[3] == "stereo"
                out[os.path.splitext(f)[0]] = x if x.ndim == 1 or (keep and x.shape[1] > 1) else x.mean(axis=1)
    np.savez_compressed(args[2], **out)
    print("read", len(out))
else:
    for line in open(args[1], encoding="utf-8"):
        src, dst, kbit = line.strip().split("|")
        x = np.load(src).astype(np.float32)
        if x.ndim == 1:
            x = x[:, None]
        x = np.ascontiguousarray(x)
        mp3 = dst.endswith(".mp3")
        aud.Sound.buffer(x, SR).write(dst, SR, x.shape[1], aud.FORMAT_FLOAT32, aud.CONTAINER_MP3 if mp3 else aud.CONTAINER_OGG,
            aud.CODEC_MP3 if mp3 else aud.CODEC_VORBIS, int(kbit) * 1000)
        print("wrote", dst, len(x))
