#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$PATH:$HOME/.local/bin"

# 1. Export static Frame-0 bilingual DrawLists for instant zero-flash initial paint & fallback.
OUT_BIN="${TMPDIR:-/tmp}/kui-web-bin"
(cd "$ROOT" && k build --locked -O0 apps/web/main.k -o "$OUT_BIN")
mkdir -p "$ROOT/apps/web/www/frames"
"$OUT_BIN" --export-frames "$ROOT/apps/web/www/frames"
rm -f "$OUT_BIN"

# 2. Resolve or install official WASI SDK 25 for pure-K browser WebAssembly compilation.
resolve_wasi_sdk() {
  if [ -n "${WASI_SDK_PATH:-}" ] && [ -x "$WASI_SDK_PATH/bin/clang" ]; then
    echo "$WASI_SDK_PATH"
    return 0
  fi
  for cand in \
    "${RUNNER_TEMP:-/nonexistent}/kui-wasi-sdk"/wasi-sdk-25* \
    "${TMPDIR:-/tmp}/kui-wasi-sdk"/wasi-sdk-25* \
    "/opt/wasi-sdk" \
    "$HOME/.local/wasi-sdk"; do
    if [ -x "$cand/bin/clang" ]; then
      echo "$cand"
      return 0
    fi
  done

  local os arch asset url cache_dir
  os="$(uname -s)"
  arch="$(uname -m)"
  case "${os}:${arch}" in
    Linux:x86_64)         asset="wasi-sdk-25.0-x86_64-linux.tar.gz" ;;
    Linux:aarch64|Linux:arm64) asset="wasi-sdk-25.0-arm64-linux.tar.gz" ;;
    Darwin:arm64)         asset="wasi-sdk-25.0-arm64-macos.tar.gz" ;;
    Darwin:x86_64)        asset="wasi-sdk-25.0-x86_64-macos.tar.gz" ;;
    *)
      echo "error: unsupported host for WASI SDK auto-install: ${os}/${arch}" >&2
      return 1
      ;;
  esac

  cache_dir="${RUNNER_TEMP:-${TMPDIR:-/tmp}}/kui-wasi-sdk"
  mkdir -p "$cache_dir"
  url="https://github.com/WebAssembly/wasi-sdk/releases/download/wasi-sdk-25/${asset}"
  echo "==> Downloading ${asset} for pure-K WebAssembly build..." >&2
  curl -fsSL "$url" | tar -xz -C "$cache_dir"
  for cand in "$cache_dir"/wasi-sdk-25*; do
    if [ -x "$cand/bin/clang" ]; then
      echo "$cand"
      return 0
    fi
  done
  echo "error: failed to locate clang inside extracted WASI SDK under $cache_dir" >&2
  return 1
}

WASI_SDK_PATH="$(resolve_wasi_sdk)"
export WASI_SDK_PATH

# 3. Compile the exact pure-K KUI engine (all 396 components + kui_story) into browser WebAssembly.
(cd "$ROOT" && k build --locked -O0 --target wasm32-wasip1 --stack-reserve 2400K \
  --cc "$ROOT/scripts/wasi-clang.sh" \
  apps/web/wasm.k -o "$ROOT/apps/web/www/kui_web.wasm")

echo "ok: built KUI pure-K WebAssembly runtime (kui_web.wasm) and exported bilingual DrawList frames"
