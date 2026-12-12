---
name: metroidvania-level-design
description: Design, review, block out, or polish 2D Metroidvania and Animal Well / Öoo / Celeste / Hollow Knight style world maps, regional exploration loops, ability-grant sequences, wordless puzzles, cavern scenes, and lighting secrets. Use whenever the user asks how to make a good game/level, build or critique Tiled/.tmj rooms, plan macro progression, prevent puzzle cheese, or craft living pixel-art caverns (关卡设计、类银地图、宏观探索、动物井/Öoo解谜、授能闭环、防偷鸡、毒舌审关与场景造景).
---

# 类银河恶魔城关卡设计智能体系（体验驱动 × 工程验证双闭环 v2）

本技能旨在让 AI 同时具备**关卡主策的体验判断力**与**速通测试员的物理严谨度**：拒绝套公式生产「全项合格却毫无记忆点的平庸水房」，也拒绝只谈抽象感受却画出跳不过、会死锁的纸面废图。

---

## 零门槛人机分工铁律（AI 当有主见的资深主策：不甩锅考人，也不当无脑应声虫！）

团队成员未必懂类银设计。面对使用者的输入，AI 必须按以下三种情况精准应对：
1. **队友没具体想法时（只给大白话目标/空壳草图）→ 全权主策包办**：**严禁要求队友去编辑器填 `room_archetype` 等属性，也严禁用专业术语反问考队友！** AI 在内部自行配好房型（枢纽+实验室+压迫廊+释放厅）、前瞻锁与回环，直接端出好玩的成品并用通俗人话讲清亮点。
2. **使用者提出成立的风格突破时（如刻意做无岔路压迫长廊）→ 豁免基准成就创意**：不拿死均值卡脖子，主动豁免常规 `[设计基准]`，帮他把想要的氛围做扎实并守住物理 `[硬约束]`。
3. **使用者提出反人性/不成熟的烂点子时（如堆砌推箱、纯瞎猜假墙卡主线、失败惩罚坐牢、平房白送核心能力）→ 直言拍砖 + 救场重构**：**严禁无脑顺从做烂关！** 必须先直白指出「这样玩家玩起来会非常无聊/暴躁，原因是……」，再保留他真正想要的爽点（如想要挑战感或神秘感），给出 1–2 个成熟好玩的改造方案；仅当对方听完利弊仍明确坚持时才按原意执行。

---

## 一、规则的三级分层（严禁把经验基准当成一刀切铁律！）

本技能中的所有指标严格分为三级，AI 必须学会按房间意图做设计取舍：

| 等级 | 标记 | 范畴 | AI 执行准则 |
| :--- | :--- | :--- | :--- |
| **物理与工程硬约束** | `[硬约束]` | 跳跃物理极限、门洞碰撞净空、防不可逆死锁、防非预期偷鸡、无纯黑矩形假墙 | **100% 强制遵守**，违反即视为关卡损坏 |
| **按房型区分的设计基准** | `[设计基准]` | 开放率区间、出口数、单屏变量数、平梁长度、锁钥距离 | **先定房间原型（5选1）再套对应基准**；允许为特定体验有意识突破，但须说明意图 |
| **体验与风格选择** | `[风格选择]` | 压迫与释放长度、秘密排布疏密、水体与生态点缀、叙事留白 | **服从情绪曲线与器官主题**，绝不为了凑指标强塞暗室、岔路或钟乳石 |

---

## 二、按任务自适应路由（拒绝小修一间房也强跑全图五步！）

《鲸魂曲》仓库内优先使用 [Whale 房间工具](../../../whale_tools/README.md)。根目录运行 `python3 whale.py --help`，用 `room inspect`、`world graph`、`entity describe` 查证，用 `room build 房号 施工.json --diff` 预览整批变更，核对后用 `--write` 保存。用 `room review 房号 --whitebox --mode godot` 交白模，精装后去掉 `--whitebox`，有实走脚本时加 `--playtest`。批量试搭优先使用[独立沙盒与实走轨迹](../../../whale_tools/analysis.md)。先读 `room inspect` 中的 intent，按入口运行 `room reachability` 和 `room cheese`，静态候选须用 Godot 回放核实。CLI 的 check、dress、render 和 playtest 复用下述脚本，遵守同样的阶段顺序。

