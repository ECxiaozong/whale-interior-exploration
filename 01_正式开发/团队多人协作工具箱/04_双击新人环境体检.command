#!/bin/zsh
cd -- "${0:A:h:h}" || exit 1
tool="团队多人协作工具箱/team_sync.py"
finish() {
  local result=$1
  read -r "?按回车关闭窗口。"
  exit "$result"
}
if ! command -v python3 >/dev/null || ! python3 -c 'import sys; sys.exit(sys.version_info < (3, 10))'; then
  print '请先安装 Python 3.10 或更新版本，再双击此文件。'
  finish 1
fi
python3 "$tool" doctor
finish $?
