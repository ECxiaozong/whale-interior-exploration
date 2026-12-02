#!/bin/bash
set -eu

project="$(cd "$(dirname "$0")" && pwd -P)"
world="$(dirname "$project")/Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
if [[ ! -f "$world" ]]; then
  echo "找不到正式大世界：$world" >&2
  exit 1
fi

binary_suffix="Contents/MacOS/Godot"
candidates=("$HOME/Applications/Godot-4.4.1.app/$binary_suffix" "/Applications/Godot-4.4.1.app/$binary_suffix"
            "$HOME/Applications/Godot.app/$binary_suffix" "/Applications/Godot.app/$binary_suffix" godot godot4)
if [[ -n "${GODOT_BIN:-}" ]]; then candidates=("$GODOT_BIN"); fi
godot=""
for candidate in "${candidates[@]}"; do
  if binary="$(command -v "$candidate")" && [[ "$("$binary" --version)" == 4.4.1.* ]]; then
    godot="$binary"
    break
  fi
done
if [[ -z "$godot" ]]; then
  echo "请将 GODOT_BIN 设为 Godot 4.4.1 可执行文件的完整路径。" >&2
  exit 1
fi
if [[ ! -d "$project/.godot/imported" ]]; then
  "$godot" --headless --path "$project" --import
fi

# 继承正式主场景，只在本次试玩关闭磁盘存档；祭坛仍可作为本局复活点。
session="$(mktemp -d "${TMPDIR:-/tmp}/whale-requiem.XXXXXXXX")"
trap 'rm -f "$session/play.tscn"; rmdir "$session"' EXIT
cat > "$session/play.tscn" <<'SCENE'
[gd_scene load_steps=2 format=3]
[ext_resource type="PackedScene" path="res://scenes/main.tscn" id="1"]
[node name="WhaleRequiem" instance=ExtResource("1")]
save_enabled = false
SCENE
"$godot" --path "$project" "$session/play.tscn" "$@" -- "--world-path=$world"
