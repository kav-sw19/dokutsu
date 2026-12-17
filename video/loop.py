"""Encode a lightweight, silent, eight-second README hero from Remotion's Loop."""
from pathlib import Path
from subprocess import Popen, PIPE
from PIL import Image

out = Path(__file__).resolve().parents[1] / 'build/promo'
size = (810, 378)
frames = []
with Popen(['ffmpeg', '-loglevel', 'error', '-i', str(out/'Loop.mp4'),
            '-vf', 'fps=12,scale=810:378:flags=lanczos', '-f', 'rawvideo',
            '-pix_fmt', 'rgb24', '-'], stdout=PIPE) as decoder:
    for n in range(96):
        raw = decoder.stdout.read(size[0]*size[1]*3)
        frames.append(Image.frombytes('RGB',size,raw))
    assert not decoder.stdout.read(1) and decoder.wait()==0
frames[0].save(out/'dokutsu.webp', save_all=True, append_images=frames[1:], loop=0,
               duration=[83,83,84]*32, quality=78, method=4)
