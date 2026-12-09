#!/usr/bin/env bash
# ÄMBER 64 fordítása (haxe64 + llvm-mos). Használat: ./build.sh [--run] [-D autoplay]
set -euo pipefail
cd "$(dirname "$0")"
HAXE64="${HAXE64:-$HOME/Develop/haxe-c64/bin/haxe64}"
VICE="${VICE:-$HOME/.local/opt/vice/bin/x64sc}" "$HAXE64" -cp src -main Main -o build/amber64.prg "$@"
