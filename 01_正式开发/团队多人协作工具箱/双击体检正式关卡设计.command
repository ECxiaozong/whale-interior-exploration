#!/usr/bin/env bash

finish() {
  local status=$1
  printf '\n按回车关闭窗口。'
  IFS= read -r _
  exit "$status"
}

script_dir=$(cd -- "$(dirname -- "$0")" && pwd -P) || finish 1
root=$(cd -- "$script_dir/../.." && pwd -P) || finish 1
if ! python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))' >/dev/null 2>&1; then
  echo '请先安装 Python 3.10 或更新版本，再双击此文件。'
  finish 1
fi

python3 "$root/01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_room_design.py" --strict
finish $?
