"""Produce a portable interactive preview with the three original clips embedded."""
from base64 import b64encode
from pathlib import Path
import sys

root = Path(__file__).resolve().parents[1]
target = Path(sys.argv[1]) if len(sys.argv) > 1 else root / 'build' / 'Folio-1.3-Preview.html'
source = (root / 'Design' / 'Preview.html').read_text(encoding='utf-8')
for n in range(3):
    clip = root / 'Assets' / f'demo-{n}.mp3'
    reference = f'../Assets/{clip.name}'
    assert source.count(reference) == 1
    source = source.replace(reference, 'data:audio/mpeg;base64,' + b64encode(clip.read_bytes()).decode('ascii'))
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(source, encoding='utf-8')
print(target)
