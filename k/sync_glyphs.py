"""Import the registry's 24-unit stroke data. No Rust dependency at runtime."""
import ast
import math
from pathlib import Path
import re
import subprocess
import sys
import tempfile

here = Path(__file__).resolve().parent
source = (here.parent / "registry/src/primitives/glyph.rs").read_text()
names = re.findall(r"^    (\w+),$", source.split("type Stroke")[0], re.M)
constants = {}
def literal(value):
    value = re.sub(r"//[^\n]*", "", value).replace("&", "")
    for key, points in constants.items():
        value = value.replace(key, repr(points))
    return ast.literal_eval(value.strip().rstrip(","))

for key, value in re.findall(r"^const (\w+): .*? = (.*?);", source, re.M | re.S):
    constants[key] = literal(value)
body = source.split("match self {", 1)[1].split("\n        }", 1)[0]
parts = re.split(r"Self::(\w+) => ", body)
strokes = {}
for name, value in zip(parts[1::2], parts[2::2]):
    if name == "Eye":
        assert "[(10., 6.), (3., 3.)]" in value and "i % 40" in value
        angles = [math.tau * (i % 40) / 40 for i in range(41)]
        strokes[name] = [[(12+x*math.cos(a),12+y*math.sin(a)) for a in angles]
                         for x,y in [(10,6),(3,3)]]
    else:
        strokes[name] = literal(value)
assert set(names) == strokes.keys()
out = ["// Generated from registry/src/primitives/glyph.rs by sync_glyphs.py.",
       "namespace kui;", "import kgpui;", "enum Glyph {"+",".join(names)+"}",
       "let glyphs = ["+",".join("Glyph."+n for n in names)+"];"]
points, paths, arms = [], [], []
for name in names:
    arms.append(f"{name} => Span {{ {len(paths)}, {len(strokes[name])} }},")
    for stroke in strokes[name]:
        assert len(stroke) > 0
        paths.append(f"Span {{ {len(points)}, {len(stroke)} }},")
        points.extend(f"kgpui::Point {{ {x:.8g}, {y:.8g} }}," for x,y in stroke)
out.extend(["struct Span {start:i64,count:i64}", "fn strokes(g:Glyph)->Span {match g {",
            *arms, "}}", "let paths=[", *paths, "];", "let points=[", *points, "];"])
target = here / "kui" / "glyph_data.k"
with tempfile.TemporaryDirectory() as tmp:
    file = Path(tmp)/target.name
    file.write_text("\n".join(out)+"\n")
    subprocess.run(["k","format",file],check=True)
    if "--check" in sys.argv:
        if file.read_bytes() != target.read_bytes():
            sys.exit("Glyph data changed. Run python3 sync_glyphs.py")
    else:
        target.write_bytes(file.read_bytes())
print(len(names),"glyphs,",len(paths),"strokes,",len(points),"points")
