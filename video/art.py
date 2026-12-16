"""Original artwork: the same little coastal print travels through the film."""
from pathlib import Path
import numpy as np
from PIL import Image

public = Path(__file__).parent / 'public'
rng = np.random.default_rng(104)

def paint(name, n, cover):
    y, x = np.mgrid[:n,:n].astype('float32') / n
    def rgb(hexcode):
        return np.array(list(bytes.fromhex(hexcode)), dtype='float32')
    def mix(a,b,t):
        return a + (b-a)*np.clip(t,0,1)[...,None]
    if cover:
        sky = mix(rgb('526cca'),rgb('ffaf87'), y*2)
        sky = mix(sky,rgb('fff3c2'),(np.hypot(x-.62,y-.372)<.163).astype(float))
        water = mix(rgb('f8806f'),rgb('5125a4'),(y-.515)*2)
        glints = np.sin(7*y+30*x+44*np.cos(y*560))+.33*rng.normal(size=x.shape)
        water = mix(water,rgb('ffdc99'), (glints-.16)*(abs(x-.62)<(.07+.3*(y-.51))))
        canvas = np.where((y<.515)[...,None],sky,water)
        for i,c in enumerate(['955196','513795','272266','13183e']):
            u = x if i%2 == 0 else 1-x
            edge = .24+.083*i+.4*u+.13*u**2+.023*np.sin(u*22+i)+.009*np.sin(u*53)+.004*np.cos(u*107)
            canvas[(y>edge)&(y<.523+i*i*.037)] = rgb(c)
    else:
        canvas = mix(rgb('7eaffe'),rgb('0b1739'),y*1.42)
        for i,(light,dark) in enumerate([('95f7df','1387b4'),('8d99ff','3030a7'),('36dae1','124ca5'),('4d73ff','1d235b'),('1f4885','08172c')]):
            edge = .14+.095*i+.16*np.sin(4*x-i*.85)+.087*np.cos(x*6+i*.77)
            d = y-edge
            body = mix(rgb(light),rgb(dark),np.sqrt(np.maximum(0,d)*4))
            canvas = mix(canvas,body,d*n+.5)
        canvas = mix(canvas,rgb('070f24'),.22+.69*np.clip((y-.39)*2,0,1))
    canvas += rng.normal(0, 3.8 if cover else 1.45, x.shape)[...,None]
    Image.fromarray(canvas.clip(0,255).astype('uint8')).save(public/name,quality=95)

paint('Coast.png',512,True)
paint('tide.jpg',2048,False)
