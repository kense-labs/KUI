#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")"
out="${1:-../target/kgpui}"
headers="${SDL3_INCLUDE_DIR:-$PWD/../../klang/build/_deps/k_sdl-src/include}"
if [[ ! -f "$headers/SDL3/SDL.h" ]]; then
    echo 'Provide SDL3_INCLUDE_DIR containing SDL3/SDL.h for the SDL version bundled with K gfx.' >&2
    exit 1
fi
export CPATH="$headers${CPATH:+:$CPATH}"
mkdir -p "$out"
for target in windows ime_story textarea_story; do
    k build "$target.k" -o "$out/$target"
done
