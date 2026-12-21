"""Compare the unrounded layout against the same Taffy release as GPUI."""
import math
import os
from pathlib import Path
import re
import shutil
import subprocess
import tempfile
import sys

HERE = Path(__file__).resolve().parent
version = re.search(r'name = "taffy"\nversion = "([^"]+)"', (HERE.parent / "Cargo.lock").read_text())[1]


def trace(command, cwd):
    return subprocess.check_output(command, cwd=cwd, text=True, env=env).splitlines()


env = os.environ.copy()
if (Path.home() / ".rustup/toolchains/1.98.1-aarch64-apple-darwin").exists():
    env.setdefault("RUSTUP_TOOLCHAIN", "1.98.1")
with tempfile.TemporaryDirectory() as folder:
    tmp = Path(folder)
    (tmp / "src").mkdir()
    shutil.copy(HERE / "layout_reference.rs", tmp / "src/main.rs")
    shutil.copy(HERE.parent / "Cargo.lock", tmp)
    (tmp / "Cargo.toml").write_text(f'''[package]
name = "layout-reference"
version = "0.0.0"
edition = "2024"
[dependencies]
taffy = "={version}"
''')
    expected = trace(["cargo", "run", "--offline", "--quiet"], tmp)
    traces = {"debug": trace(["k", "--debug", "layout_trace.k"], HERE)}
    if "--hosts" in sys.argv:
        sdk = HERE.parent / "target/kgpui/wasi-sdk"
        if (sdk/"bin/clang").exists():
            env.setdefault("WASI_SDK_PATH", str(sdk))
        modules = HERE.parents[1] / "kstudio/node_modules"
        if (modules/"playwright").exists():
            env.setdefault("NODE_PATH", str(modules))
        for program in ("layout_trace", "grid_test", "position_test"):
            for host, options in (("native", []), ("wasm", ["--target", "wasm32-wasip1"])):
                binary = tmp/(program + (".wasm" if host == "wasm" else ""))
                subprocess.run(["k", "build", *options, program + ".k", "-o", binary],
                               check=True, cwd=HERE, env=env)
                cmd = ["node", "layout_browser.cjs", binary] if host == "wasm" else [binary]
                output = trace(cmd, HERE)
                if program == "layout_trace":
                    traces[host] = output
                elif not output or not output[-1].endswith("passed"):
                    raise SystemExit(f"incomplete {host} {program}: {output}")
                else:
                    print(f"{host} {program} passed")

modes = ["flex", "limits", "partial", "wrap", "grid", "nested", "reverse", "lines", "both-reversed", "stretch", "margins", "wrap-margin", "auto-margin", "grid-margin", "absolute", "relative", "absolute-wrap", "grid-lines", "dense", "grid-self", "partial-margin", "absolute-auto", "absolute-align", "column-flow", "column-dense", "grid-insets", "grid-stretch", "grid-align", "grid-span", "implicit", "implicit-dense", "implicit-column", "implicit-absolute", "implicit-fr"]
modes += ["xy-" + modes[i] for i in (0, 3, 5, 8, 11, 13, 23, 25, 29, 32, 33)]
modes += ["baseline-" + modes[i] for i in (0, 3, 8, 11)]
modes += ["ratio-cross", "ratio-main", "ratio-absolute", "ratio-grid", "ratio-limits"]
modes += ["grid-baseline", "grid-baseline-auto"]
modes += ["rtl-" + mode for mode in modes]
for direction in ("", "rtl-"):
    modes += [direction + "grid-fr-" + weight for weight in ("0.375", "0.75", "1", "1.5")]
for direction in ("", "rtl-"):
    modes += [direction + "intrinsic-fr-" + kind for kind in ("rows", "span", "overlap", "fixed")]
for direction in ("", "rtl-"):
    modes += [direction + "mixed-" + kind for kind in (
        "single", "span", "auto-pair", "auto-stretch", "partial", "fixed", "rows", "row-span")]
for direction in ("", "rtl-"):
    modes += [direction + "grid-spacing-" + kind for kind in ("uniform", "fixed", "implicit", "absolute")]
for direction in ("", "rtl-"):
    modes += [direction + "nested-baseline-" + kind for kind in ("wrap", "reverse", "center", "margin")]
