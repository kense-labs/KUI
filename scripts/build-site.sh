#!/usr/bin/env bash
# Build the organization website without a Node, Astro or TypeScript toolchain.
set -euo pipefail
root="$(cd "$(dirname "$0")/.." && pwd)"
cd "$root"
python3 scripts/check-site-inputs.py
cargo run --locked -p kui-build -- build
cargo run --locked -p kui-build -- verify-preview
./scripts/build-web.sh
staging="$(mktemp -d "${TMPDIR:-/tmp}/kui-site.XXXXXXXX")"
trap 'rm -rf "$staging"' EXIT
cargo build --locked --profile wasm-release --target wasm32-unknown-unknown -p kui-site-client
wasm-bindgen --target web --no-typescript --out-name site --out-dir "$staging/client" \
  "${CARGO_TARGET_DIR:-$root/target}/wasm32-unknown-unknown/wasm-release/kui_site_client.wasm"
python3 "$root/scripts/strip-wasm-names.py" "$staging/client/site_bg.wasm"
KUI_RELEASE="${KUI_RELEASE:-$(git rev-parse HEAD)}" cargo run --locked -p kui-site -- "$staging/site" "$staging/client"
mkdir -p website/dist
rsync -a --delete "$staging/site/" website/dist/
