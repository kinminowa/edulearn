"""Extract the licensed Lottie asset and apply the EduLearn green palette."""
import collections
import json
import zipfile
from pathlib import Path

root = Path(__file__).resolve().parents[1] / 'assets' / 'animations'
with zipfile.ZipFile(root / 'students-source.lottie') as source:
    name = next(n for n in source.namelist() if n.startswith('animations/') and n.endswith('.json'))
    data = json.loads(source.read(name))

colors = collections.Counter()
def walk(value):
    if isinstance(value, dict):
        color = value.get('c', {}).get('k') if isinstance(value.get('c'), dict) else None
        if value.get('ty') in ('fl', 'st') and isinstance(color, list) and len(color) >= 3 and all(isinstance(v, (float, int)) for v in color):
            colors[tuple(round(v, 3) for v in color)] += 1
            # Recolor blue/teal clothing, furniture and educational accents;
            # retain skin tones, hair and the original character artwork.
            r, g, b = color[:3]
            if b > r * 1.15 and b >= g * .9:
                color[:3] = [.031, .486, .208] if b < .55 else [.25, .65, .40]
        for child in value.values():
            walk(child)
    elif isinstance(value, list):
        for child in value:
            walk(child)

walk(data)
(root / 'students-green.json').write_text(json.dumps(data, separators=(',', ':')), encoding='utf-8')
print({k: data.get(k) for k in ('w', 'h', 'fr', 'ip', 'op')})
print(colors.most_common(12))