for direction in ("", "rtl-"):
    modes += [direction + "fixed-baseline-" + kind for kind in (
        "wrap", "wrap-padded", "center", "reverse-margin", "reverse", "reverse-padded", "nowrap-center", "nowrap-margin")]
for direction in ("", "rtl-"):
    modes += [direction + "column-baseline-" + kind for kind in (
        "auto", "auto-reverse", "fixed", "fixed-reverse", "wrap", "wrap-reverse-main", "reverse-cross", "reverse-both")]
for direction in ("", "rtl-"):
    modes += [direction + "nested-grid-baseline-" + kind for kind in ("auto", "margin", "reordered", "self")]
for direction in ("", "rtl-"):
    modes += [direction + "grid-flex-baseline-" + kind for kind in ("auto", "reverse", "fixed-center", "fixed")]
for direction in ("", "rtl-"):
    modes += [direction + "grid-min-content-" + kind for kind in ("auto", "reverse", "fixed-center", "fixed")]
for direction in ("", "rtl-"):
    modes += [direction + "grid-percent-" + kind for kind in (
        "height", "center", "limits", "margins", "span", "aspect", "auto", "combined")]
for direction in ("", "rtl-"):
    modes += [direction + "wrap-percent-" + axis + kind for axis in ("row-", "column-")
              for kind in ("normal", "reverse-main", "reverse-cross", "reverse-both")]
for direction in ("", "rtl-"):
    modes += [direction + "nested-percent-" + height + kind for height in ("fixed-", "auto-")
              for kind in ("normal", "reverse", "child", "limits")]
for direction in ("", "rtl-"):
    modes += [direction + "grid-nested-percent-" + kind for kind in ("auto", "fixed", "child", "limits")]
for direction in ("", "rtl-"):
    modes += [direction + "grid-ratio-limit-" + kind for kind in ("height", "width", "both", "width-percent")]
for direction in ("", "rtl-"):
    modes += [direction + "intrinsic-wrap-" + kind for kind in (
        "fixed", "auto", "partial", "margin", "span", "overlap", "span-partial", "span-margin")]
for direction in ("", "rtl-"):
    modes += [direction + "intrinsic-nested-" + kind for kind in (
        "pair", "pair-partial", "margins", "capped", "column", "column-partial", "grid", "grid-partial")]
for direction in ("", "rtl-"):
    modes += [direction + "intrinsic-keyword-" + kind for kind in (
        "min-auto", "max-auto", "min-max", "max-min", "column-min", "column-max", "grid-min", "grid-max")]
for direction in ("", "rtl-"):
    modes += [direction + "span-keyword-" + kind for kind in (
        "min-fixed", "max-auto", "max-fixed", "min-min", "min-auto", "auto-min", "max-min", "min-max")]
for direction in ("", "rtl-"):
    modes += [direction + "percentage-track-" + kind for kind in (
        "first-auto", "second-auto", "last-auto", "both-auto",
        "first-fixed", "second-fixed", "last-fixed", "both-fixed")]
for host, actual in traces.items():
    errors = [0] * len(modes)
    peak = [0.] * len(modes)
    if len(actual) != len(expected) or len(actual) != len(modes) * 256 * 7:
        raise SystemExit(f"incomplete trace {len(actual)} / {len(expected)}")
    for index, (a, b) in enumerate(zip(actual, expected)):
        x, y = a.split(), b.split()
        mode, case = divmod(index // 7, 256)
        key = [str(mode), str(case), str(index % 7)]
        if len(x) != 7 or len(y) != 7 or x[:3] != key or y[:3] != key:
            raise SystemExit((key, a, b))
        for lhs, rhs in zip(x[3:], y[3:]):
            delta = abs(float(lhs) - float(rhs))
            if not math.isfinite(delta):
                raise SystemExit((a, b))
            peak[mode] = max(peak[mode], delta)
            if delta > 0.001:
                if errors[mode] < 2:
                    print("K", a, "Taffy", b)
                errors[mode] += 1
                break
    for mode, count, diff in zip(modes, errors, peak):
        if host == "debug" or count:
            print(f"Taffy {version} {host} {mode}: {count}/1792 mismatches, peak delta {diff:.6f}px")
    if any(errors):
        raise SystemExit(1)
    print(f"Taffy {version} {host} {len(actual)} rectangles passed, peak delta {max(peak):.6f}px")
