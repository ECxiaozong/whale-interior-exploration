# 在沙盒中搭房、分析路线和复盘

在仓库根目录运行。所有命令也可以把 `./whale` 换成 `python3 whale.py`。基础施工见[房间工具手册](README.md)。建议先用下面的例子试一遍，全程不会写正式房间。

## 1. 建立独立沙盒

```sh
./whale sandbox create lung-study
./whale --sandbox lung-study room inspect A3_05 --ascii
./whale --sandbox lung-study intent show A3_05
./whale --sandbox lung-study room cheese A3_05
./whale --sandbox lung-study room render A3_05 --mode godot
./whale sandbox status lung-study
```

沙盒是 `.whale/名字/` 中的本地 Tiled 副本，Git 已忽略。地图、世界、图集、Tiled 图片与模板一起复制，命令和引擎代码沿用仓库版本。创建时记录原房间的文件摘要。沙盒名已存在会拒绝覆盖。需要从新版本开始时用新名字创建。

**把 `--sandbox 名字` 放在每条施工命令的 room、entity、intent 或 world 之前**。未指定时操作正式区。Python 批量处理可用下列写法，在同一个上下文内读写。上下文切换当前进程的地图目录，多任务请使用不同进程和不同沙盒名。

```python
from whale import Room, sandbox
with sandbox("lung-study"):
    room = Room("A3_05")
    room.paint("flesh", 8, 10, 2, 1)
    print(room.save(dry_run=True, detail=True))
```

## 2. 指定真正要验证的入口和目标

```sh
./whale --sandbox lung-study entity list A3_05
./whale --sandbox lung-study room reachability A3_05 --spawn from_A3_04 --ability all --target 5
./whale --sandbox lung-study room cheese A3_05 --spawn from_A3_04 --ability shrimp --target 5
./whale --sandbox lung-study room playtest A3_05 --script test_act3_early_flow.gd --trace .whale/traces
```

| 静态搜索 | Godot 4.4.1 实走 |
|---|---|
| ![低顶酸廊静态候选路线](examples/A3_05-reach.png) | ![低顶酸廊按键回放](examples/A3_05-trace.png) |

**如何读图**　左图是一次静态搜索。白线连接起点和候选目标，颜色按普通跳、虾、河豚、章鱼、多能力组合的顺序标记最先找到该格的配置。一个格子可能有多种走法。暗红色小点表示尚未找到路线。右图是测试脚本在该房间内的真实物理帧，蓝灰是落地，浅黄是空中，粉色点是开炮。多次进房和失败尝试会叠在同一张图，跨帧断点不会连线。JSON 中可按 frame、entry、hearts、shots 查看先后顺序。

- `--spawn` 按 spawn_id 区分入口。省略时选 start 或文件中第一个出生点，输出会列出所有可选入口。不会把不同入口的可达范围合并。
- `--target` 支持对象 ID 或 `x,y` 格坐标。对象以玩法矩形覆盖格为目标。轨迹经过某格不保证落稳、收集或成功过门。reachability 省略目标时逐个列出出口。
- `--ability` 可用 base、shrimp、puffer、octopus、all 或逗号组合。搜索读取引擎标定表，用 60 Hz 采样跳跃、下落和反冲，检查墙体、单向台、关闭的门、贴墙攀爬、上升风、水和酸面。只对一格身体作离散近似，有虾时假设脆岩可破。水平风、水平虾冲、膨胀体完整尺寸、动态机关、战斗、倒影重力和伤害绕行需要实测。出现候选要复核，搜不到路线也不能证明绝对封死。
- `room cheese --target ...` 专门尝试本应走不通的路线，缺省为空手。找到路线返回 1。省略目标时读取该房的路线断言，缺少意图文件时可使用同号只读案例，输出 source 标明来源。没有断言会明确报错。
- `room playtest --trace 目录` 先检查已有带标记的正反向脚本，再在临时 Godot 工程运行原脚本。观察脚本只采集物理帧。沙盒模式始终执行隔离回放，不给目录时输出到临时目录。测试脚本需实际进入指定房间且读取目标世界。回放不会自动把静态轨迹翻译成按键，也不会代替新谜题的测试编写。

### 区分房间回路与舱室折返

```sh
./whale world chambers --act 4
./whale --sandbox lung-study world chambers --act 3 --json
./whale room playtest A4_15 --script test_act4_heart_loop.gd --trace-all .whale/heart-run
./whale world chambers --act 4 --trace-dir .whale/heart-run --json
```

只读当前世界中已注册的本幕房间。先比较 `room_graph` 和 `chamber_graph`。例如 A4_02 的两扇东门都到 A4_06，查看 `doors` 的 `spawn` 与 `to_chamber`，可以区分上层去冠冕厅、下层去逆搏井。房名重复时检查入口能否接到下一扇门。

