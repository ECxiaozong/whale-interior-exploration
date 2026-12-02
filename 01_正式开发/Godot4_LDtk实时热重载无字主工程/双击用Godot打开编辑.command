#!/bin/zsh
set -eu
exec /Users/zongyi/Applications/Godot-4.4.1.app/Contents/MacOS/Godot --editor --path "${0:A:h}"