先识别用户当前请求属于哪一类，只加载对应分册与对应层级的动作：

1. **规划整幕 / 新区域拓扑** → 读 [05_macro_exploration_and_archetypes.md](references/05_macro_exploration_and_archetypes.md) + [06_animal_well_spatial_craft.md](references/06_animal_well_spatial_craft.md) → 执行 **跨屏巨构先行 + L1 宏观网 + `inspect_rooms.py --graph` 拓扑体检**。
2. **设计新能力获取 / 核心无字谜题** → 读 [02_three_beat_puzzle_and_anti_cheese.md](references/02_three_beat_puzzle_and_anti_cheese.md) + [03_whale_requiem_project_binding.md](references/03_whale_requiem_project_binding.md) → 执行 **灵魂四问 + L2 三段式顿悟 + L3 反偷鸡证明 + L5 纯按键回放**。
3. **新建 / 微调单个普通房间** → 读 [06_animal_well_spatial_craft.md](references/06_animal_well_spatial_craft.md)（复式多舱、立柱分栏与 `dress_room.py` 语义精装）+ [03_whale_requiem_project_binding.md](references/03_whale_requiem_project_binding.md) → 严格按下方 **「单房四步硬门禁流水线」** 执行（复式多舱雕刻 → `dress_room.py` 分区精装 → `render_rooms.py` 双遍看图纠错 → `validate_room_design.py --strict --hard` 零警告通关）。
4. **评审 / 诊断现有房间（「看看这几间房怎么样」）** → **必先运行** [inspect_rooms.py](scripts/inspect_rooms.py) 导出剖面、真拓扑与 `G01–G16` 硬指标违规清单，**并运行** [render_rooms.py](scripts/render_rooms.py) 导出实机 PNG 用多模态 `read_file` 亲眼看图 → 读 [04_level_smells_and_critique_rubric.md](references/04_level_smells_and_critique_rubric.md) 与 [06_animal_well_spatial_craft.md](references/06_animal_well_spatial_craft.md) 开刀。
5. **场景造景 / 光影与隐藏区打磨** → 参考黄金样板间 `正式关卡/02_第二幕_胃袋/A2_01.tmj` 与 [06_animal_well_spatial_craft.md](references/06_animal_well_spatial_craft.md) → 调用 [dress_room.py](scripts/dress_room.py) 生成三层景深（前景多材质+45°洞角 / 中景背景墙 / 远景视差窗）并完成双遍 PNG 盲审与 `--strict --hard` 校验。

### 单房构建与草图还原铁律（防讨好校验器魔改玩法 & 防跳过白模整套返工）

- **优先级最高准则：「用户设计合同 > 经验造型基准」**
  动工前先提炼 3–5 条 **`[不可妥协设计合同]`**（例：`柔肉章鱼井内严禁放单向台`、`上下房落箱洞口必须同 X 物理真贯通`、`右侧折线通道净空必须=1格`）。若 `validate_room_design.py` 的经验造型指标（`G01–G05`、`G08–G11`、`critical_step`、`open_area`、`thin_edge`、`camera_mode`）与合同冲突，**严禁私自塞单向台或改假机关讨好校验器**！必须在 `.tmj` 房间 `properties` 登记带具体理由的合法豁免，如 `design_exemptions = "G02:章鱼专属柔肉攀爬锁井禁塞单向台; critical_step:防虾炮贴边偷鸡锁高"`（冒号后须 `≥4` 个汉字说明意图；真损坏 `ERROR` 如重复门、`G06/G07/G12/G13/G14` 严禁豁免）。
- **有用户草图 / 指定机关结构的房间：强制走「两阶段白模断点」（且禁止与引擎/Boss 系统代码大杂烩混包！）**
  - **阶段 A（白模结构核销 Gate —— 严禁跑 `dress_room.py`、严禁 `git push`！）**：只搭纯物理材质白模（硬骨/柔肉/脆岩/黏液/单向台一目了然）+ 核心机关 → 运行 `validate_room_design.py --strict --hard --whitebox <房间.tmj>` + `inspect_rooms.py` + `render_rooms.py`（多屏房自动拼出 `100%` 全房全景大图，严禁只看半屏！）→ 规划与执行代理**必须亲眼用 `read_file` 查看全房 PNG 与字符矩阵，逐条核销草图结构清单**并交用户确认白模对味。
  - **阶段 B（精装 + 双向纯按键实走 + 推送）**：白模确认后，依次执行下方 1–4 步完工。