- 按地形四邻接分舱，脆岩按可破，单向台、低木板和瓣膜按可穿，保留小空腔。舱名中 `@` 后是从上到下、从左到右遇到的首格坐标，改图后可能变化。出口按玩法矩形覆盖的唯一舱归属，目标按指定出生点和 `room reachability` 的起点估算。若发生起点调整、无法归舱或断链，先看 `warnings`。未解析的连接不计入统计，跨幕出口单列在 `external`。
- `adjacent` 合并同节点之间的平行门及反向门。环路秩 `cycle_rank` 等于无向去重边数减节点数再加连通块数。`one_way` 表示该层级没有反向连接的节点对。`leaves` 只有一个幕内邻居，`isolated` 没有邻居。用 `chambers[舱名].rewards` 查普通和奇异橘子。入口或跨幕出口也可能是叶舱，折返取果要确认去程和回程。
- `--trace-dir` 可选。仅在有同一轮回放的多个 `房号-trace.json` 时适合比较。单次 `room playtest --trace` 只导出指定房间，单房文件不足以配对。`--trace-all` 按固定 60 fps 采集同一轮途经的所有已注册房间，另为指定房间绘图。选用没有旧轨迹的目录，先检查回放是否通过。固定帧回放不用于评估真实音频延迟。重复物理帧会报错。相邻帧跨房、出发舱与目标出生点只匹配一扇门，且上一帧中心距门矩形各轴不超过一格时，计为 `trace.candidates`。轨迹没有世界版本或换房信号，仍可能混入重置。未匹配的门也可能只是缺少采样。

静态环路无法证明当前能力下的通行性。实际接缝、动态机关、倒影重力和穿门证据用 `world transitions` 或 `verify` 复核。是否能凭地标想起旧锁需要另做试玩。

### 逐入口排查平台和回程锁

```sh
./whale world platforms --ability base --json
./whale world platforms --ability shrimp --json
./whale world platforms --ability all --json
```

只读命令。每个有地形平台的房间按出生点分别计算当前规则、禁止全部下穿、允许全部下穿时可碰到的出口、奇异橘子和钥匙箱。输出中 `segments` 统计连续的同类平台段，`entrances` 仅统计这些房间的出生点。每个 `rooms[].routes[]` 包含两组差异。

- `requires_drop` 中的目标在禁用下穿后失去路线。检查玩家能否从入口看到瓣膜、看懂按键并安全落地。
- `blocked_by_oneway` 中的目标只在开放全部下穿后新增。改骨台前先核对回路与前置能力。出现记录本身不代表现版本可以逃课。

`drops` 是一条候选路径穿过的格坐标。`relocated` 为真表示原始出生格 `authored` 在离散模型中不可站立，使用了邻近起点 `start`。实测必须从原始出生点开始。命令不模拟活动平台或跨房存档，也不会判断入口能否带着指定能力到达。用上方的单房检查和 Godot 按键回放复核。

## 3. 由施工 Agent 维护设计意图

先读 `room inspect 房号 --json`。结合用户要求、Tiled 备注与实走脚本，记录核心目标、应走路线、禁止绕行和验证方法。只读参考房和普通过道无需逐一补档。证据不足时保留草稿，列明待验证的假设。地形和机关仍由 Tiled 定义。

在 `room build` 施工文件顶层加入 `intent`，或用 Python 的 `room.save(intent=...)`。下面是[双层白模](examples/whitebox.json)可加入的字段，检查只覆盖到达上舱边缘，推箱解谜仍需专项实走。

```json
{
  "intent": {
    "theme": "双层回风井",
    "purpose": "把骨箱推落到井底压板，打开下舱闸门。",
    "expected_route": ["从左上舱推箱落井", "经过压板和闸门到下舱右端"],
    "forbidden_routes": ["绕过压板直接穿过关闭的闸门"],
    "checks": [{"spawn":"start","target":"10,7","ability":"base","expect":"reachable"}]
  }
}
```

- 与地图、注册条目一起预览和写入。已有文件按字段合并，数组整体替换。未提供 `intent` 时，CLI 保存含闸门、压板、开关等机关的第 3–6 幕新房或改房，会按已有备注创建缺失的草稿。直接在 Tiled 编辑时，CLI 读取时提供建议，磁盘文件保持原样。
- `intent show` 返回 `evidence` 中的备注、出入口、同频道实体和脚本线索。`suggested` 表示尚无文件，`draft` 列明缺项，`recorded` 表示已记录，`stale` 表示布局已变，`invalid` 表示数据或引用有误。已记录的房间也要看验证范围。
- `intent init 房号` 可单独创建草稿。`intent set 房号 文件路径` 会校验并整份替换同目录的 `房号.intent.json`，文件内需有 `room`。可加 `--dry-run --diff`。更新前保留原约束与测试。只读案例是参考快照，避免直接覆盖正式意图。
- `checks` 用 `reachable` 或 `blocked` 声明静态预期，优先引用实体 ID。`playtests` 列出带标记且引用本房的实走脚本名。`intent check` 检查布局版本、脚本引用和静态断言，返回 `played=false`。实际回放用 `room playtest` 或 `room review --playtest`。
- 已绑定版本的说明在玩法布局变化后会被标成过期。先看差异、复测。目标改变时同步更新意图。目标不变时用 `intent confirm 房号` 预览，复核无误加 `--write`。无效引用、版本过期或静态断言失败会阻断验收和沙盒合入。

