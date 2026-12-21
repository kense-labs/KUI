#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-../target/kgpui}"
if [[ -d ../../kstudio/node_modules/playwright ]]; then
    export NODE_PATH="${NODE_PATH:+$NODE_PATH:}$PWD/../../kstudio/node_modules"
fi
mkdir -p "$out"
if [[ -z "${WASI_SDK_PATH:-}" && -x ../target/kgpui/wasi-sdk/bin/clang ]]; then
    export WASI_SDK_PATH="$PWD/../target/kgpui/wasi-sdk"
fi
k build clip_test.k -o "$out/clip"
"$out/clip" --trace > "$out/clip.txt"
k build --target wasm32-wasip1 clip_test.k -o "$out/clip.wasm"
node compare_clip.cjs "$out"
k build pro_test.k -o "$out/pro"
"$out/pro" --trace > "$out/pro.txt"
k build --target wasm32-wasip1 pro_test.k -o "$out/pro.wasm"
k build brand_test.k -o "$out/brand"
"$out/brand" --trace > "$out/brand.txt"
k build --target wasm32-wasip1 brand_test.k -o "$out/brand.wasm"
python3 reference_pro.py "$out/reference.alpha" "$out/brand.rgba"
node compare_pro.cjs "$out/pro.txt" "$out/pro.wasm" "$out/reference.alpha"
