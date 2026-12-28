#!/usr/bin/env bash
# Erstellt die Browser-Version in build/web.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
mkdir -p build/web && touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . --export-release Web build/web/index.html 2>&1 | tee build/export.log
if grep -E "SCRIPT ERROR|ERROR:" build/export.log; then exit 1; fi
test -s build/web/index.wasm && test -s build/web/index.pck
