from pathlib import Path
import subprocess as sp, re, json, math
tool='Assets/ffmpeg'
out=Path('build/sample')
out.mkdir(parents=True, exist_ok=True)
def levels(path):
 log=sp.run([tool,'-hide_banner','-i',str(path),'-af','loudnorm=I=-18:TP=-2:LRA=8:print_format=json','-f','null','-'],capture_output=True,check=True,text=True).stderr
 return json.loads(re.findall(r'\{\n\s*"input_i".*?\}',log,flags=re.S)[-1])
stats=[levels(out/f'line-{i}.wav') for i in range(12)]
for i,s in enumerate(stats):
 print(i,s['input_i'],s['input_tp'])
for chapter in range(3):
 args=[tool,'-hide_banner','-loglevel','error','-y']
 fx=[]
 for i in range(4):
  idx=chapter*4+i
  args.extend(['-i',str(out/f'line-{idx}.wav')])
  s=stats[idx]
  amount=-18-float(s['input_i'])
  fx.append(f'[{i}:a]highpass=f=68,volume={amount}dB[a{i}]')
 fx.append('[a0][a1][a2][a3]concat=n=4:v=0:a=1,aresample=44100,alimiter=limit=0.785:level=false:latency=true[master]')
 output=out/f'demo-{chapter}.mp3'
 args+=['-filter_complex',';'.join(fx),'-map','[master]','-c:a','libmp3lame','-b:a','128k','-metadata','artist=Folio Originals','-metadata','title='+['The lunch crowd','The middle bill','A different question'][chapter],'-metadata','album=The trouble with averages',str(output)]
 sp.run(args,check=True)
 print(output,levels(output))
