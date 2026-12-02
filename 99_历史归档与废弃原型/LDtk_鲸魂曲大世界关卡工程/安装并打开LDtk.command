#!/bin/zsh
set -eu
project="${0:A:h}/whale_requiem.ldtk"
if [[ ! -r "$project" ]]; then
    print -u2 "找不到 whale_requiem.ldtk。请将此启动文件放回地图工程目录。"
    exit 1
fi
for app in "/Applications/LDtk.app" "$HOME/Applications/LDtk.app"; do
    if [[ -d "$app" ]]; then
        exec open -a "$app" "$project"
    fi
done
if open -a LDtk "$project" 2>/dev/null; then
    exit 0
fi
print "下载 macOS 版 LDtk 1.5.3，将 LDtk.app 拖进「应用程序」，再双击本文件。"
print "使用 Homebrew 也可以安装："
print "brew install --cask ldtk"
open "https://ldtk.io/download"
