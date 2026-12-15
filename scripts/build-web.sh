#!/usr/bin/env bash
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export PATH="$PATH:$HOME/.local/bin"

OUT_BIN="${TMPDIR:-/tmp}/kui-web-bin"
(cd "$ROOT" && k build --locked apps/web/main.k -o "$OUT_BIN")
mkdir -p "$ROOT/apps/web/www/frames"
"$OUT_BIN" --export-frames "$ROOT/apps/web/www/frames"
rm -f "$OUT_BIN"
echo "ok: built KUI web preview host and exported bilingual DrawList frames"
