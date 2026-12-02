#!/bin/bash
set -euo pipefail

project="$(cd "$(dirname "$0")" && pwd -P)"
world="$(dirname "$project")/Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"
if [[ ! -f "$world" ]]; then
  echo "找不到正式大世界：$world" >&2
  exit 1
fi

summary="$(dirname "$project")/团队多人协作工具箱/summarize_playtest.py"
if [[ ! -f "$summary" ]] || ! command -v python3 >/dev/null; then
  echo "生成复盘需要 Python 3 和团队工具箱里的 summarize_playtest.py。" >&2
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

logs="$(dirname "$(dirname "$project")")/04_策划文档与会议纪要/试玩遥测记录"
mkdir -p "$logs"
session="$(mktemp -d "${TMPDIR:-/tmp}/whale-requiem.XXXXXXXX")"
trap 'rm -f "$session/save.json" "$session/report.md"; rmdir "$session"' EXIT
base="$logs/playtest_$(date +%Y%m%d_%H%M%S)_$$"
if [[ -e "$base.jsonl" || -e "$base.md" ]]; then
  echo "本场文件名已存在，请重新启动。" >&2
  exit 1
fi

status=0
WR_PLAYTEST_SAVE="$session/save.json" "$godot" --path "$project" "$@" -- \
  "--world-path=$world" --playtest-log "$base.jsonl" || status=$?
python3 "$summary" "$base.jsonl" > "$session/report.md"
mv "$session/report.md" "$base.md"
cat "$base.md"
echo "复盘已保存到 $base.md"
if [[ -t 0 ]]; then
  read -r -p "按回车关闭终端。" || true
fi
exit "$status"
