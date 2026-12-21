"""Extract brand identifiers, aliases, original SVGs and embedded PNGs."""
from pathlib import Path
import base64
import json
import re
import subprocess
import sys
import tempfile

here = Path(__file__).resolve().parent
src = here.parent / "registry/src/primitives"
text = (src/"brand_mark.rs").read_text()
names = re.findall(r"(\w+),",text.split("enum Mark {")[1].split("}")[0])
docs = dict(re.findall(r'Mark::(\w+) =>\s*\{\s*r##"(.*?)"##', text.split("fn svg(mark:")[1],re.S))
png = (src/"kense_mark.rs").read_text()
marks = {name:base64.b64encode(bytes.fromhex("".join(re.findall(r'\\x(..)',data)))).decode()
         for name,data in re.findall(r'const (LIGHT|DARK): .*?b"(.*?)";',png,re.S)}
tints = text.split('let color: Hsla = match mark {')[1].split('};')[0]
fixed = dict(re.findall(r'Mark::(\w+) => rgb\(0x(\w+)\)',tints))
neutral = re.findall(r'Mark::(\w+)', tints.split("return None,")[1].split("=> ink")[0])
original = re.findall(r'Mark::(\w+)', tints.split("return None,")[0])
if (set(names) != set(docs)|{"Kense"} or set(names) != set(fixed)|set(neutral)|set(original)
        or set(marks) != {"LIGHT","DARK"}):
    raise ValueError("Unrecognized registry brand definitions")
lines = ["// Generated from registry/src/primitives/brand_mark.rs and kense_mark.rs.",
         "// See BRAND-MARKS.md and LOBE-ICONS-LICENSE.txt. Use to identify named providers.",
         "namespace kui;", "import kgpui;", "enum Brand {"+",".join(names)+"}",
         "struct BrandData { icon:Brand, svg:const u8[:], mono:bool, themed:bool, ink:kgpui::Color }",
         "let brands=["]
for name in names:
    ink = bytes.fromhex(fixed.get(name,"000000"))
    flags = str(name not in original).lower()+","+str(name in neutral).lower()
    lines.append(f'BrandData {{Brand.{name},{json.dumps(docs.get(name,""))},{flags},kgpui::Color {{{ink[0]},{ink[1]},{ink[2]}}}}},')
lines += ["];", 'let kense_light="'+marks["LIGHT"]+'";','let kense_dark="'+marks["DARK"]+'";',
          "struct BrandAlias { name:const u8[:], index:i64, prefix:bool }", "let brand_aliases=["]
matches = text.split("let mark = match name.as_str() {")[1].split("_ => return None")[0].strip().splitlines()
for line in matches:
    left,right = line.split(" => Mark::")
    for alias in re.findall(r'"([^"]+)"',left):
        lines.append('BrandAlias {'+json.dumps(alias,ensure_ascii=False)+','+str(names.index(right.rstrip(',')))+','+str('starts_with' in left).lower()+'},')
lines += ["];"]
with tempfile.TemporaryDirectory() as tmp:
    generated = Path(tmp)/"brand_data.k"
    generated.write_text("\n".join(lines)+"\n")
    subprocess.run(["k","format",generated],check=True)
    for path in (generated,here.parent/"docs/BRAND-MARKS.md"):
        target=here/"kui"/path.name
        if "--check" in sys.argv:
            if target.read_bytes()!=path.read_bytes():
                raise SystemExit("Run python3 sync_brand.py to refresh artwork")
        else:
            target.write_bytes(path.read_bytes())
print(len(names),"brands,",len(docs),"SVG documents,",len(marks),"embedded PNGs")
