"""Force light colours in draw.io SVG exports (draw.io writes light-dark() values that turn dark in dark-mode viewers)."""
import glob
import re
import sys
from pathlib import Path

PAT = re.compile(r'light-dark\(\s*([^,()]+(?:\([^()]*\))?)\s*,\s*[^()]+(?:\([^()]*\))?\s*\)')
root = Path(sys.argv[1] if len(sys.argv) > 1 else Path(__file__).resolve().parent.parent)
for f in glob.glob(str(root / "svg" / "*.svg")):
    s = Path(f).read_text(encoding="utf-8")
    Path(f).write_text(PAT.sub(r"\1", s).replace("color-scheme: light dark", "color-scheme: light"), encoding="utf-8")
print("svg colours fixed")
