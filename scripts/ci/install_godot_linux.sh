#!/usr/bin/env bash
set -euo pipefail

GODOT_VERSION="${GODOT_VERSION:-4.7-stable}"
INSTALL_DIR="${GODOT_INSTALL_DIR:-$HOME/.local/opt/godot-$GODOT_VERSION}"
TEMPLATE_VERSION="${GODOT_VERSION/-/.}"
BASE_URL="https://github.com/godotengine/godot/releases/download/$GODOT_VERSION"
TEMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TEMP_DIR"' EXIT
EDITOR_ARCHIVE="Godot_v${GODOT_VERSION}_linux.x86_64.zip"

mkdir -p "$INSTALL_DIR" "$HOME/.local/share/godot/export_templates/$TEMPLATE_VERSION"
curl --fail --location --retry 3 "$BASE_URL/$EDITOR_ARCHIVE" -o "$TEMP_DIR/$EDITOR_ARCHIVE"
curl --fail --location --retry 3 "$BASE_URL/SHA512-SUMS.txt" -o "$TEMP_DIR/SHA512-SUMS.txt"
(cd "$TEMP_DIR" && sha512sum --check --ignore-missing SHA512-SUMS.txt)
python3 -c 'import sys, zipfile; zipfile.ZipFile(sys.argv[1]).extractall(sys.argv[2])' \
	"$TEMP_DIR/$EDITOR_ARCHIVE" "$INSTALL_DIR"

GODOT_BIN="$(find "$INSTALL_DIR" -maxdepth 1 -type f -name 'Godot_*_linux.x86_64' -print -quit)"
if [[ -z "$GODOT_BIN" ]]; then
	printf 'Godot executable was not found in %s\n' "$INSTALL_DIR" >&2
	exit 1
fi
chmod +x "$GODOT_BIN"
python3 "$(dirname "${BASH_SOURCE[0]}")/download_godot_web_template.py" \
	"$HOME/.local/share/godot/export_templates/$TEMPLATE_VERSION"
"$GODOT_BIN" --version
printf 'GODOT_BIN=%s\n' "$GODOT_BIN" >> "${GITHUB_ENV:-/dev/null}"
