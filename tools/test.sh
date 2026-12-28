#!/usr/bin/env bash
# Importiert das Projekt und führt alle Testdateien parallel ohne Grafik aus.
# Aufruf: tools/test.sh [Filter]      Godot-Pfad über Variable GODOT änderbar.
set -uo pipefail
cd "$(dirname "$0")/.."
GODOT="${GODOT:-godot}"
OUT="$(mktemp -d)"
trap 'rm -rf "$OUT"' EXIT
"$GODOT" --headless --path . --import >"$OUT/import.log" 2>&1
if grep -E "SCRIPT ERROR|Parse Error|ERROR:" "$OUT/import.log"; then
	echo "Import meldet Fehler"; exit 1
fi
declare -A PIDS
for file in tests/test_*.gd; do
	name="$(basename "$file" .gd)"
	[[ "$name" == test_case ]] && continue
	if [[ $# -gt 0 ]] && ! grep -q -- "$1" <<<"$name $(cat "$file")"; then continue; fi
	while (( $(jobs -rp | wc -l) >= $(nproc) )); do wait -n || true; done
	"$GODOT" --headless --path . -s tests/run_tests.gd -- "$name" "${1:-}" >"$OUT/$name.txt" 2>&1 &
	PIDS[$name]=$!
done
status=0
for name in "${!PIDS[@]}"; do
	wait "${PIDS[$name]}" || status=1
	sed '/^Godot Engine/d;/^$/d' "$OUT/$name.txt"
done
[[ ${#PIDS[@]} -eq 0 ]] && { echo "Kein Test passt zum Filter"; exit 1; }
[[ $status -eq 0 ]] && echo "ERGEBNIS: alle Tests bestanden" || echo "ERGEBNIS: FEHLER"
exit $status
