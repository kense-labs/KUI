"""Exercise each package independently, without the checkout on the import path."""
from pathlib import Path
import shutil
import subprocess
import tempfile
import sys

sys.dont_write_bytecode = True
from package import HERE, CONTROLS, install

tests = {"inbox":"inbox_test.k", "agent-tasks":"tasks_test.k", "app-shell":"shell_test.k", "animated-counter":"counter_test.k", "image-reveal":"reveal_test.k", "button": "test.k", "switch": "switch_test.k", "input": "input_test.k", "textarea": "textarea_test.k",
         "popover":"popover_test.k", "glyph":"glyph_test.k", "pro-icon":"pro_test.k", "brand-mark":"brand_test.k"}
with tempfile.TemporaryDirectory() as tmp:
    for name in CONTROLS:
        root = Path(tmp)/name
        deps = root/"deps"
        controls = [name]
        install(deps, controls)
        try:
            install(deps,controls)
        except FileExistsError:
            pass
        else:
            raise AssertionError("Existing destination was overwritten")
        if name != "glyph":
            assert not (deps/"kui/glyph_data.k").exists()
        assert not (deps/"kgpui").exists()
        assert (deps/"kui/HUGEICONS-LICENSE.txt").exists() == (name in ("pro-icon","app-shell","agent-tasks","inbox"))
        for doc in ("BRAND-MARKS.md","LOBE-ICONS-LICENSE.txt"):
            assert (deps/"kui"/doc).exists() == (name in ("brand-mark","agent-tasks"))
        source = (HERE/tests[name]).read_text().replace('"./kui"', '"./deps/kui"')
        if name=="inbox":
            shutil.copyfile(HERE/"inbox_data.k",root/"inbox_data.k")
        assert (deps/"kgpui.import").read_text().strip() in source
        (root/"main.k").write_text(source)
        subprocess.run(["k","--debug","main.k"],cwd=root,check=True)
print("Isolated K packages passed")