### 没有专用脚本时试走

```sh
./whale --sandbox lung-study room solve A3_05 --spawn from_A3_04 --target 5 --ability shrimp,puffer --out .whale/reports/acid
./whale --sandbox lung-study room solve A3_05 --spawn from_A3_04 --target 5 --ability base --expect blocked --out .whale/reports/shortcut
```

在隔离的 Godot 4.4.1 工程中，每次从指定出生点重新入场。按能力尝试行走、跳跃、反冲、膨胀、攀爬、交互，并从较接近目标的输入序列继续试探。默认每条路线最多 8 次、每次 360 帧，可用 `--attempts` 和 `--frames` 调整。省略路线参数时优先逐条试跑 `checks`，否则尝试非原路返回的出口。只有实际进入指定房间的指定出生点才算过门。坐标和普通对象只验证角色中心进入目标区域，开箱、取得奖励、推箱时序等仍交给专用脚本。

找到路线后从头重放同一组按键，复现成功标为 `reached`，复现了禁止路线标为 `bypass`。预算用尽、死亡或重放失败都保留 `unknown`，无法证明绝对不可达。全部为 `reached` 才返回 0，含 `bypass` 或 `unknown` 返回 1。输出包含每次尝试的停止原因和距离、最佳尝试的逐帧输入与轨迹图。不同试验请用不同输出目录。

### 对照改动与影响范围

```sh
./whale --sandbox lung-study room diff A3_05 --out .whale/reports/diff
./whale --sandbox lung-study room impact A3_05 --json
```

沙盒对照当前正式区，正式区对照 Git HEAD。图集和外部模板采用各工作目录现有文件。沙盒的 `room review` 也会附上对照图与影响报告。红绿框标出改前改后的碰撞格和实体，黄框表示图块外观改动。两版 `checks` 都会放到两张地图上重算，浅蓝线表示静态候选，粉线表示疑似绕行。若缺少断言则只画结构。下图演示在测试副本中给酸池铺路产生的绕行。

![酸廊试搭前后与绕行候选](examples/A3_05-diff.png)

`impact` 列出进出门、共墙邻居、跨房 `sync_key`、可能涉及的存档字段和候选测试。脚本按带标记的源码引用匹配，`untested` 仅表示没找到直接引用。测试覆盖、存档兼容性需要另行验证。

### 只读案例

`./whale room examples` 列出只读样例。以下四间都可用 `room playtest 房号 --script 文件名 --trace 目录` 复盘。

| 案例 | 适合研究 | 回放脚本 |
|---|---|---|
| [A2_13](examples/A2_13.intent.json) | 柔肉吸能、跳起射空、落稳四格骨台 | `test_a2_13_soft_air_recoil.gd` |
| [A3_05](examples/A3_05.intent.json) | 低顶长酸池如何限制提前穿越 | `test_act3_early_flow.gd` |
| [A3_02](examples/A3_02.intent.json) | 双角色错位、四点联动和松手复位。此例只提供设计说明，静态搜索无法还原完整机关状态 | `test_act3_mirror_v14.gd` |
| [A5_22](examples/A5_22.intent.json) | 上下翻面、双箱接力、点烛与回程。由实走脚本验证 | `test_act5_mirror_routes.gd` |

[查看 A5_22 双向重力实走轨迹](examples/A5_22-trace.png)。可用 `./whale room review A5_22 --playtest --mode godot --out .whale/reports/airlock` 复现。

## 4. 历史问题与合入

```sh
./whale --sandbox lung-study room check A3_05 --strict
./whale --sandbox lung-study world check --seams
./whale --sandbox lung-study world regressions
./whale sandbox apply lung-study A3_05 --diff
```

