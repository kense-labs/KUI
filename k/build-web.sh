#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-../target/kgpui/web}"
if [[ -z "${WASI_SDK_PATH:-}" && -x ../target/kgpui/wasi-sdk/bin/clang ]]; then
    export WASI_SDK_PATH="$PWD/../target/kgpui/wasi-sdk"
fi
mkdir -p "$out"
k build --target wasm32-wasip1 web.k -o "$out/story.wasm"
k build --target wasm32-wasip1 field_web.k -o "$out/field.wasm"
k build --target wasm32-wasip1 textarea_web.k -o "$out/textarea.wasm"
k build --target wasm32-wasip1 reveal_web.k -o "$out/reveal.wasm"
k build --target wasm32-wasip1 counter_web.k -o "$out/counter.wasm"
k build --target wasm32-wasip1 shell_web.k -o "$out/shell.wasm"
cp web/shell.js web/shell.html web/counter.js web/counter.html web/reveal.js web/reveal.html web/textarea.js web/textarea.html hosts/browser.js web/index.html web/story.js web/field.html web/field.js web/geometry.js ../apps/story/assets/{LatinMedium.ttf,Inter-LICENSE} "$out/"
