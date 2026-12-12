# 一边画，一边玩

### 1 · 左屏打开地图

首选中文 Tiled 1.12.2。打开同级 **Tiled_鲸魂曲大世界关卡工程/whale_requiem.world**，在世界中选中 R01，编辑 **rooms/R01.tmj**。游戏会监听世界索引、每个房间及其引用的图块集。

使用 LDtk 1.5.3 时，把同级目录 **LDtk_鲸魂曲大世界关卡工程** 里的 **whale_requiem.ldtk** 拖进去。主索引列出 R01～R30 和 SEA。开启分房保存后，每个房间写入独立的 .ldtkl；游戏会自动监听这些文件。先选 R01，把 LDtk 窗口放在左边。

如果拿到的是单独一个 Godot 文件夹，就打开本目录里的 **assets/levels/whale_requiem.ldtk**。它有 R01～R06 和 SEA。游戏依次查找同级 Tiled 世界、同级 LDtk 世界和这份七房样例。

### 2 · 右屏双击试玩

双击 **双击直接试玩_鲸魂曲无字版.command**。第一次打开时，等终端完成素材导入，游戏窗口会自动出现。把它放到右边，点一下窗口，用 A、D 走动、空格跳跃。靠近祭坛时，看右上角的动物图标亮起。

需要在 Godot 里看场景和资源时，双击 **双击用Godot打开编辑.command**。两个入口都使用这台 Mac 的 Godot 4.4.1。

### 3 · 画一格，看右屏

在 Tiled 的 **地形墙体** 层选一块脆岩（LDtk 对应 **Terrain → BrittleRock**），在角色旁边的空地画一格，按 **⌘S**。右屏边缘会闪一下绿色，并响起轻轻的提示音。再试着在 **机关与实体** 层（LDtk 中为 **Entities**）移动一个橙子。角色会保留生命和已获得的能力；新墙占住角色的位置时，角色会回到本房的安全出生点。

如果没有看到变化，先确认左屏编辑的是右屏角色所在的房间和同一份地图，然后点回游戏按 **F2**。Mac 将功能键用作亮度键时，按 **fn + F2**。新增同级完整地图后，重新双击试玩入口即可切换过去。

| 动作 | 键盘 | 手柄 |
| --- | --- | --- |
| 移动、给虾瞄准 | WASD 移动，方向键瞄准射击 | 左摇杆 / 十字键 |
| 双向瓣膜下穿 | 按住 S 再按空格 | 左摇杆向下 + A |
| 跳跃 | 空格 / Z | A |
| 虾射击 | J / X | RT |
| 河豚充气或放气 | K / 短按 C | LB |
| 戴章鱼帽、吸附 | 按住 L / V | 按住 RB |
| 切换材质纹样 | C 按住约半秒后松开 | |
| 暂停或继续 | Esc | Start |
| 受困回祭坛 | Esc → 祭坛图标 | 未存进度按普通死亡回退，首次存档前回起点 |
| 开发试玩时跳到下一房 | F1 | |
| 手动重读地图 | F2 | |

## 交接验收

在本目录打开终端，运行下方第一行检查地图结构、门和出生点、资源引用及素材字节。第二行会在 Godot 里实际创建房间、测试物理，再修改一份临时地图来测量保存响应。测试副本位于本工程的 .godot 目录，正常结束时自动清除。有同级 Tiled 世界时，还会报告完整 31 房副本的加载时间，以及只保存 R02 到场景更新的毫秒数，两项上限均为 200 ms。

```sh
python3 validate_ldtk_godot.py
python3 validate_ldtk_godot.py --godot /Users/zongyi/Applications/Godot-4.4.1.app/Contents/MacOS/Godot
```

静态通过会打印 `STATIC_LDTK_GODOT_PASS`。宿主运行通过还会打印 `WORDLESS_HUD_PASS`、`LDTK_HOT_RELOAD_PASS`、`LDTK_EXTERNAL_HOT_RELOAD_PASS`、`TILED_HOT_RELOAD_PASS` 和 `GODOT_LDTK_WORDLESS_PASS`。要单测七房样例，可在第二行末尾加 `--ldtk-path=assets/levels/whale_requiem.ldtk`。直接启动 Godot 时，地图参数 `--world-path=` 或 `--ldtk-path=` 放在 `--` 后，例如 `./双击直接试玩_鲸魂曲无字版.command -- --ldtk-path=/完整路径/地图.ldtk`。
