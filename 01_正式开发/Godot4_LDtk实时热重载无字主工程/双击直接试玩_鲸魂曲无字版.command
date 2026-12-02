#!/bin/zsh
set -eu
project="${0:A:h}"
godot=/Users/zongyi/Applications/Godot-4.4.1.app/Contents/MacOS/Godot
if [[ ! -d "$project/.godot/imported" ]]; then
  "$godot" --headless --path "$project" --import
fi
exec "$godot" --path "$project" "$@"
