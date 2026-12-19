#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$PATH:$HOME/.local/bin"

echo "==> 0. Auditing k.kcl / k.lock dependency graph (KGPUI v1.1.2 via k.kcl)"
(cd "$ROOT" && k audit)

echo "==> 1. Running all KUI headless tests (engine, foundation, primitives, all 397x2 components)"
(cd "$ROOT" && k test --locked tests/)

echo "==> 2. Building registry JSONs, catalog.json, md/*.md, llms.txt & verifying preview=source SHA-256"
BUILD_BIN="${TMPDIR:-/tmp}/kui-build-verify"
(cd "$ROOT" && k build --locked tools/registry-build/main.k -o "$BUILD_BIN")
"$BUILD_BIN" build --root "$ROOT"
"$BUILD_BIN" verify-preview --root "$ROOT"
rm -f "$BUILD_BIN"

echo "==> 3. Testing copy-source CLI (init, add, doctor, standalone compile on official kgpui via k.kcl)"
CLI_BIN="${TMPDIR:-/tmp}/kui-cli-verify"
(cd "$ROOT" && k build --locked tools/cli/main.k -o "$CLI_BIN")
TMP_APP="$(mktemp -d)"
"$CLI_BIN" init --path "$TMP_APP" --registry "$ROOT/registry"
"$CLI_BIN" add button switch tabs kanban --path "$TMP_APP"
"$CLI_BIN" doctor --path "$TMP_APP"
cat > "$TMP_APP/main.k" <<'KAPP'
import std;
import os;
import kgpui;
import kgpui.browser;
import kui;

fn main() {
    var ui = kui_ui::Ui { .. };
    var dl = kui_ui::DrawList { .. };
    kui::init(ui);
    ui.begin_frame(640.0, 360.0, 1.0);
    let btn, _ = kui::button("ok").primary().label("Official KGPUI").render(ui);
    let root = kui_ui::div(ui).size_full().flex_col().p(16.0).bg(kgpui::white()).child(btn);
    kui_ui::finish_frame(ui, dl, root.idx);
    assert(dl.ops.len > 0 && kui_ui::kg_tree.nodes.len >= 2);
    write_stdout("ok: standalone copy-source CLI app compiled & ran on official kgpui via k.kcl\n");
}
KAPP
(cd "$TMP_APP" && k lock && k run --locked main.k)
rm -rf "$TMP_APP" "$CLI_BIN"

echo "==> 4. Verifying templates/app/main.k runs cleanly"
(cd "$ROOT" && k run --locked templates/app/main.k)

echo "==> 5. Exporting web DrawList frames & building bilingual static site (pure K)"
"$ROOT/scripts/build-web.sh"
"$ROOT/scripts/build-site.sh"
CHECK_BIN="${TMPDIR:-/tmp}/kui-site-check-verify"
(cd "$ROOT" && k build --locked tools/site-check/main.k -o "$CHECK_BIN")
"$CHECK_BIN" "$ROOT/website/dist" "$ROOT/website/dist-kui"
rm -f "$CHECK_BIN"

echo "==> ALL KUI VERIFICATION GATES PASSED!"
