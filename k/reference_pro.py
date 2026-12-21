"""Rasterize the original KUI ProIcon documents with GPUI's pinned resvg."""
from pathlib import Path
import os
import re
import shutil
import subprocess
import sys
import tempfile

here = Path(__file__).resolve().parent
version = re.search(r'name = "resvg"\nversion = "([^"]+)"', (here.parent / "Cargo.lock").read_text())[1]
src = (here.parent/"registry/src/primitives/pro_icons.rs").read_text()
markup = re.findall(r'Self::\w+ =>\s*\{\s*r##"(.*?)"##',src.split("fn color_key")[0], re.S)
template = re.search(r'r#"(.*?\{body\}.*?)"#',src.split("pub fn pro_icon(")[1])[1]
docs = [template.replace("{body}",icon.replace("currentColor","#000000")) for icon in markup]
env = os.environ.copy()
if (Path.home()/".rustup/toolchains/1.98.1-aarch64-apple-darwin").exists():
    env.setdefault("RUSTUP_TOOLCHAIN","1.98.1")
with tempfile.TemporaryDirectory() as folder:
    tmp = Path(folder)
    (tmp / "src").mkdir()
    shutil.copy(here / "pro_reference.rs",tmp / "src/main.rs")
    primitives = here.parent/"registry/src/primitives"
    shutil.copy(primitives/"kense_mark.rs", tmp/"src")
    brand = (primitives/"brand_mark.rs").read_text()
    enum = brand[brand.index("#[derive(Clone, Copy)]"):brand.index("fn identify")]
    names = re.findall(r"^    (\w+),$",enum,re.M)
    tint = brand[brand.index("fn single_color_tint"):brand.index("pub(crate) fn brand_mark")]
    svg = brand[brand.index("fn svg(mark: Mark)"):]
    (tmp/"src/artwork.rs").write_text(enum + tint + svg.split("\n}",1)[0] +
        "\n}\nconst ALL: &[Mark] = &[" + ",".join("Mark::"+n for n in names) + "];")
    shutil.copy(here.parent / "Cargo.lock",tmp)
    (tmp / "Cargo.toml").write_text(f'''[package]
name = "pro-reference"
version = "0.0.0"
edition = "2024"
[dependencies]
resvg = {{version = "={version}", default-features = false}}
''')
    alpha = subprocess.check_output(["cargo","run","--offline","--quiet","--",str(Path(sys.argv[2]).resolve())],input="\n".join(docs).encode(),cwd=tmp,env=env)
    if len(alpha)!=len(docs)*48*48:
        raise SystemExit("incomplete resvg output")
    Path(sys.argv[1]).write_bytes(alpha)
