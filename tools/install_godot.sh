#!/usr/bin/env bash
# Lädt Godot und die Exportvorlagen für Browser, Windows und Linux (für GitHub Actions) mit Prüfsumme.
# Aufruf: tools/install_godot.sh Zielordner [--templates]
set -euo pipefail
VERSION="4.7.2"
BASE="https://github.com/godotengine/godot/releases/download/$VERSION-stable"
TARGET="$1"
mkdir -p "$TARGET" && cd "$TARGET"
fetch() {
	curl -fsSL --retry 4 -o "$1" "$BASE/$1"
	grep " $1\$" SHA512-SUMS.txt | sha512sum -c -
}
curl -fsSL --retry 4 -o SHA512-SUMS.txt "$BASE/SHA512-SUMS.txt"
EDITOR_FILE="Godot_v$VERSION-stable_linux.x86_64"
fetch "$EDITOR_FILE.zip"
unzip -oq "$EDITOR_FILE.zip" && mv "$EDITOR_FILE" godot
if [[ "${2:-}" == "--templates" ]]; then
	TEMPLATES="Godot_v$VERSION-stable_export_templates.tpz"
	fetch "$TEMPLATES"
	FOLDER="$HOME/.local/share/godot/export_templates/$VERSION.stable"
	mkdir -p "$FOLDER"
	unzip -oqj "$TEMPLATES" 'templates/web_nothreads_*' 'templates/windows_release_x86_64*' templates/linux_release.x86_64 templates/version.txt -d "$FOLDER"
	rm "$TEMPLATES"
fi
