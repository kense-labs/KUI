#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$PATH:$HOME/.local/bin"

OUT_BIN="${TMPDIR:-/tmp}/kui-site-bin"
(cd "$ROOT" && k build --locked website/site/main.k -o "$OUT_BIN")
rm -rf "$ROOT/website/dist" "$ROOT/website/dist-kui"
"$OUT_BIN" --root "$ROOT"
rm -f "$OUT_BIN"
