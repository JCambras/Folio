import os
os.environ["HF_HUB_OFFLINE"]="1"
import torch,kokoro
from pathlib import Path
import json,io
from safetensors.torch import load_file
torch.set_num_threads(4)
root=Path(os.environ['KOKORO_DIR']).expanduser().resolve()
weights=load_file(root/'kokoro-v1_0.safetensors')
blank=io.BytesIO()
torch.save({},blank)
blank.seek(0)
model=kokoro.KModel(repo_id='hexgrad/Kokoro-82M',config=str(root/'config.json'),model=blank)
expected=model.state_dict()
import re,numpy as np, soundfile as sf,time
torch.manual_seed(991)
missing, extra=model.load_state_dict(weights,strict=False)
print('unexpected keys',extra,[k for k in missing if '.norm.' not in k])
for k in missing:
 if '.norm.' in k:
  assert (expected[k] == (1.0 if k.endswith('weight') else 0.0)).all(),k
model.eval()
pipe=kokoro.KPipeline(lang_code='a', model=model, repo_id='hexgrad/Kokoro-82M')
voices=['am_michael','af_heart']
for name in voices: pipe.voices[name]=load_file(root/('voices/'+name+'.safetensors'))['voice'].float()
from collections import OrderedDict
import sys
out=Path(sys.argv[1]).resolve().parent
entries=json.loads(Path(sys.argv[1]).read_text())
byBlock=OrderedDict()
for row in entries:
 path=Path(row['block']).resolve()
 if not path.is_relative_to(out) or path.suffix.lower()!='.wav': raise ValueError('Invalid block location')
 byBlock.setdefault(path,[]).append(row)
print(len(byBlock),'blocks',len(entries),'utterances')
print('Producing 24kHz 16bit PCM (mono)')
start=time.time()
allWords=0; totalTime=0
seconds=0;words=0
history=[[],[]]
def limit(v,lo,hi):
 return max(lo,min(v,hi))
for n,(path,lines) in enumerate(byBlock.items()):
 path.parent.mkdir(parents=True,exist_ok=True)
 joined=[]
 lineWords=sum(len(row['text'].split()) for row in lines)
 already=path.exists() and path.stat().st_size>100
 if already:
  duration=sf.info(str(path)).duration
  words+=lineWords
  seconds+=duration
 else:
  for row in lines:
   host=int(row['host'])
   t=row['text'].replace('’',"'").replace("dollars' worth", "dollars worth")
   length=len(row['text'].split())
   voice=voices[host]
   # Adapt cadence gradually, while preserving brief, natural exchanges.
   factor=[.93,.81][host]
   if history[host]:
    timeBase=sum(x for x,y in history[host]);wordsBase=sum(y for x,y in history[host])
    adjusted=145*timeBase/60/max(1,wordsBase)
    factor=limit((factor+adjusted*min(3,wordsBase/35))/(1+min(3,wordsBase/35)),.80,1.15)
   if words>=20:factor*=limit(1+(seconds-words*60/145)/140,.92,1.08)
   with torch.inference_mode():
    segments=list(pipe(t,voice=voice,speed=factor))
   samples=np.concatenate([a.audio.numpy() for a in segments])
   hits=np.where(np.abs(samples)>0.002)[0]
   assert hits.size>0,(path,t)
   samples=samples[max(0,hits[0]-1800):min(len(samples),hits[-1]+3400)]
   rms=np.sqrt(np.mean(samples**2))
   peak=np.max(np.abs(samples))
   assert .002<rms<.7
   samples=np.tanh(samples*(.105/rms))
   samples=np.pad(samples,(0,3400))
   duration=len(samples)/24000.
   history[host].append((duration*factor,length))
   if len(history[host])>8:history[host].pop(0)
   joined.append(samples)
   words+=length
   seconds+=duration
  raw=np.concatenate(joined)
  duration=len(raw)/24000.
  temp=path.with_suffix('.part.wav')
  sf.write(str(temp),raw,24000,subtype='PCM_16')
  temp.replace(path)
 allWords+=lineWords;totalTime+=duration
 print(f'{n+1}/{len(byBlock)} {path.name} {lineWords} words, {duration:.2f}s, cumulative {totalTime:.2f}s for {allWords} words ({60*allWords/totalTime:.1f}wpm); elapsed {time.time()-start:.1f}s')
