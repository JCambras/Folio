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
s=Path('Sources/Production.swift').read_text().split('static var demo:Episode')[1].split('let sections=[a,b,c]')[0]
lines=re.findall(r'SpokenLine\(host:(\d),text:"(.*?)"\)',s)
assert len(lines)==12
out=Path('build/sample')
out.mkdir(parents=True, exist_ok=True)
total=0.
for num,(h,t) in enumerate(lines):
 h=int(h); v=voices[h]
 start=time.time()
 text=t.replace('’',"'").replace("dollars' worth", "dollars worth")
 with torch.inference_mode():
  segments=list(pipe(text,voice=v,speed=[.90,.92][h]))
 samples=np.concatenate([a.audio.numpy() for a in segments])
 print('phonemes:',str(segments[0].phonemes))
 hits=np.where(np.abs(samples)>0.002)[0]
 assert hits.size>0
 samples=samples[max(0,hits[0]-2000):min(len(samples),hits[-1]+3800)]
 rms=np.sqrt(np.mean(samples**2))
 peak=np.max(np.abs(samples))
 assert .002<rms<.7
 print(num,v,'duration',len(samples)/24000, 'peak',peak,'rms',rms,'process', time.time()-start)
 samples=samples * min(.88/peak, .11/rms)
 pad = [0.1,0.2,0.11,0.35][num%4]
 samples=np.pad(samples,(0,int(pad*24000)))
 sf.write(out/f'line-{num}.wav',samples,24000)
 total+=len(samples)/24000
print('Total secs', total)
