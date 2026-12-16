#!/usr/bin/env bash
# WASI SDK clang wrapper for `k build --target wasm32-wasip1`.
# Tunes clang optimization for compact fast-loading browser WASM (`-Os` + `--strip-all`)
# and exports the pure-K story ABI symbols on the final link step.
set -euo pipefail

if [ -z "${WASI_SDK_PATH:-}" ]; then
  echo "error: WASI_SDK_PATH is not set" >&2
  exit 1
fi

CLANG="$WASI_SDK_PATH/bin/clang"
is_compile=0
args=()
for arg in "$@"; do
  if [ "$arg" = "-c" ]; then
    is_compile=1
  fi
  if [ "$arg" = "-O2" ] || [ "$arg" = "-O3" ]; then
    args+=("-Os" "-fno-inline-functions")
  else
    args+=("$arg")
  fi
done

if [ "$is_compile" = "1" ]; then
  exec "$CLANG" "${args[@]}"
else
  exec "$CLANG" "${args[@]}" \
    -Wl,--strip-all \
    -Wl,--export=malloc \
    -Wl,--export=kui_wasm_req_buf \
    -Wl,--export=kui_wasm_step \
    -Wl,--export=kui_wasm_res_buf
fi
