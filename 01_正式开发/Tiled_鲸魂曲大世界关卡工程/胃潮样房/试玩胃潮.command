#!/bin/zsh
set -eu
cd "$(dirname "$0")"
engine="$HOME/Applications/Godot-4.4.1.app/Contents/MacOS/Godot"
[[ -x "$engine" ]] || engine="/Applications/Godot.app/Contents/MacOS/Godot"
[[ -x "$engine" ]] || engine="$(command -v godot)"
exec "$engine" --path "$PWD/../../Godot4_LDtk实时热重载无字主工程" --script "$PWD/preview.gd" "$@" -- --world-path="$PWD/胃潮.world" --start-room="${GASTRIC_START:-A2_HULK}"
