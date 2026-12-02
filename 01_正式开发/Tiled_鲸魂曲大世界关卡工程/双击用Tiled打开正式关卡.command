#!/bin/zsh
cd "$(dirname "$0")" || exit 1
for app in "/Applications/Tiled.app" "$HOME/Applications/Tiled.app"; do
    if [ -d "$app" ]; then
        exec /usr/bin/open -a "$app" --args \
            --project "$PWD/whale_requiem.tiled-project" \
            "$PWD/正式关卡/正式大世界.world" \
            "$PWD/正式关卡/01_第一幕_口腔/A1_01.tmj"
    fi
done
echo "请先安装 Tiled 1.12.2 到「应用程序」文件夹。"
read -k 1 "?按任意键关闭..."
