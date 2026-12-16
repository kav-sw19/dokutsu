"""Tidepool — original 120 BPM stereo score, rendered from oscillators and shaped noise."""
import wave
from pathlib import Path
import numpy as np

SR = 48000
TAU = np.pi*2
PUBLIC = Path(__file__).parent/'public'

def hz(midi):
    return 440 * 2**((midi-69)/12)

def compose(length, name, events):
    rng = np.random.default_rng(247)
    track = np.zeros((length*SR,2))
    def add(time, signal, pan=0):
        start = round(time*SR)
        n = min(len(signal), len(track)-start)
        if n<=0: return
        track[start:start+n] += signal[:n,None]*np.sqrt([1-pan,1+pan])
    def clock(sec):
        return np.arange(int(SR*sec))/SR
    def env(t, attack, decay):
        return np.minimum(t/attack,1)*np.exp(-t/decay)*np.minimum(1,(t[-1]-t)*75)
    def bell(start, midi, gain, pan=0, decay=.26):
        t=clock(decay*6)
        p=TAU*hz(midi)*t
        tone=np.sin(p+1.52*np.sin(p*2.002)*np.exp(-t*15))+.29*np.sin(p*2.006)+.12*np.sin(p*3)
        y=gain*tone*env(t,.005,decay)
        add(start,y,pan)
        add(start+.375,.18*y,-pan-.13)
        add(start+.75,.07*y,pan)
    def air(at, length=.4, vol=.04):
        t=clock(length)
        noise=np.convolve(rng.normal(size=len(t)),np.hanning(21)/5,'same')
        y=vol*noise*np.sin(np.pi*t/length)**2
        add(at,y,-.36)
        add(at+.015,y,.36)
    # Fmaj9, Am9, Cmaj9/G and suspended D minor; leave space above the melody.
    voicings=[(41,[57,60,64,67]),(33,[55,59,60,64]),(43,[55,59,62,64]),(38,[53,57,60,64])]
    for bar in range(length//2):
        start=bar*2
        root,chord=voicings[bar%4]
        last=start>=length-2
        if last: root,chord=36,[55,60,64,67]
        quiet = start==0 or (length==60 and 34<=start<40)
        t=clock(2.63)
        for i,n in enumerate(chord):
            p=t*hz(n)*TAU
            pad=(np.sin(p)+.34*np.sin(p*1.995)+.56*np.sin(p*1.004))
            pump=.58+.42*(1-np.exp(-(t%.5)*9))
            add(start,pad*env(t,.14,1.1)*pump*.047,(i-1.5)*.36)
        for beat in ([0] if last else [0,.75,1.25,1.75]):
            t=clock(.58 if beat==0 else .24)
            p=t*hz(root+(12 if beat==1.75 else 0))*TAU
            add(start+beat,.21*(np.sin(p)+.25*np.sin(2*p))*env(t,.021,.26))
        if bar%2==0 or last:
            notes=[(0,1),(.375,2),(.75,3),(1.375,2)] if not last else [(0,1),(.125,2),(.25,3)]
        else:
            notes=[(.25,3),(.875,1),(1.25,0)]
        for beat,i in notes:
            bell(start+beat,chord[i]+(12 if bar%4!=2 else 0),.072,(-1)**i*.32,.42 if last else .23)
        if last: continue
        for j in range(16):
            at=start+j*.125+(j%2)*.012
            if j in ([0,8] if quiet else [0,4,8,12]):
                t=clock(.43)
                drum=np.sin(TAU*(49*t+2.4*(1-np.exp(-t*54))))
                add(at,.39*drum*env(t,.001,.104))
            if quiet: continue
            if j in (4,12):
                t=clock(.22)
                noise=np.convolve(rng.normal(size=len(t)),np.hanning(9)/4,'same')
                add(at,.23*(noise+.39*np.sin(TAU*182*t))*env(t,.002,.047))
                air(at+.014,.095,.134)
            if j%2==0 or (bar%4==3 and j>11):
                t=clock(.108)
                high=np.diff(rng.normal(size=len(t)+1))
                add(at,.027*high*env(t,.001,.021 if j%4==2 else .009),.37*(-1)**(j//2))
    for at,kind in events:
        if kind=='s': air(at-.21,.42,.084)
        elif kind=='k':
            for i in range(25):
                t=clock(.032)
                add(at+i*length/60*.14,.036*rng.normal(size=len(t))*env(t,.001,.004),rng.uniform(-.4,.4))
        else:
            bell(at,kind,.105,.1,.092)
            t=clock(.03)
            add(at,.083*rng.normal(size=len(t))*env(t,.0005,.003))
    t=clock(length)
    track*=np.clip((length-t)/.8,0,1)[:,None]
    track=np.tanh(track*1.65)
    with wave.open(str(PUBLIC/name),'wb') as wav:
        wav.setparams((2,2,SR,0,'NONE','NONE'))
        wav.writeframes((track/np.max(abs(track))*27700).astype('<i2').tobytes())

compose(60,'film.wav',[(.66,'s'),(4.68,72),(6.28,79),(7.75,'s'),(9.5,72),(10.82,76),
    (14.5,84),(16.52,76),(18,79),(21.96,67),(23.34,'s'),(27.35,76),(28.47,'s'),
    (35,'k'),(39,69),(41,72),(43.5,79),(44.5,81),(45.5,84),(46.5,79),
    *[(48+i,'s') for i in range(8)],(55.54,72),(55.79,79)])
compose(30,'short.wav',[(.33,'s'),(2.38,72),(3.27,79),(4.07,'s'),(5.06,72),(5.79,76),
    (7.86,84),(9.01,76),(9.87,79),(11.98,67),(12.67,'s'),(14.68,76),(15.22,'s'),
    (18.6,'k'),(20.92,69),(22.22,72),(24,'s'),(25,'s'),(26,'s'),(27.74,72),(27.9,79)])
