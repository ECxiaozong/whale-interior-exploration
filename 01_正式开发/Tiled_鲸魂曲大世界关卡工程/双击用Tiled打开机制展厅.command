#!/bin/zsh
cd "$(dirname "$0")" || exit 1
for app in "/Applications/Tiled.app" "$HOME/Applications/Tiled.app"; do
    if [ -d "$app" ]; then
        exec /usr/bin/open -a "$app" --args \
            --project "$PWD/whale_requiem.tiled-project" \
            "$PWD/示例/02_机制与知识锁展厅/机制与知识锁展厅.world" \
            "$PWD/示例/02_机制与知识锁展厅/01_基础机制与环境墙面/B01_基础移动跳跃与单向骨台.tmj"
    fi
done
echo "请先安装 Tiled 1.12.2 到「应用程序」文件夹。"
read -k 1 "?按任意键关闭..."
