# 《鲸魂曲》五分钟画出第一段关卡

双击本目录的 **安装并打开LDtk.command**。装过 LDtk 的 Mac 会直接打开 **whale_requiem.ldtk**。第一次使用时，在下载页选 **1.5.3 → macOS**，把 LDtk.app 拖进「应用程序」，再双击一次启动文件。[LDtk 官方下载](https://ldtk.io/download/)

## 多人画图时打开哪个文件？

装好 LDtk 后，每个人都只需双击 **whale_requiem.ldtk**。打开后，**R01～R30 和终点 SEA 都在同一张连续的世界画布上**。双击一个房间就能进去画。想找回访门或归途岔路，可以先看[大世界总览图](./00_LDtk_30房大世界总览图.png)。

按 **⌘S** 时，LDtk 会把各房间的内容分别保存在 `whale_requiem/R01.ldtkl` 到 `whale_requiem/R30.ldtkl`，终点保存在 `whale_requiem/SEA.ldtkl`。比如你在 R01 画墙，同伴在 R02 画水，两人改的是不同文件，这两处绘制在 Git 里合并时不会冲突。移动整个房间、改房间属性或改共用的图层与实体定义还会改到主文件，先跟同伴约好由谁操作。

移动或分享工程时，请把 **whale_requiem.ldtk**、**whale_requiem/** 房间文件夹和 **assets/** 图集文件夹一起带走，保持原来的相对位置。

## 1　画墙 · Terrain

进入 **R01**，在图层列表选 **Terrain**，在值列表选 **HardBone**。在地面上方的空处画一个 **2 × 2 格**的小方块，再向右添一格。每格是 16 像素，外沿、内角和接缝会跟着邻格自动更新。画错可按 **⌘Z**。

| 画笔 | 作用 | 画笔 | 作用 |
| --- | --- | --- | --- |
| HardBone | 硬骨，可借力反冲 | BrittleRock | 可被虾枪击碎的脆岩 |
| SoftFlesh | 软肉壁 | Mucus | 黏液壁 |
| OneWayBone | 可从下方穿过的骨台 | ExitTeeth | 终点的封口齿 |

## 2　画水和风 · Fluids

在 **R02** 选 **Fluids → Water**，沿已有水池向旁边多画一列。把水画到两格深，最上方有波纹，下面会换成水体。选 **Acid** 可画胃酸。水池底和两岸画在 **Terrain** 层，中间留给液体。

**WindUp、WindLeft、WindRight** 分别是向上、向左、向右的风区。编辑器借用流体图集显示范围，方向看画笔名。**MirrorWater** 是镜水。房间属性里的 `mirror_y` 从房间顶边向下按像素计，`-1` 表示没有镜线。

## 3　拖机关，给压力板接闸门 · Entities

到 **R08**，选 **Entities**。先点已有的 **Plate** 看连线，再试着在空地摆一套自己的机关。

1. 从实体面板选 **Gate**，点地面上方放下。选中它，把 `channel` 填成 `test_gate`，把 `requires_plates` 填成 **1**。
2. 在门前放一块 **Plate**，把 `channel` 也填成 `test_gate`。点 `linked_gate` 旁的实体选择按钮，再点画布上刚放的闸门。重新选中压力板，连线应指向这道门。
3. 在板旁放一个 **Crate**。用选择工具拖动箱子或压力板，可以调整站位。要做双板门，再放一块板，两块板都连这道门，把门的 `requires_plates` 改成 **2**。试玩时可用箱子压住一块，角色站上另一块。

房间之间用 **ExitDoor** 接 **Spawn**。例如 R01 的出口填 `target_room = R02`、`target_spawn = from_r01`，就会落到 R02 中 `spawn_id = from_r01` 的出生点。同一房间内为每个出生点取不同的名字。

## 4　保存并检查房间

在 R01 画一小段硬骨，按 **⌘S**。关闭工程，重新双击 **whale_requiem.ldtk**，在世界画布上进入 R01，就能检查刚保存的改动。

同级的 **Godot4_LDtk实时热重载无字主工程** 已原生支持读取并实时监听主文件与全部 31 个 `.ldtkl` 分房文件：左边 LDtk 里按 **⌘S** 保存单间房，右边开着的 Godot 试玩窗口约 **150 ms** 内原地热刷新，保留当前能力与血量。

<details>
<summary>制作人员 · 重建与验收</summary>

日常画图只需保存。**运行生成器会用蓝图重建整份地图，覆盖之后的手绘修改**。重建前请另存一份。检验命令只读取文件。

在本目录使用带 Pillow 的 Python 3.10 或更高版本。重建需要同级的完整关卡蓝图、灰盒工程和场景瓦片包；单独检验只需要本目录。

```sh
python3 -B build_ldtk_world.py
python3 -B validate_ldtk_world.py
```

成功时最后两行依次是 `LDTK_EXTERNAL_LEVELS_PASS` 和 `LDTK_WORLD_PASS`。生成器使用灰盒的实测碰撞层，保留平台、液深、风区、出入口和高低路坐标。回程合流门与回访门在三个房间里上下分层，便于独立触发。原本完全干燥的房间在上方侧壁加了封闭的两格积水，使每房的流体图层都有可见样例。SEA 由灰盒海岸画面转成可编辑的格子。

随附的校验架构取自 [LDtk v1.5.3 官方 JSON Schema](https://github.com/deepnight/ldtk/blob/v1.5.3/docs/JSON_SCHEMA.json)。

</details>
