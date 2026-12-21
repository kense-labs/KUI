"""Copy a minimal, standalone set of KUI sources to a new directory."""
import argparse
from pathlib import Path
import re
import shutil
import tempfile

HERE = Path(__file__).resolve().parent
CONTROLS = {"inbox": "inbox_view", "agent-tasks": "task_view", "app-shell": "work", "animated-counter": "counter", "image-reveal": "reveal", "button": "button", "switch": "toggle", "input": "field", "textarea": "textarea", "popover": "popover", "glyph": "glyph", "pro-icon": "pro", "brand-mark": "brand"}
IMPORT = re.compile(r"^import ([a-zA-Z_][a-zA-Z0-9_]*);", re.M)


def copy_controls(destination, controls):
    source = HERE/"kui"
    destination.mkdir()
    entries = sorted({CONTROLS[name] for name in controls})
    pending = entries.copy()
    copied = set()
    while pending:
        name = pending.pop()
        if name in copied:
            continue
        copied.add(name)
        path = source/(name+".k")
        shutil.copyfile(path, destination/path.name)
        pending.extend(dep for dep in IMPORT.findall(path.read_text()) if (source/(dep+".k")).is_file())
    if "brand_data" in copied:
        for doc in ("BRAND-MARKS.md","LOBE-ICONS-LICENSE.txt"):
            shutil.copyfile(source/doc,destination/doc)
    if "pro_data" in copied:
        shutil.copyfile(source/"HUGEICONS-LICENSE.txt",destination/"HUGEICONS-LICENSE.txt")
    (destination/"kui.k").write_text("namespace kui;\n"+"".join(f"import {n};\n" for n in entries))


def install(output, controls):
    if output.exists() or output.is_symlink():
        raise FileExistsError(f"Choose a new output directory. Already exists at {output}")
    output.parent.mkdir(parents=True,exist_ok=True)
    with tempfile.TemporaryDirectory(dir=output.parent) as tmp:
        root = Path(tmp)/"src"
        root.mkdir()
        copy_controls(root/"kui", controls)
        shutil.copyfile(HERE/"kgpui.import",root/"kgpui.import")
        shutil.copyfile(HERE.parent/"LICENSE",root/"LICENSE")
        root.rename(output)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("output", type=Path)
    parser.add_argument("controls", nargs="+", choices=sorted(CONTROLS))
    args = parser.parse_args()
    install(args.output,args.controls)
