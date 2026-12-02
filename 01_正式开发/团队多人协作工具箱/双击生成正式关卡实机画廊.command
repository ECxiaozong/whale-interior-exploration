#!/usr/bin/env bash

finish() {
  local status=$1
  printf '\n按回车关闭窗口。'
  IFS= read -r _
  exit "$status"
}

script_dir=$(cd -- "$(dirname -- "$0")" && pwd -P) || finish 1
root=$(cd -- "$script_dir/../.." && pwd -P) || finish 1
if ! python3 -c 'import sys; sys.exit(sys.version_info < (3, 9))' >/dev/null 2>&1; then
  echo '请先安装 Python 3.9 或更新版本，再双击此文件。'
  finish 1
fi

if ! python3 -c 'import PIL' 2>/dev/null; then
  echo '缺少 Pillow，请在终端运行 python3 -m pip install Pillow 后重试。'
  finish 1
fi

cd -- "$script_dir" || finish 1
output="$root/04_策划文档与会议纪要/最新实机画廊"
python3 -B - "$output" <<'PYTHON'
from pathlib import Path
import sys
import doctor_all

try:
    doctor_all.create_gallery(doctor_all.find_godot(None), Path(sys.argv[1]))
except (OSError, ValueError) as exc:
    sys.exit(f"画廊生成失败：{exc}")
PYTHON
status=$?
if (( status == 0 )); then
  open "$output/正式关卡实机画廊总览.png"
  status=$?
fi
finish "$status"
