#!/usr/bin/env python3
"""Import the licensed sound sources listed in sources.json from a local source directory."""
import pathlib, subprocess, json, sys, numpy as np, concurrent.futures, shutil, hashlib
args=[a for a in sys.argv[1:] if not a.startswith('--pack=')]
only_packs=set(a.split('=',1)[1] for a in sys.argv[1:] if a.startswith('--pack='))
d=pathlib.Path(args[0])
events='navigate volume toggleOn toggleOff select open close screenshot error deviceAdded deviceRemoved notification notificationCritical batteryLow batteryCritical batteryFull powerPlug powerUnplug timerDone pomodoroDone boot login lock'.split()
limits=[.08,.13,.15,.15,.19,.23,.20,.25,.55,.55,.55,.95,1.3,.85,1.3,.85,.55,.55,1.8,1.4,2.6,1.6,.65]
pack_limits={'material':{'navigate':.16,'toggleOn':.95,'toggleOff':.95,'select':.75,'error':.90,'notification':2.50,'batteryFull':2.85,'powerPlug':2.80,'pomodoroDone':1.65}}
levels=[-31,-27,-27,-28,-26,-27,-28,-24,-23,-24,-25,-20,-18,-20,-18,-21,-22,-23,-19,-19,-17,-19,-21]
root=pathlib.Path(__file__).resolve().parent
manifest=json.loads((root/'sources.json').read_text())
packs={p:[refs[e] for e in events] for p,refs in manifest['packs'].items() if not only_packs or p in only_packs}
sources={'aosp':d/'aosp','meta':d/'meta','kenney':d/'kenney'/'Audio','ocean':d/'ocean'/'ocean'/'stereo','material':d/'material','chromeos':d/'chromeos'}
stage=d/'rendered'; stage.mkdir(exist_ok=True)
def resolve_src(kind,name,meta):
 if kind=='ocean': return sources[kind]/(name+'.oga')
 if kind=='chromeos':
  ext=pathlib.Path(meta['url']).suffix
  return sources[kind]/(name+ext)
 if kind=='material':
  direct=sources[kind]/(name+'.ogg')
  if direct.is_file(): return direct
  member=meta.get('archive_member')
  if member:
   extracted=d/member
   if extracted.is_file(): return extracted
   rel=pathlib.Path(member)
   if len(rel.parts)>=3 and rel.parts[0]=='material_product_sounds' and rel.parts[1]=='ogg':
    sub=sources[kind].joinpath(*rel.parts[2:])
    if sub.is_file(): return sub
  found=next(sources[kind].rglob(name+'.ogg'),None)
  if found: return found
  return direct
 return sources[kind]/(name+'.ogg')
def render(job):
 pack,event,ref,cap,db=job
 kind,name=ref.split(':')
 src=resolve_src(kind,name,manifest['sources'][ref])
 if not src.is_file(): raise FileNotFoundError(src)
 if hashlib.sha256(src.read_bytes()).hexdigest()!=manifest['sources'][ref]['sha256']: raise ValueError(f'Source checksum mismatch: {src}')
 raw=subprocess.check_output(['ffmpeg','-v','error','-i',str(src),'-f','f32le','-ac','2','-ar','48000','-'])
 x=np.frombuffer(raw,dtype='<f4').reshape(-1,2).copy()
 peak=np.max(np.abs(x)); assert peak>1e-5,src
 # Trim silence relative to source, preserve attack and natural decay where possible.
 hits=np.flatnonzero(np.max(np.abs(x),axis=1)>peak*0.008)
 x=x[max(0,hits[0]-96):min(len(x),hits[-1]+481)]
 x=x[:int(cap*48000)].copy()
 attack=min(48,len(x)//4); release=min(int(min(.045,cap*.22)*48000),len(x)//3)
 if attack: x[:attack]*=np.linspace(0,1,attack)[:,None]
 if release: x[-release:]*=np.linspace(1,0,release)[:,None]
 power=(x*x).mean(axis=1)
 win=min(len(power),2400)
 avg=(np.cumsum(np.r_[0,power],dtype=np.float64)[win:]-np.cumsum(np.r_[0,power],dtype=np.float64)[:-win])/win
 gain=min(10**(db/20)/np.sqrt(max(avg.max(),1e-12)),.85/max(np.max(np.abs(x)),1e-8))
 x*=gain
 out=stage/pack/(event+'.oga'); out.parent.mkdir(exist_ok=True)
 subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ac','2','-ar','48000','-i','-','-c:a','libvorbis','-q:a','5','-map_metadata','-1',str(out)],input=x.astype('<f4').tobytes(),check=True)
 return (pack,event,ref,round(len(x)/48000,3))
jobs=[(p,e,ref,pack_limits.get(p,{}).get(e,cap),db) for p,refs in packs.items() for e,ref,cap,db in zip(events,refs,limits,levels)]
with concurrent.futures.ThreadPoolExecutor(max_workers=8) as pool: result=list(pool.map(render,jobs))
print('Rendered',len(result),'assets')
for pack,event,ref,duration in result:
 (root/pack).mkdir(exist_ok=True)
 shutil.copyfile(stage/pack/(event+'.oga'),root/pack/(event+'.oga'))
(d/'results.json').write_text(json.dumps(result,indent=2))
