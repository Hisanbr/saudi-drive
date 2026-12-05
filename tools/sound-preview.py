#!/usr/bin/env python3
"""Renders /tmp/sdz-sound-preview.mp3: each car starts, revs to the redline and back (crossfade as engine_audio.gd), then horns + clicks."""
import numpy as np,scipy.io.wavfile as W,subprocess,json
SR=44100; import os; R=os.path.join(os.path.dirname(os.path.abspath(__file__)),'..'); A=R+'/audio/'
def wav(n):
    sr,y=W.read(A+n+'.wav'); return y.astype(float)/32768
def ogg(n):
    r=subprocess.run(['ffmpeg','-loglevel','error','-i',A+n,'-ac','1','-ar','44100','-f','f32le','-'],capture_output=True).stdout
    return np.frombuffer(r,np.float32).astype(float)
def engine(loops,rpm):   # rpm per output sample
    out=np.zeros(len(rpm))
    R=[l['rpm'] for l in loops]; Y=[wav(l['f']) if l['f'].startswith(('cam','dsl')) else ogg(l['f']) for l in loops]
    for j,(r,y) in enumerate(zip(R,Y)):
        ph=np.cumsum(rpm/r)%len(y); s=np.interp(ph,np.arange(len(y)),y)
        g=np.zeros(len(rpm))
        for i in range(len(R)-1):
            k=np.clip((rpm-R[i])/(R[i+1]-R[i]),0,1); m=(rpm>=R[i]) if i>0 else np.ones(len(rpm),bool)
            m&=(rpm<R[i+1]) if i<len(R)-2 else np.ones(len(rpm),bool)
            if j==i: g[m]=np.cos(k[m]*np.pi/2)
            if j==i+1: g[m]=np.sin(k[m]*np.pi/2)
        out+=s*g
    return out
cars=json.load(open(R+'/data/cars.json'))
cars=cars['cars']
seq=[]
def sil(t): seq.append(np.zeros(int(t*SR)))
for k in ['cls','sedan','pickup']:
    S=cars[k]['sound']; idle=S['idle']; red=S['redline']
    loops=S.get('loops') or [{'f':'eng-low-v1.ogg','rpm':930},{'f':'eng-high-v1.ogg','rpm':4830}]
    st=ogg(S['start']+'.ogg'); c=int(S['crank']*SR)
    t=np.arange(int(6.5*SR))/SR
    rpm=np.where(t<1.5, idle*1.6-(idle*0.6)*np.minimum(t/1.2,1), 0)
    rpm=np.where((t>=1.5)&(t<4), idle+(red*0.95-idle)*np.clip((t-1.5)/2.5,0,1)**1.3, rpm)
    rpm=np.where(t>=4, idle+(red*0.95-idle)*np.exp(-(t-4)*1.6), rpm)
    eng=engine(loops,rpm)*np.minimum(1,t/0.45)
    load=np.where((t>=1.5)&(t<4),1,0.6); eng*=load
    seg=np.zeros(c+len(eng)+2*SR); seg[:len(st)]+=st; seg[c:c+len(eng)]+=eng*0.8
    if 'stop' in S:
        sp=ogg(S['stop']+'.ogg'); seg[c+len(eng):c+len(eng)+len(sp)]+=sp
    seq.append(seg); sil(0.6)
for h,o in [('horn-cls',0.135),('horn-cam',0.07),('horn-dsl',0.135)]:
    y=wav(h); n=int(o*SR); z=np.concatenate([y]+[y[n:]]*3)[:int(1.6*SR)]; z[-2000:]*=np.linspace(1,0,2000); seq.append(z*0.7); sil(0.4)
for n in ['horn-car','horn-car2','horn-truck']: seq.append(ogg(n+'.ogg')*0.6); sil(0.4)
for n in ['door','belt-on','key','gear','stalk']+['tick','tock']*4+['stalk','belt-off']:
    seq.append(ogg(n+'.ogg')*0.6); sil(0.33 if n in('tick','tock') else 0.5)
y=np.concatenate(seq); y/=np.max(np.abs(y))*1.05
subprocess.run(['ffmpeg','-loglevel','error','-y','-f','f64le','-ar','44100','-ac','1','-i','-','-b:a','128k','/tmp/sdz-sound-preview.mp3'],input=y.tobytes(),check=True)
print(len(y)/SR)
