# Whale 房间工具

在仓库根目录运行 `./whale`，Windows 用 `python whale.py`，也可用 `python3 whale.py`。需要 Python 3.10+ 和工程已有的 Pillow。实机截图和回放用 Godot 4.4.1，支持 `GODOT_BIN` 或 `--godot 路径`。首次克隆先用 Godot 导入主工程。

房间数据仍由 Tiled 的 `.tmj` 与 `正式大世界.world` 保存。CLI 和 Python 共用一套读写逻辑。只在自己认领的房间写入，新房限第 3–6 幕，先保存 Tiled 中的未保存编辑。工具检查磁盘版本，无法识别其他人尚未保存的编辑。

先看[沙盒施工、设计意图、可达性分析和回放案例](analysis.md)。建议用 `./whale sandbox create draft` 建立独立副本，施工时加 `./whale --sandbox draft ...`。

施工 Agent 负责随改图维护设计意图。无改动的旧房无需补档。第 3–6 幕的核心谜题可在施工 JSON 顶层传入 `intent`，也可用 `Room.save(intent=...)`。已有目标会保留，玩法布局变动后需复核。详见[意图和验证流程](analysis.md#3-由施工-agent-维护设计意图)。

| 要解决的问题 | 在沙盒中使用 |
|---|---|
| 现有设计要求、证据和待核实项 | `./whale --sandbox draft intent show A3_05` |
| 没有专用测试时，能否从入口走到目标 | `./whale --sandbox draft room solve A3_05 --spawn from_A3_04 --ability shrimp,puffer --target 5` |
| 地图和候选路线改了哪里 | `./whale --sandbox draft room diff A3_05 --out .whale/reports/diff` |
| 哪些邻房、存档字段、实走脚本需要复核 | `./whale --sandbox draft room impact A3_05 --json` |
| 两扇门进的是同一舱吗，果龛是折返还是捷径 | `./whale --sandbox draft world chambers --act 4` |

## 改完房间后复验

先看选中的房间、出口和脚本。完整检查会用临时工程运行 Godot，可用 `--out` 保存离线 HTML 和 JSON 报告。

```sh
./whale verify --changed --plan
./whale verify --changed --out .whale/reports/current
./whale verify --since origin/main --json
./whale verify --act 3
./whale verify --all
./whale world transitions --from A3_11 --to A3_13
./whale intent coverage --act 3
./whale world regressions --details
```

`verify` 在全图格式、接缝和历史问题检查之后，按选定范围检查松手落点，运行实走脚本并核对可执行意图。只想查一间房用 `verify --room A3_13`。详见[范围与证据说明](analysis.md#5-自动回归与换房证据)。

## 分幕精修与全图审查

查看[六幕实机样板、配方和检查范围](styles.md)。`room style` 检查视觉，`world audit` 筛查风格和动线，`room check` 与 `room review` 仍负责验收。

```sh
./whale world audit --act 2 --json
./whale room style A2_21 --strict
./whale --sandbox draft room dress A2_22 --auto --polish --dry-run --diff
```

## 先看现状

```sh
./whale room list --act 3
./whale room inspect A3_02 --ascii
./whale entity list A3_02 --json
./whale entity list
./whale entity describe PressurePlate
./whale world graph --json
./whale world chambers --act 4 --json
./whale world check --seams
```

- `--json` 输出单个 JSON 值。退出码 0 表示命令成功，1 表示严格检查未通过，2 表示参数、文件、数据或子进程出错。图分析与 inspect 提供诊断信息，验收请用 check。
- `room build` 和 `sandbox apply` 默认预览，加 `--write` 才写入。其他施工命令默认写入，**只预览使用 `--dry-run`**。`--diff` 不改变写入方式，增加逐格 `[x,y,旧GID,新GID]`、对象变更或注册详情。它不列出所有地图元数据，提交前仍要看 Git 差异。
- 坐标从左上角 0 开始，每格 16 像素。`--rect` 用 x,y,宽,高，尺寸写作 32x18。实体输入按玩法矩形左上角定位，查询输出 `body_px` 为像素。负坐标可写 `--at=-32,0`。

## 用一份 JSON 试搭和验收

从根目录执行下面的命令。示例使用独立沙盒和未占用的房号，演示双层白模、风道、骨箱、压力板和闸门。它没有跨房出口，只用于试搭。这里故意省略设计说明，可查看自动生成的草稿，再用实机输入走到上舱边缘。

```sh
./whale sandbox create demo
./whale --sandbox demo room build A3_95 whale_tools/examples/whitebox.json --diff
./whale --sandbox demo room build A3_95 whale_tools/examples/whitebox.json --write
./whale --sandbox demo intent show A3_95
./whale --sandbox demo room solve A3_95 --spawn start --target 10,7 --ability base --out .whale/reports/whitebox
./whale --sandbox demo room review A3_95 --whitebox --mode godot --out .whale/reports/whitebox
```

- [施工文件](examples/whitebox.json)可用 `-` 从标准输入读取。`create` 指定新房的 size、fill、camera，省略时编辑已有房间。`register: [x, y]` 可选，按世界格坐标注册。执行前请核对当前世界空位。
- `steps` 按顺序执行。carve、paint、water 使用 rect，stamp 使用 text 和 at。add 指定 kind、at，可带 template、size 和 fields。update 和 remove 按对象 id 定位。全部操作在内存中完成，任一步报错都不会把前几步写入地图。Python 入口为 `from whale import build`，调用 `build(rid, plan, dry_run=True, detail=True)`。
- `room review` 运行严格检查和已有的路线断言，保存全景 PNG 与带地图 SHA-256 的验收 JSON。有警告也返回 1。用户指定结构时，先交白模全景确认，再精装。合入见[沙盒说明](analysis.md#4-历史问题与合入)。
- 回放需要带标记的实走测试。下面的命令自动选择唯一匹配的脚本，也可用 `--script 文件名` 指定。报告里的 `playtest: null` 表示未实走。静态搜索无法证明倒挂通路和双箱联动。

```sh
./whale room review A5_22 --mode godot --playtest --out .whale/reports/airlock --json
```

用 `./whale world platforms --ability base --json` [检查下穿依赖与单向回路](analysis.md#逐入口排查平台和回程锁)。

`world graph` 的 edges 保留作者填写的出口，deferred_edges 列出按配置暂时关闭的跨幕出口。连通分量按实际启用的出口计算。见[正式关卡复核记录](room-audit.md)。

## 新建与局部修改

以下是命令示例。先用 list 核对房号、幕归属和空位。示例只演示施工操作，尚未构成完整关卡。

```sh
./whale room create A3_95 --size 32x18 --fill hard --dry-run
./whale room create A3_95 --size 32x18 --fill hard
./whale room carve A3_95 --rect 3,9,24,6
./whale room paint A3_95 --rect 8,9,2,2 --material flesh --dry-run --diff
./whale room water A3_95 --rect 11,13,3,2 --fluid water
./whale entity add A3_95 Spawn --at 4,14
./whale entity add A3_95 Gate --at 22,12 --channel north
./whale entity add A3_95 PressurePlate --at 17,14 --channel north
./whale entity add A3_95 Crate --at 6,14
./whale entity update A3_95 3 --set hold_seconds=1.5 --dry-run --diff
./whale entity remove A3_95 4 --dry-run
```

- create 只从同幕起始房读取音乐和着色器设置，建立全新的基础图层，默认填满硬骨。单屏锁镜，多屏跟随，可选 `--camera snap`。已有房号拒绝覆盖。局部画墙只更新相邻基础接边，不会自动重铺精装或清除流体。
- `entity list` 无房号时列出搭图工具箱内可用类型及模板数量。用 `--template '模板文件名（省略.tj）'` 选择具体变体。常用骨箱、单板闸门、压力板有默认模板。可重复用 `--set 字段=值`，值按 JSON 解析，普通文本可直接写，纯数字字符串要保留双引号。新对象按模板生成独立实例，修改旧对象会保留原有模板引用。
- `PressurePlate` 对应 `Plate`。添加闸门或压力板时自动关联同频道唯一的闸门。多闸门请显式指定 `--set linked_gate_id=对象ID`，双板门需设 `--set requires_plates=2`。添加奇异橘子需指定未使用正整数 `--set variant=编号`。
- 旋转或翻转对象的位置调整交给 Tiled。属性含义以[搭图工具箱说明书](../01_正式开发/Tiled_鲸魂曲大世界关卡工程/搭图工具箱/00_机关与灯光说明书.md)为准。

## ASCII 与批量 Python API

`./whale room stamp A3_95 patch.txt --at 3,4 --dry-run --diff` 从 UTF-8 文件读等宽矩形，用 `-` 从标准输入读。空格保留原格，其他字符同时设置地形与流体。实体和视觉层不变。inspect 的 ASCII 含机关标记，只供查看。

| 字符 | 含义及命令值 |
|---|---|
| `.` | 净空，地形 air、流体 none |
| `# B F M` | 硬骨 hard、脆岩 brittle、柔肉 flesh、黏液 slime |
| `= T S _` | 单向台 oneway、门牙 tooth、光滑硬壁 hard_smooth、下沿骨台 low_plank |
| `v` | 双向瓣膜 membrane，向上跳穿，普通形态在干燥台面上按住 S 再按空格下穿 |
| `~ a ^ < > m` | 清水 water、胃酸 acid、上升风 up、左风 left、右风 right、镜面水 mirror |

`room inspect --ascii` 的 `platforms` 按平台段列出左端、宽度和材质。回程锁用 `oneway` 或 `low_plank`。需要主动下行时，用 `room.paint("membrane", x, y, w, 1)` 画整段上沿台。自动精装会保留瓣膜。静态搜索的 `drop` 只代表候选，贴边混合接触和跨房下落仍要实走验证。

```python
from whale import Room

room = Room.create("A3_96", size=(32, 18))  # 已有房间用 Room("A3_96")
room.carve(2, 3, 12, 5)
room.carve(10, 7, 4, 5)
room.carve(8, 11, 22, 5)
room.paint("flesh", 14, 4, 2, 7)
room.stamp("....\n.~~.", 18, 14)
room.add("Spawn", 4, 7, spawn_id="start")
gate = room.add("Gate", 25, 13, channel="north")
room.add("Plate", 16, 15, channel="north", linked_gate_id=gate)
print(room.save(dry_run=True))  # 不落盘。实际保存调用 room.save()
```

## 接入世界和验收

1. 先放出生点，再用 `./whale world register A3_95 --at 2000,2000 --dry-run` 检查世界格坐标。实际位置按项目拓扑选择，注册会拒绝重叠。未注册房可做 Tiled 直渲，实机截图需已注册。
2. 两间房已注册、同幕且共墙时，用 `./whale room connect A3_95 A3_96 --side right --at 10 --depth 2 --dry-run --diff`。从第一间的顶部或左侧数格，自动换算第二间的偏移。两边各挖默认深 2 格、宽或高 3 格的通道，创建双向出口和出生点。洞内侧须已挖通，遇到机关会中止。命令不自动加地板、风道或移动既有机关，同一对房间的第二组出入口需单独设计。
3. 草图或指定结构先跑 `room check 房号 --whitebox`、`room inspect 房号 --ascii` 和 `room render 房号`，核对全景并交用户确认。确认前不精装、不推送。
4. `room dress 房号 --auto` 为普通白模选材，已有精装保留并报告差异。明确整房重铺时用 `--rebuild` 或 `--recipe 配方.json`，先加 `--dry-run --diff` 预览。再跑 `room check 房号 --strict`、`world check --seams` 和 `room render 房号 --mode godot`。单房检查默认 strict + hard。截图返回实际模式与 PNG 路径，auto 可能回退到 Tiled，godot 模式不接受回退。
5. `./whale room playtest A2_13 --script test_a2_13_soft_air_recoil.gd` 先执行反瞬移静态检查，再运行整个 Godot 脚本。仅有一个标记测试直接提到该房号时可省略脚本名。新谜题仍需编写正解与反偷鸡回放，静态可达性和接缝检查不能证明玩家走得通。

## 维护

运行 `python3 -m unittest discover`。测试在临时正式区读写。模板、对象坐标、Wang 集、房型、检查器、精装器和渲染器均从现有工程或仓库内关卡技能读取。新增模板优先维护搭图工具箱，新增命令先在 Python API 实现，再接入 cli.py。