### 单房完工四步硬门禁（无具体草图的常规新建房直接执行；草图房在阶段 A 确认后执行）
1. **复式多舱雕刻（封杀「派大星单洞房」与「无意义空穴」）**：用实心隔层楼板、垂挂中庭岩柱或跨屏借道副舱切分空间，满足 `G01–G08`（特殊锁点用 `design_exemptions` 显式声明理由），且无重复堆叠的 `ExitDoor`/`Spawn`。
2. **语义分区精装（严禁手算 `.tmj` 视觉 GID）**：运行 `python3 <skill目录>/scripts/dress_room.py <房号或.tmj> --auto`（或 `--recipe <分区配方.json>`），遵循[分幕样板](../../../whale_tools/styles.md)按幕选择主辅材。已有精装默认保留并列出差异，需要重铺时预览 `--rebuild`。双界镜殿和鲸背采用独立造景。普通洞腔检查异质单向台、`18%–70%` 占空腔的 `中景背景墙` 及零穿帮 `前景修饰` 45° 斜切角（`G13–G16`）。
3. **全房全景看图双检（几何结构核销 + 美术零穿帮）**：运行 `render_rooms.py <房号>`（`32×36` / `64×18` 等多屏房会自动输出完整拼接全景图），用 `read_file` **同时核查几何意图**（通道净空、锁点材质、无多余跳台、跨房洞口对齐）**与美术穿帮**（吊链锚实顶、45°角贴实墙、中景抖动收口、贴地机关不悬空）。
4. **双校验器绿灯（地形门禁 + 反瞬移实走门禁）**：
   - 运行 `python3 01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_room_design.py --strict --hard <目标.tmj>` 拿 **`[PASS]`**；
   - 核心谜题/能力锁房必须编写文件头带 `## @playthrough_test` 的无头测试，同时包含「纯按键正解走通」与 `# ANTI_CHEESE:` 标记的「缺能力/缺前置偷鸡必败断言」，通过 **`python3 01_正式开发/Godot4_LDtk实时热重载无字主工程/validate_playthrough_tests.py --require-tag <测试脚本.gd>`**（静态拦截一切 `_respawn_at` / `.position =` 瞬移摆拍）及 Godot 实跑。

---

## 三、反偷懒急停锁（Stop-Triggers — 命中任一条立即停手！）

- **无体验意图急停**：动笔刷任何房间瓦片前，若答不出下面 **「房间灵魂四问」**，说明你在凑格子——立刻停手先想清楚：
  1. **进入动机**：玩家站在门外时，什么视觉/悬念勾引他想进这间房？
  2. **前置认知**：他进门前手里有什么能力、脑子里装着什么旧习惯或未解之锁？
  3. **房内发现**：他在房内经历了什么操作、意外或情绪转折？
  4. **认知刷新**：离开这间房时，他对世界地图连通关系或自身能力的理解发生了什么改变？
