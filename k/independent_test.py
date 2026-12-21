"""Build consumers in a directory without the in-tree kgpui or native bridges."""
from pathlib import Path
import sys
sys.dont_write_bytecode = True
from pin_kgpui import synchronize
import shutil
import subprocess
import tempfile

HERE = Path(__file__).resolve().parent
synchronize(HERE)
pin = (HERE/"kgpui.import").read_text().strip()
cases = ["test", "switch_test", "input_test", "textarea_test", "popover_test", "counter_test",
         "reveal_test", "shell_test", "tasks_test", "inbox_test", "glyph_test", "pro_test", "brand_test"]
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)/"k"
    assets = Path(tmp)/"apps/story/assets"
    assets.mkdir(parents=True)
    for font in ("LatinMedium.ttf", "FiraCode-Regular.ttf"):
        shutil.copyfile(HERE.parent/"apps/story/assets"/font, assets/font)
    shutil.copytree(HERE/"kui", root/"kui")
    for name in ["independent_story.k", "independent_windows.k", "gallery.k", "inbox_data.k"]:
        shutil.copyfile(HERE/name, root/name)
    subprocess.run(["k", "fetch", "independent_story.k"], cwd=root, check=True)
    for name in cases:
        src = (HERE/f"{name}.k").read_text()
        assert pin in src, name
        (root/f"{name}.k").write_text(src)
        subprocess.run(["k","--debug",f"{name}.k"], cwd=root, check=True)
    subprocess.run(["k","--debug","independent_story.k","--","--smoke"],cwd=root,check=True)
    subprocess.run(["k", "build", "--debug", "independent_windows.k", "-o", root/"windows_demo"], cwd=root, check=True)
    subprocess.run([root/"windows_demo", "--smoke"], cwd=root, check=True, timeout=60)
print(f"{len(cases)} independent KUI consumer tests, desktop gallery and native windows passed")