- `world regressions` 针对已注册地图比较[历史清单](known_issues.json)，按房号、类型、具体诊断和出现次数报告新增与消失的条目。有新增返回 1。[团队总检](../01_正式开发/团队多人协作工具箱/README_工具箱速查.md)复用此检查。按现行镜像重力规则重扫 `4f93fe1`，保留仍能复现的警告。这项检查不覆盖贴图尺寸或所有 GID 错配，不会修改地图或自动刷新基线。修复后应随修复提交审阅并删去对应旧条目。
- `sandbox apply` 默认预览。只选择明确列出的房间、对应意图文件和必要的新增世界条目。双向门同时列出两间房。工具会基于当前正式区合成临时世界，检查房号、格式、共墙、路线断言和所选房间的严格指标。遇到版本冲突或验收失败会停下，不支持通过沙盒删除正式文件、移动已有房间或覆盖共享素材。
- 确认草图白模、全景、必要回放和差异后，明确加 `--write` 才会写入正式区。该操作不提交、不推送。合入后新建沙盒继续迭代，旧沙盒保留起始快照。

## 5. 自动回归与换房证据

### 选房与执行

- `verify --changed` 比较当前磁盘与 HEAD，包含已暂存、未暂存和未跟踪的文件。`verify --since origin/main` 使用本地 Git 引用，不执行 fetch。沙盒用 `./whale --sandbox lung-study verify --changed`，对比当前正式区。
- 由地图、意图文件、世界注册项和实走脚本定位房间，补入新旧邻接、门两端和共用 `sync_key` 的一跳邻房。脚本按房号引用和继承关系选取，一轮只跑一次。共享运行时代码或图集、模板改动会扩大到全世界。只改文档等没有命中目标时返回 `no_matching_changes`。
- `verify --room A3_13` 和 `verify --act 3` 包含进出该范围的出口。`--all` 还执行没有引用正式房号的带标记测试。仅正式世界产生的穿门信号用于正式房间证据。仅查看计划加 `--plan`。仅跑静态检查加 `--static-only`。
- 默认打印摘要。`--json` 提供完整数据，`--out 目录` 保存 `verification.html` 与 `verification.json`。状态 `review` 表示有待核实的现象，退出码为 0。新增基线问题、指定落点跌出房间后在本房复位、反复大幅位移、脚本或实机断言失败返回 1。参数错误、引擎不可用等返回 2。既有严格房间验收仍需照常执行。

### 换房与回程

`world transitions --room A3_13` 双向列出总厅的门。用 `--from A3_11 --to A3_13` 限定一个方向。每扇门在独立游戏实例中调用正式换房入口，零横向偏移，松手观察 120 帧。可用 `--frames 420` 延长。指定落点按正式逻辑清空方向，暂封门跳过。向上的实体接缝若出发侧整排洞口都有上升风，按河豚形态检查，并额外记录普通形态对照 `base_landing`。其余门按普通形态检查。判定依据是地形，实际能否以该形态过门仍需输入回放。

- `stable` 表示末段连续站地至少 15 帧。`wind_supported` 表示河豚末段 60 帧在一格范围内悬浮，期间检测到上升风。两者均要求未越界、未大幅跳变。需要站地的意图断言仍只认 `stable`。
- `auto_travel` 记录松手后再次切房，需结合实走区分意外掉回和顺风进入下一房。如果从目标房回到来源房又自动进入目标房，记作 `bounce_loop` 并判失败。

加 `--playtest` 或使用 `verify` 才会执行脚本。通过反瞬移校验的脚本须成功退出，检测到脚本错误或对象泄漏会失败。观察器在临时项目里关联出口的 `travel` 信号和目标房实际载入事件，匹配来源、目标、出生点与方向。脚本直接切换用例只计进入房间。多个出口若无法唯一匹配，均不计实走通过。`reverse_link` 只说明有反向连线，反向是否走过看相应出口的 `crossed`。

### 可执行房间意图

`intent coverage --act 3` 统计有记录、声明脚本、有静态断言和有实机断言的房间数。各项可能重合。`intent check` 只检查元数据与静态路线。`verify` 的 `coverage` 另列本轮实际观察到的房间、未观察到的声明脚本和每条实机断言。旧房仍可只保留文字意图，文字禁止路线不会自动算作已验证。

[总厅意图](../01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/03_第三幕_肺腔/A3_13.intent.json)提供两类可选断言。

- `arrivals` 中的 `source` 和 `spawn` 选中本房入门，`floor_frames` 要求观察期末连续站稳的帧数。总厅从 A3_11 回来需站稳至少 90 帧。观察帧数应留出落地时间。
- `crossings` 用本房出口对象 `door` 和已列入 `playtests` 的 `script` 指定路线。`orders` 为空数组时只要求实际通过。列出解锁键排列时，每个排列都必须至少观察一次，且每次过门时都要具备所列全部键。总厅要求两种双核顺序都能进水母战。顺序取自过门时存档频道的插入顺序，仅适合从新局连续运行的路线。仅凭没有观察到某条路线无法证明它走不通，反向尝试仍由脚本负责。
