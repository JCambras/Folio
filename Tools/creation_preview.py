"""Export the standalone A/B/C prototype with the local demo audio embedded."""
from base64 import b64encode
from pathlib import Path

root = Path(__file__).resolve().parents[1]
source = (root / "Design/Creation-Prototype.html").read_text(encoding="utf-8")
for number in range(3):
    clip = root / "Assets" / f"demo-{number}.mp3"
    reference = f"../Assets/{clip.name}"
    if source.count(reference) != 1:
        raise ValueError(f"Expected one reference to {clip.name}")
    source = source.replace(reference, "data:audio/mpeg;base64," + b64encode(clip.read_bytes()).decode("ascii"))
target = root / "build/Folio-Beta-Prototype.html"
target.parent.mkdir(parents=True, exist_ok=True)
target.write_text(source, encoding="utf-8")
print(target)
