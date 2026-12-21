"""Inspect the checked-in registry and build a dependency-first migration inventory."""
import argparse
import csv
from collections import Counter
import json
from pathlib import Path
import re

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
# These are demonstrations. A runtime test alone cannot certify a component.
EXAMPLES = {
    "inbox": ("kui/inbox_view.k", "shell_story.k shell_web.k", "editing, motion, accessibility and Rust frame comparisons"),
    "agent-tasks": ("kui/task_view.k", "shell_story.k shell_web.k", "creation and row motion, full accessibility, Rust frame comparisons"),
    "app-shell": ("kui/shell.k", "shell_story.k shell_web.k", "complete accessibility tree, rich previews and full-frame Rust comparison"),
    "animated-counter": ("kui/counter.k", "counter_story.k counter_web.k", "font weights, native accessibility and full-frame Rust comparison"),
    "image-reveal": ("kui/reveal.k", "reveal_story.k reveal_web.k", "localized labels, native accessibility and full-frame Rust comparison"),
    "button": ("kui/button.k", "story.k web.k", "variants and motion"),
    "switch": ("kui/toggle.k", "story.k web.k", "controlled binding and motion"),
    "input": ("kui/field.k", "field_story.k field_web.k", "real IME candidate windows and validation"),
    "textarea": ("kui/textarea.k", "textarea_story.k textarea_web.k", "validation transitions, placeholder and native accessibility"),
    "popover": ("kui/popover.k", "popover_test.k", "visuals and host integration"),
}
# File-level indicators only. Rust imports include glob re-exports.
FEATURES = {
    "entity": "Entity|WeakEntity|Context|Subscription|AppContext",
    "window": "Window|WindowHandle|WindowOptions",
    "element": "div|IntoElement|Element|Render|RenderOnce|Styled",
    "focus": "FocusHandle|Focusable|track_focus|focus_handle",
    "events": "Action|actions|on_action|on_click|on_key_down|on_mouse_down",
    "tasks": "Task|spawn|background_executor|Timer|AsyncApp",
    "list": "list|uniform_list|ListState|UniformListScrollHandle",
    "text": "TextSystem|ShapedLine|WrappedLine|EntityInputHandler|InputHandler|text_system",
    "path": "PathBuilder|paint_path|canvas|paint_quad",
    "image": "AssetSource|RenderImage|SvgSize|ParsedSvg|svg|img",
    "accessibility": "aria_label|aria_checked|accessibility|AccessibilityRole",
}


def inspect():
    items, files = {}, {}
    for file in sorted((ROOT/"website/public/r").glob("*.json")):
        item = json.loads(file.read_text())
        if not isinstance(item, dict) or "files" not in item:
            continue
        name = item["name"]
        if name != file.stem or name in items:
            raise ValueError(f"Duplicate or mismatched registry ID {file}")
        if item["gpui_version"] != "=0.3.10":
            raise ValueError(f"Review GPUI version for {name}")
        items[name] = item
        for data in item["files"]:
            path = data["path"]
            if path not in files:
                files[path] = (ROOT/"registry/src"/path).read_text()
            if files[path] != data["content"]:
                raise ValueError(f"Stale registry source {name} / {path}")
    if not set(EXAMPLES).issubset(items) or "kui-foundation" not in items:
        raise ValueError("Missing registry entries")
    for source, tests, _ in EXAMPLES.values():
        for path in [source, *tests.split()]:
            if not (HERE/path).is_file():
                raise ValueError(f"Missing K source {path}")
    catalog = json.loads((ROOT/"website/public/r/catalog.json").read_text())
    if {i["name"] for i in catalog} != items.keys() or len(catalog) != len(items):
        raise ValueError("Registry ID mismatch")
    features = {}
    keywords = {name: set(pattern.split("|")) for name,pattern in FEATURES.items()}
    for path, source in files.items():
        code = re.sub(r"//[^\n]*", "", source)
        tokens = set(re.findall(r"[a-zA-Z_][a-zA-Z_0-9]*",code))
        features[path] = {name for name, words in keywords.items() if words & tokens}
    return items, features


def inventory(items, features):
    pending = set(items)
    closure, sources, depth = {}, {}, {}
    while pending:
        ready = sorted(n for n in pending if set(items[n]["registry_dependencies"]) <= closure.keys())
        if not ready:
            raise ValueError(f"Missing dependencies or cycle {sorted(pending)}")
        for name in ready:
            deps = items[name]["registry_dependencies"]
            closure[name] = {name}.union(*(closure[d] for d in deps))
            sources[name] = {f["path"] for f in items[name]["files"]}.union(*(sources[d] for d in deps))
            depth[name] = max((depth[d] for d in deps), default=-1)+1
        pending.difference_update(ready)
    users = Counter(d for n, deps in closure.items() for d in deps if d != n)
    for name in sorted(items, key=lambda n: (depth[n], -users[n], n)):
        source, tests, gap = EXAMPLES.get(name, ("", "", "port and verify"))
        yield dict(id=name, kind=items[name]["kind"], level=depth[name], dependents=users[name],
                   requires=" ".join(items[name]["registry_dependencies"]),
                   transitive=" ".join(sorted(closure[name]-{name})),
                   primitives=" ".join(sorted(p[11:-3] for p in sources[name] if p.startswith("primitives/"))),
                   indicators=" ".join(sorted(set().union(*(features[p] for p in sources[name])))),
                   example=source, entrypoints=tests, pending=gap)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path)
    selection = parser.add_mutually_exclusive_group()
    selection.add_argument("--component")
    selection.add_argument("--dependents-of", help="List the registry entries affected by a change to this component")
    args = parser.parse_args()
    items, features = inspect()
    rows = list(inventory(items, features))
    if args.component:
        if args.component not in items:
            parser.error("Unknown component")
        target = next(r for r in rows if r["id"] == args.component)
        keep = set(target["transitive"].split()) | {args.component}
        rows = [r for r in rows if r["id"] in keep]
    fields = list(rows[0])
    if args.dependents_of:
        if args.dependents_of not in items:
            parser.error("Unknown component")
        rows = [r for r in rows if args.dependents_of in r["transitive"].split()]
    if args.output:
        args.output.parent.mkdir(parents=True, exist_ok=True)
        with args.output.open("w", newline="") as out:
            writer = csv.DictWriter(out, fieldnames=fields)
            writer.writeheader()
            writer.writerows(rows)
    print(len(rows), "entries,", len(features), "registry files, levels", dict(Counter(r["level"] for r in rows)))
    if args.component:
        print(" -> ".join(r["id"] for r in rows))
    if args.dependents_of:
        print(" ".join(r["id"] for r in rows))
    print("Runtime indicators", dict(Counter(f for r in rows for f in r["indicators"].split())))


if __name__ == "__main__":
    main()
