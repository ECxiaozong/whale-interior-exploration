#!/bin/zsh
cd -- "${0:A:h}" || exit 1
runtime="$HOME/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/bin/python3"
[[ -x "$runtime" ]] || runtime=python3
"$runtime" build_tiled_world.py --同步编辑类型
status_code=$?
if (( status_code != 0 )); then
    read -r '?同步未完成，请查看上方提示。按回车关闭。'
fi
exit "$status_code"