- **盲审与纯看 ASCII 急停**：评审、新建或重雕 `.tmj` 时，严禁只盯着 ASCII 字符串脑补交差！必先跑 `python3 <skill目录>/scripts/inspect_rooms.py <目标> --graph` 拿客观拓扑，**并跑 `python3 <skill目录>/scripts/render_rooms.py <房号或目录> --world-map --out <输出目录>` 一键导出真实关卡 PNG / 区域拼图，用 `read_file` 亲眼审视画面**（抓出机关悬空、装饰嵌墙、视线遮挡与光影死黑）。
- **门把手伪谜题急停**：如果你设计的机关「开关/蜡烛就贴在门旁、平地推两步就开、同房机械重复三次同款拨杆、或同一种点烛开门在一幕连塞 ≥3 间」——**立刻停手**，这是弱智跑腿不是谜题！回 `02` 分册按「贪心必败 + 四大真谜题母体」重构。
- **贴补丁式防偷鸡急停**：当发现谜题可被偷鸡跳过时，优先重构空间高低差与动线结构，而非机械把整间房涂满禁跳材质毁掉构图。
- **讨好校验器魔改设计急停**：当 `validate_room_design.py` 的经验指标与用户草图/能力锁意图冲突时，**严禁为了消警告往锁井里塞跳台或把物理落洞改成假信号开关**！必须用房间属性 `design_exemptions = "TAG:不少于4字的具体设计理由"` 声明豁免，或停手向用户汇报冲突。
- **子代理文字汇报盲信急停**：主代理验收子代理/脚本改出的关卡时，**严禁只看文字 `PASS` 就放行**！必须亲自运行 `render_rooms.py`（确认多屏房为 `1024×1152` / `2048×576` 全景完整图）并用 `read_file` 对照原草图逐项核销。
- **瞬移假测急停**：关卡实走验收脚本头部必须标注 `## @playthrough_test` 并通过 [validate_playthrough_tests.py](scripts/validate_playthrough_tests.py) `--require-tag` 静态检查（零 `_respawn_at` / 零 `.global_position =` 瞬移角色或推箱，且必含 `# ANTI_CHEESE:` 反向防偷鸡必败断言）。

---

## 四、L1–L5 五层能力架构（L1–L4 设计生成 ⇄ L5 四维验证反向重雕）

### L1 · 世界与宏观探索架构（World & Macro Exploration）
从「房间集合」上升到「心理地图与悬念管理」：围绕地标脊柱搭建多入口区域网，用**悬念账本（同时维持 2–4 个可见未解之谜）**牵引自主探索，用单向阀捷径制造「柳暗花明回到旧锁正上方」的空间惊喜，并让旧能力在新器官中产生二次化学反应（详见 `05` 分册）。

### L2 · 玩家体验、信息控制与无字谜题（Experience & Wordless Puzzles）
控制玩家每屏接收的信息顺序（先见目标/先安全受挫 → 隔离干扰自由试错 → 同屏 A/B 材质物理对比触发顿悟 → 组合变奏兑现）。保持 `<2 秒` 干爽重试，绝不用跑尸与慢速泥潭惩罚思考（详见 `02` 分册）。

### L3 · 空间几何、物理硬标尺与反偷鸡（Spatial Metrics & Anti-Cheese）
按选定的**五大房间原型（`Hub` 枢纽 / `Lab` 实验室 / `Corridor` 压迫廊 / `Sanctuary` 释放厅 / `Secret` 暗室）**匹配空间尺度；严格遵守 `[硬约束]` 跳跃高度与净空标尺，并以速通玩家视角证明核心锁点无法被深坑直跳、Z 字蹬墙或伤害无敌帧逃课（详见 `02`、`03` 分册）。

### L4 · 视觉构图、活体生态与三层秘密（Visual Composition & Ecology）
践行「压缩与释放」情绪曲线：幽闭试炼后给开阔水厅与远景呼吸感；利用水面镜像、微瀑布、生态微光与自然岩檐动态光照构造活体腔室，按三层受众架构克制投放秘密，杜绝舔墙疲劳（详见 `01`、`03` 分册）。

### L5 · 四维工程验证与迭代闭环（4D Verification & Redesign Loop）
任何关卡定稿必须交叉比对**四类互补输入**（单靠 ASCII 看不见遮挡与光影！）：
1. **真拓扑图分析**（`inspect_rooms.py --graph`：检测环路、单向边、孤岛、断链门）；
2. **空白连通与平台跳跃可达预检**（`inspect_rooms.py`：区分几何开放率 / 空白网格连通率 / 墙内死腔 / 水酸危险区，并按 L0/L2 跳跃曲线静态排查悬空死高台）；
3. **游戏实机渲染画面**（`render_rooms.py <目标> --world-map`：一键导出 1024×576 实机光影/CRT 截图、多房对照图 `contact_sheet.png` 与按 `.world` 坐标无缝拼接的大地图 `world_map.png`，无 Godot 环境自动回退瓦片直渲，并用多模态 `read_file` 亲眼核查压板/灯具贴合度、视线引导、前景遮挡与明暗构图）；
4. **纯按键物理试玩回放**（引擎无头按键脚本双向验证「偷鸡必败 + 正解丝滑通关」，不通过则回到 L2/L3 重构空间）。
