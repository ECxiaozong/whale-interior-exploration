#!/usr/bin/env bash

finish() {
  local status=$1
  printf '\n按回车关闭窗口。'
  IFS= read -r _
  exit "$status"
}

script_dir=$(cd -- "$(dirname -- "$0")" && pwd -P) || finish 1
root=$(cd -- "$script_dir/.." && pwd -P) || finish 1
if ! python3 -c 'import sys; sys.exit(sys.version_info < (3, 9))' >/dev/null 2>&1; then
  echo '请先安装 Python 3.9 或更新版本，再双击此文件。'
  finish 1
fi

if ! python3 -c 'import PIL' 2>/dev/null; then
  echo '缺少 Pillow，请在终端运行 python3 -m pip install Pillow 后重试。'
  finish 1
fi

if (( $# == 0 )); then
  printf '请拖入一个 PNG 或文件夹后按回车（直接回车检查美术资产目录）：'
  IFS= read -r target
  if [[ -z "$target" ]]; then
    target="$script_dir"
  elif [[ ! -e "$target" ]]; then
    # Finder 拖入的路径可能含引号或反斜杠转义。
    target=$(python3 -c '
import shlex, sys
try:
    paths = shlex.split(sys.argv[1])
except ValueError:
    sys.exit("路径引号不完整，请重新拖入。")
if len(paths) != 1:
    sys.exit("请一次拖入一个 PNG 或文件夹。")
print(paths[0])' "$target") || finish 1
  fi
  set -- "$target"
fi

status=0
for target in "$@"; do
  python3 "$root/02_权威美术与音频资产/verify_art_delivery.py" -- "$target" || status=$?
done
finish "$status"
