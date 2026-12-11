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
print '请选择本次分工：1 关卡设计　2 美术　3 音频　4 程序'
read -r "?输入数字（直接回车取消）：" choice
case "$choice" in
  1) role=designer ;;
  2) role=art ;;
  3) role=audio ;;
  4) role=code ;;
  *) print '已取消。'; finish 0 ;;
esac
python3 "$tool" status --role "$role" || finish $?
read -r "?提交并推送上面列出的修改？输入 y 确认：" answer
[[ "$answer" == [yY] ]] || { print '已取消。'; finish 0; }
python3 "$tool" push --role "$role"
result=$?
if (( result == 3 )); then
  read -r "?已和提示中的负责人核对全部跨角色文件？输入“已核对”继续，回车退出：" answer
  if [[ "$answer" == "已核对" ]]; then
    python3 "$tool" push --role "$role" --force
    result=$?
  fi
fi
finish "$result"
