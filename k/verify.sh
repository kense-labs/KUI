#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
out="$(mktemp -d)"
trap 'rm -rf "$out"' EXIT

if [[ -d ../../kstudio/node_modules/playwright ]]; then
    export NODE_PATH="${NODE_PATH:+$NODE_PATH:}$PWD/../../kstudio/node_modules"
fi

k format --check .
python3 sync_glyphs.py --check
python3 sync_pro.py --check
python3 sync_shell.py --check
python3 sync_tasks.py --check
python3 sync_inbox.py --check
python3 sync_brand.py --check
python3 compare_png.py
python3 migration.py --output "$out/migration.csv"
gzip -dc line_cases.gz > "$out/line_cases"
k --debug line_test.k < "$out/line_cases"
k build line_test.k -o "$out/line_test"
"$out/line_test" < "$out/line_cases"
WASI_SDK_PATH="${WASI_SDK_PATH:-$PWD/../target/kgpui/wasi-sdk}" k build --target wasm32-wasip1 line_test.k -o "$out/line_test.wasm"
node line_wasi.cjs "$out/line_test.wasm" < "$out/line_cases"
k --debug bidi_test.k < bidi_cases.txt
k build bidi_test.k -o "$out/bidi_test"
"$out/bidi_test" < bidi_cases.txt
WASI_SDK_PATH="${WASI_SDK_PATH:-$PWD/../target/kgpui/wasi-sdk}" k build --target wasm32-wasip1 bidi_test.k -o "$out/bidi_test.wasm"
node line_wasi.cjs "$out/bidi_test.wasm" < bidi_cases.txt
gzip -dc reorder_cases.txt.gz > "$out/reorder_cases.txt"
k build reorder_test.k -o "$out/reorder_test"
"$out/reorder_test" < "$out/reorder_cases.txt"
WASI_SDK_PATH="${WASI_SDK_PATH:-$PWD/../target/kgpui/wasi-sdk}" k build --target wasm32-wasip1 reorder_test.k -o "$out/reorder_test.wasm"
node line_wasi.cjs "$out/reorder_test.wasm" < "$out/reorder_cases.txt"
WASI_SDK_PATH="${WASI_SDK_PATH:-$PWD/../target/kgpui/wasi-sdk}" k build --target wasm32-wasip1 visual_test.k -o "$out/visual_test.wasm"
node line_wasi.cjs "$out/visual_test.wasm"
python3 independent_test.py
if command -v hb-shape >/dev/null; then python3 compare_fonts.py; else echo "Skipping font comparison (hb-shape unavailable)"; fi
python3 package_test.py
python3 compare_motion.py
python3 compare_tasks.py
python3 compare_inbox.py
python3 compare_layout.py --hosts
for test in kgpui_test.k executor_test.k inspect_test.k refresh_test.k shutdown_test.k grid_test.k position_test.k query_test.k list_test.k recycle_test.k interaction_test.k touch_test.k unicode_test.k editor_test.k visual_test.k events_test.k tasks_test.k inbox_test.k shell_test.k counter_test.k reveal_test.k textarea_test.k text_test.k input_test.k switch_test.k glyph_test.k document_test.k svg_test.k path_test.k assets_test.k popover_test.k test.k; do
    k --debug "$test"
done
k build --debug worker_test.k -o "$out/worker"
"$out/worker"
k build bench.k -o "$out/bench"
"$out/bench"
k build story.k -o "$out/story"
"$out/story" --smoke
k build field_story.k -o "$out/field"
"$out/field" --smoke
k build shell_story.k -o "$out/shell"
"$out/shell" --smoke
"$out/shell" --tasks-smoke
k build counter_story.k -o "$out/counter"
"$out/counter" --smoke
k build reveal_story.k -o "$out/reveal"
"$out/reveal" --smoke
./build-sdl.sh "$out"
"$out/windows" --smoke
"$out/ime_story" --smoke
"$out/textarea_story" --smoke
./build-web.sh "$out/web"
cp ../apps/story/src/family_story/forms/sample-0.png "$out/web/sample.png"
k --debug render_test.k -- "$out/web/native.png" > "$out/web/scene.txt"
if [[ "$(uname -s)" == Darwin ]]; then
    k build --debug accessibility_test.k -o "$out/accessibility"
    "$out/accessibility"
    k build --debug shaping_test.k -o "$out/shaping"
    "$out/shaping" --trace > "$out/shaping.txt"
    node web_test.cjs "$out/web" "$out/shaping.txt"
else
    node web_test.cjs "$out/web"
fi
./compare-pro.sh "$out"
python3 verification/check.py
python3 verification/model.py
