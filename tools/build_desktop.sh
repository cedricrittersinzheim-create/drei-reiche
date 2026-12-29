#!/usr/bin/env bash
# Erstellt die Versionen für Windows und Linux in build/windows und build/linux.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
mkdir -p build/windows build/linux && touch build/.gdignore
"$GODOT" --headless --path . --import >/dev/null 2>&1
"$GODOT" --headless --path . --export-release Windows build/windows/DreiReiche.exe 2>&1 | tee build/export.log
"$GODOT" --headless --path . --export-release Linux build/linux/DreiReiche.x86_64 2>&1 | tee -a build/export.log
if grep -E "SCRIPT ERROR|ERROR:" build/export.log; then exit 1; fi
test -s build/windows/DreiReiche.exe && test -s build/linux/DreiReiche.x86_64
