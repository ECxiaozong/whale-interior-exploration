#!/bin/zsh
cd -- "${0:A:h}" || exit 1
for app in /Applications/Tiled.app "$HOME/Applications/Tiled.app"; do
    if [[ -d "$app" ]]; then
        print '界面语言可在 Tiled 的偏好设置中选择「简体中文」。打开世界后，双击一个房间即可编辑。'
        exec /usr/bin/open -a "$app" --args --project "$PWD/whale_requiem.tiled-project" "$PWD/示例/01_30房大世界参考/30房大世界参考.world" "$PWD/示例/01_30房大世界参考/01_第一幕_口腔/R01.tmj"
    fi
done
print '尚未找到 Tiled。可在终端执行下面的命令安装，再双击本文件。'
print 'brew install --cask tiled'
read -r '?按回车关闭。'
exit 1
