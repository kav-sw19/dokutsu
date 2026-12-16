"""Clean plate underneath Notes so each letter can appear on a frame cue."""
from PIL import Image
from pathlib import Path

folder = Path(__file__).parent / 'public'
note = Image.open(folder/'notes.png')
for x,y,w,h in [(34,44,161,20),(23,139,90,15)]:
    left,top,right,bottom = x*3,y*3,(x+w)*3,(y+h)*3
    for i in range(bottom-top):
        a = note.crop((left,top-1,right,top))
        b = note.crop((left,bottom,right,bottom+1))
        note.paste(Image.blend(a,b,i/(bottom-top)), (left,top+i))
note.save(folder/'blank.png')
