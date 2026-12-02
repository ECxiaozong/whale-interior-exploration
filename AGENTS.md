# AGENTS.md — 《鲸魂曲》（Whale Requiem）全队 AI Agent 协作铁律

> 本文件供全队成员使用的任意 AI Agent（Codex / Claude Code / Cursor / Antigravity 等）自动遵守。
> 当队友发一张关卡草稿、美术新图或同步指令时，请**严格遵循以下路径与技术规范**，保证零冲突、零报错、直接进 Godot 4.4.1 可玩！

---

## 一、目录分工与防撞车底线（严禁越界！）

| 目录 | 定位 | Agent 允许做什么 | 严禁做什么 |
| :--- | :--- | :--- | :--- |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/` | **全队唯一正式关卡区**（6 幕子目录 + `正式大世界.world`） | 在队友认领的那一幕文件夹内新建/修改 `.tmj` 并注册进 `正式大世界.world` | 严禁擅自修改别人负责那一幕的 `.tmj` |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/示例/` | **参考示例区**（`01_30房大世界参考` + `02_机制与知识锁展厅`） | 只读参考，或按队友要求往 `02_机制与知识锁展厅/` 新增新机制示例关 | 不要把正式关卡画到 `示例/` 里 |
| `01_正式开发/Godot4_LDtk实时热重载无字主工程/` | **Godot 4.4.1 无字实时热重载主工程** | 修复玩法/机关代码、跑验收测试 | **严禁在正式 HUD/玩法脚本中添加可见 `Label` / `RichTextLabel`**（纯无字铁律，`validate_ldtk_godot.py` 会拦截！） |
| `02_权威美术与音频资产/` | **美术与音频唯一真理源库** | 检图（尺寸/透明底/网格）、备份旧图、覆盖同名文件并同步进 Godot | 严禁把非透明底、缩放模糊或错尺寸的 PNG 直接覆入 |
| `99_历史归档与废弃原型/` | **历史冻结区** | 只读参考 | 严禁在里面做新开发 |

---

## 二、替队友用 Tiled 搭建「正式关卡」必须遵守的 7 条规范

1. **存放位置与命名**：放在对应幕子文件夹，如 `01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/01_第一幕_口腔/A1_02.tmj`（直接复制同目录 `A1_01.tmj` 作为底板最稳妥）。
2. **瓦片集相对路径（极易踩坑！）**：
   - `正式关卡/0x_第x幕/*.tmj` 距工程根为 **2 层** → 8 套瓦片集 `source` 必须是 **`../../tilesets/<图集名>.tsj`**；
   - 不要把 `.tmj` 放在 `正式关卡/` 根层或 3 层深目录，否则会报找不到 `.tsj`！
3. **必备 3 图层 + 可选 1 图层（中文名精确匹配）**：
   - `地形墙体`（`tilelayer`）：使用 `墙面2x2材质.tsj`（1=硬骨、2=脆岩、3=柔肉、4=黏液、5=单向骨台、6=封口门牙）；
   - `流体与风道`（`tilelayer`）：使用 `流体与风道.tsj`（1=清水、2=胃酸、3=上升风、4=向左风、5=向右风、6=镜面水）；
   - `机关与实体`（`objectgroup`）：所有机关/道具对象须严格沿用 `templates/*.tj` 的中英文 `type`/`class` 与 `properties`；
   - **`伪装假墙`**（可选 `tilelayer`，K14 隐藏假墙）：使用 `墙面2x2材质.tsj` 绘制，进 Godot 后**无碰撞且主角靠近自动半透明露出内部密室**！
4. **必备房间自定义属性（`map.properties`）**：
   - `id`（字符串，**全 `.world` 唯一**，如 `"A1_02"`）、`act`（1–6）、`bgm_track`（如 `"act1_mouth"`）、`shader_id`（1–8）、`mirror_y`（常规 `-1`，大脑镜像房填水平轴格数如 `12`）。
5. **关键机关联动规范**：
   - **压力板连闸门**：压力板 `channel` 与闸门 `channel` 保持一致，`linked_gate_id` 填闸门对象 `id`，闸门 `requires_plates` 填所需压板数（1 或 2）；
   - **多盏紫烛开门（K12）**：同一 `channel` 的多盏 `PurpleCandle` **必须全部被虾光点亮**才会开启同 `channel` 的 `Gate`（`requires_plates=0`）；
   - **盐块溶胃酸（K9）** / **拔重锚（K17）**：`Salt`↔`AcidRaft`、`HeavyAnchor`↔`Gate` 通过相同 `channel` 联动；
   - **两间房连通**：挖开相邻共墙（至少 3 格高）+ 放 `ExitDoor`（填 `target_room`、`target_spawn`、`direction`）+ 对面房放对应 `Spawn`。
6. **注册进大世界**：新建房间后务必将其条目（`fileName`、`x`、`y`、`width`、`height`）加入 `正式关卡/正式大世界.world`，确保零重叠、尺寸为 16px 整数倍（单屏标准 `512×288 px` = `32×18` 格）。
7. **改完必须自检**：
   - 校验正式大世界格式：运行 `python3 -c 'import sys; from pathlib import Path; sys.path.insert(0, "01_正式开发/Godot4_LDtk实时热重载无字主工程"); import validate_ldtk_godot as v; v.check_tiled_world(Path("01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world"), required_rooms=False)'`
   - 若改动了 Godot 代码或示例大世界，必须跑全套验收：
     - `python3 "01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_tiled_world.py" --要求可步行接缝`
     - `python3 "01_正式开发/Godot4_LDtk实时热重载无字主工程/validate_ldtk_godot.py" --godot <Godot路径>`
     - `python3 "01_正式开发/团队多人协作工具箱/test_team_sync.py"`

---

## 三、Git 同步安全底线

- 遇到任何 Git 冲突或报错，**严禁直接 `git reset --hard`、`discard` 或 `force push` 覆盖队友本地改动**；必须先备份再排查修复。
- 每次提交前先向队友列出修改文件清单，确认未误改他人负责的幕/目录，再写清晰中文 commit message 提交推送。
