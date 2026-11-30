#!/usr/bin/env bash
# Build the KUI gallery and slim Kense showcase WASM hosts and bind JS glue.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

rustup target add wasm32-unknown-unknown >/dev/null
BINDGEN_VERSION=$(awk '/^name = "wasm-bindgen"$/ {getline; gsub(/"/,"",$3); print $3; exit}' Cargo.lock)
if ! command -v wasm-bindgen >/dev/null 2>&1 || [[ "$(wasm-bindgen --version)" != "wasm-bindgen $BINDGEN_VERSION" ]]; then
  echo "installing wasm-bindgen-cli…"
  cargo install wasm-bindgen-cli --locked --version "=$BINDGEN_VERSION"
fi

TARGET_DIR="${CARGO_TARGET_DIR:-$ROOT/target}"

# 1. Slim Kense homepage runtime (4 product workbenches only, ~90% smaller than full catalog).
cargo build -p kui-web --target wasm32-unknown-unknown --profile wasm-release --features showcase-only
KENSE_STAGE="$(mktemp -d "${TMPDIR:-/tmp}/kui-kense-pkg.XXXXXXXX")"
trap 'rm -rf "$KENSE_STAGE"' EXIT
wasm-bindgen \
  --target web --no-typescript \
  --out-dir "$KENSE_STAGE" \
  "$TARGET_DIR/wasm32-unknown-unknown/wasm-release/kui_web.wasm"
python3 "$ROOT/scripts/strip-wasm-names.py" "$KENSE_STAGE/kui_web_bg.wasm"
python3 "$ROOT/scripts/package-web-preview.py" --kense "$KENSE_STAGE"

# 2. Full 396-component KUI gallery runtime (reuses compiled dependencies from wasm-release).
cargo build -p kui-web --target wasm32-unknown-unknown --profile wasm-release
OUT="$ROOT/apps/web/www/pkg"
rm -rf "$OUT"
mkdir -p "$OUT"
wasm-bindgen \
  --target web --no-typescript \
  --out-dir "$OUT" \
  "$TARGET_DIR/wasm32-unknown-unknown/wasm-release/kui_web.wasm"

python3 "$ROOT/scripts/strip-wasm-names.py" "$OUT/kui_web_bg.wasm"
python3 "$ROOT/scripts/package-web-preview.py"
echo "KUI WASM gallery ready: apps/web/www/"
echo "Serve with: python3 -m http.server -d apps/web/www 8080"
