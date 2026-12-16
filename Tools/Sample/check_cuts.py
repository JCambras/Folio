from pathlib import Path
import json,wave,array,math
from collections import defaultdict
import sys
index=Path(sys.argv[1]).resolve()
records=json.loads(index.read_text())
chapters=list(dict.fromkeys(Path(t['block']) for t in records))
per=defaultdict(float)
for chapter in chapters:
 if not chapter.resolve().is_relative_to(index.parent) or chapter.suffix.lower()!='.wav': raise ValueError('Invalid chapter location')
 with wave.open(str(chapter),'rb') as f:
  assert f.getframerate()==24000 and f.getsampwidth()==2 and f.getnchannels()==1
  per[chapter.parent.parent.name]+=f.getnframes()/f.getframerate()
  count=0
  peak=0
  rms=0
  while True:
   data=f.readframes(48000)
   if not data:break
   signal=array.array("h",data)
   count+=len(signal)
   peak=max(peak,max(signal),-min(signal));rms+=sum(i*i for i in signal)
  assert count==f.getnframes() and peak<32767 and 0.02<math.sqrt(rms/count)/32768<.14,(chapter,count,peak,rms)
print(len(chapters),'blocks validated.',dict(per))
