# 在沙盒中搭房、分析路线和复盘

在仓库根目录运行。所有命令也可以把 `./whale` 换成 `python3 whale.py`。基础施工见[房间工具手册](README.md)。建议先用下面的例子试一遍，全程不会写正式房间。

## 1. 建立独立沙盒

```sh
./whale sandbox create lung-study
./whale --sandbox lung-study room inspect A3_05 --ascii
./whale --sandbox lung-study intent set A3_05 whale_tools/examples/A3_05.intent.json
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

## 3. 可选的设计意图和案例

`./whale room examples` 列出只读样例。以下四间都可用 `room playtest 房号 --script 文件名 --trace 目录` 复盘。

| 案例 | 适合研究 | 回放脚本 |
|---|---|---|
| [A2_13](examples/A2_13.intent.json) | 柔肉吸能、跳起射空、落稳四格骨台 | `test_a2_13_soft_air_recoil.gd` |
| [A3_05](examples/A3_05.intent.json) | 低顶长酸池如何限制提前穿越 | `test_act3_early_flow.gd` |
| [A3_02](examples/A3_02.intent.json) | 双角色错位、四点联动和松手复位。此例只提供设计说明，静态搜索无法还原完整机关状态 | `test_act3_mirror_v14.gd` |
| [A5_22](examples/A5_22.intent.json) | 上下翻面、双箱接力、点烛与回程。由实走脚本验证 | `test_act5_mirror_routes.gd` |

[查看 A5_22 双向重力实走轨迹](examples/A5_22-trace.png)。可用 `./whale room review A5_22 --playtest --mode godot --out .whale/reports/airlock` 复现。

在所认领的房间旁可用 `intent init 房号` 新建 `房号.intent.json`，或用 `intent set 房号 文件路径` 导入并校验 JSON。修改前可加 `--dry-run --diff`。用 `intent show 房号` 或 `room inspect 房号` 读取。只记录玩法目的、约束和测试目标，地形与机关仍由 Tiled 定义。

`required_abilities`、`expected_route`、`forbidden_routes` 和设计约束供人和 Agent 阅读。只有 `checks` 是可执行断言。每条需给出 spawn、target、ability 和 expect，预期值为 reachable 或 blocked。优先引用实体 ID。用 `intent check 房号` 运行全部断言。已有 checks 会一并纳入 room check 和合入预检。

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
