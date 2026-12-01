# 鲸魂曲 · 手柄、无障碍、成就与速通套件

适用 Godot 4.4.1。游戏运行时只需 `godot_addon/`。本地成就、辅助设置和速通记录可离线使用。图像质检与社区文件可独立交给美术、发行或速通玩家。

| 交付 | 入口 |
|---|---|
| 手柄和辅助模式 | [编辑器插件](godot_addon/plugin.cfg) · [输入映射](godot_addon/input_map_snippet.cfg) · [可嵌入的辅助设置控件](godot_addon/assist_options.gd) |
| 原图质检 | [1920×1080 检视图](colorblind_audit/00_2x2材质三大色盲与灰度可读性检视图.png) · [全部 75 组指标与取样方法](colorblind_audit/colorblind_audit_report.md) |
| 成就 | [中英总表](community/steam_achievements_16.md) · [Steamworks 字段与图标矩形](community/steam_achievements_16.json) · [图集](community/achievement_icons.png) |
| 速通 | [六幕 Demo](community/whale_requiem_6act_demo.lss) · [30 房 Any%](community/whale_requiem_30room_any_percent.lss) |
| 发行与验收 | [16 项 Deck 自查](community/steam_deck_verified_checklist.md) · [自动验收](validate_a11y_kit.py) · [Godot 探针](godot_addon/tests/verify_a11y_modules.gd) |

## 接入现有 Godot 工程

1. 将 `godot_addon/` 整体复制为宿主的 `res://addons/whale_requiem/`。在 Project Settings → Plugins 启用 **Whale Requiem · Input and Assist**。插件依次注册 `WRInput`、`WRAssist`、`WRRun` 三个 Autoload。也可以用这三个名字按顺序手动注册对应脚本。
2. 运行时自动安装 `wr_*` 动作。需要在编辑器中预览默认绑定时，将 [input_map_snippet.cfg](godot_addon/input_map_snippet.cfg) 的条目合入已有 `[input]` 段。插件会按设备分配肩键和扳机。
3. 在宿主已有的输入、伤害、声音和房门结算点调用下列接口。灰盒工程目前直接轮询物理键，并在玩家脚本内限定血量，因此这些接点决定套件是否真正影响玩法。插件本身可随项目一起导出，质检脚本及 `community/` 无须打包。

### 输入与提示

| 动作 | 键鼠 | Xbox | PlayStation | Steam Deck |
|---|---|---|---|---|
| 移动 | WASD / 方向键 | 左摇杆 | 左摇杆 | 左摇杆 |
| 瞄准 | 鼠标相对玩家中心 | 右摇杆 | 右摇杆 | 右摇杆 |
| 跳 / 射击 | Space / 左键 | A / RT | × / R1 | A / R2 |
| 吸壁 | Shift | LT | L1 | L2 |
| 鼓起 | E | B 或 Y | ○ 或 △ | B 或 Y |
| 重置 / 暂停 | R / Esc | LB / Menu | L2 / Options | L1 / Menu |

PS 的 L1 已分配给吸壁，房间重置放在 L2，避免单次按键同时吸壁和重置。Steam Input 默认配置应保留标准手柄动作；将触控板设为手柄方向或摇杆，确保其游玩时显示手柄提示。设备被虚拟化时会优先使用可取得的 Steam Input 设备信息。宿主延后初始化 Steam 时调用 `WRInput.refresh_devices()`；只有虚拟 Xbox 名称且缺少物理身份信息时，可调用 `override_device(device_id, "PlayStation")` 等指定实际手柄。[Godot 4.4 输入设备信息](https://docs.godotengine.org/en/4.4/classes/class_input.html) · [Steam Input 设备接口](https://partner.steamgames.com/doc/api/isteaminput)

```gdscript
# 灰盒 player.gd 中的 _unhandled_input，使用现有请求标志。
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("wr_jump"):
		_jump_requested = true
	elif event.is_action_pressed("wr_shoot"):
		_shot_aim = WRInput.aim(get_global_mouse_position() - _center())
	elif event.is_action_pressed("wr_inflate"):
		_toggle_requested = true
	elif event.is_action_pressed("wr_reset"):
		_reset_requested = true

# 在 _physics_process 中读取，交给原来的移动与能力解锁逻辑。
# var movement := Input.get_vector("wr_left", "wr_right", "wr_up", "wr_down")
# var wearing := octopus_unlocked and not inflated and Input.is_action_pressed("wr_cling")
```

`WRInput.bind_prompt($ShootButtonLabel, "wr_shoot")` 首次填入键名，设备切换后更新。自绘 HUD 可监听 `profile_changed(profile_name, device)` 并读取 `glyph(action)`。摇杆半径达 0.24 进入瞄准，低于 0.18 释放，松杆保留最后方向。当前扇区两侧各多保留 6°，越过 28.5° 才切向下一档。单摇杆模式从左杆采样，移动与锁定射向可同时发生。轴活动提示另有 0.02 噪声下限。

### 辅助模式、字幕与材质

调用 `add_pause_menu` 可装入带滚动、手柄焦点和返回按钮的暂停页，Start / Esc 均可打开与恢复。已有暂停页也可单独将 `assist_options.gd` 挂在 VBoxContainer 上，打开时调用 `focus_first()`。双语胶囊继承宿主主题，使用含中英文字形的字体。

```gdscript
func _ready() -> void:
	WRAssist.add_caption_capsule($HUD/FullRectControl)
	WRAssist.add_pause_menu($HUD/FullRectControl)
	# 每个材质层一个 ShaderMaterial，共享实例会随设置即时开关。
	$HardBone.material = WRAssist.wall_material(0)
	$SoftFlesh.material = WRAssist.wall_material(1)
	$SlickHard.material = WRAssist.wall_material(2)
	$MucusSoft.material = WRAssist.wall_material(3)
```

使用整幅混合 TileMap 时，将四个材质的 TileData.material 分别赋为 0–3 对应的材质；使用分层 TileMapLayer 时可直接如上赋值。纹样以节点局部像素计算，跟随墙面。胃酸和海水的实测结果见审计报告。

| 灰盒接点 | 如何接入 |
|---|---|
| 速度与偏好 | `WRAssist.configure({"speed_percent": 80, "single_stick": true})`。支持 70、80、90、100 四档；偏好自动写入 `user://wr_assist.cfg`。 |
| 全血、增益、复活与 HUD | 宿主使用半心，满血取 `2 * WRAssist.max_hearts()`。同时替换 `player._set_health` 上限、初始化/复活满血、world 首房初始化，以及 HUD 心槽数。打开五心时可在 settings_changed 里给当前血量增加新增容量，关闭时夹到新上限。 |
| 胃酸结算 | 在 `_process_areas` 的 acid 分支保留现有河豚免疫。取 `WRAssist.damage("acid", 2)`，仅在结果大于零时执行 `_hurt` 和受伤传送。尖刺、鲸头、致命挤压保留各自结算。 |
| 顿帧、闪白 | 设置 `_hitstop` 前调用 `hitstop_frames(base_frames)`；受伤、命中白闪和屏幕白层的透明度统一经过 `flash_alpha(base_alpha)`。两项独立支持 0–100% 减弱，100% 输出零。 |
| 声音 | 在 `audio_manager.effect(id)` 入口调用 `WRAssist.sound_cue(id)`，放在静音或缺音频文件的提前返回之前。四个目标事件会以中文和英文同时显示 1.8 秒，新事件替换旧事件。 |

### 成就与计时

- 新游戏 R01 获得控制时调用 `WRRun.start_run()`。该方法也用于重新开始整轮；单房重置保留本轮计时。时钟取单调毫秒，游戏速度不会缩短计时。SceneTree 暂停自动扣除，加载画面等额外区间可成对调用 `set_pause_source("loading", true/false)`。重叠暂停只扣一次。
- 在 `world._finish_crossing` 确认门可通过后、切换房间前调用 `WRRun.cross_door(room_id, door.edge.to)`。六幕末房为 **R04 / R10 / R16 / R21 / R26 / R30**，最终门为 R30→SEA。R27→R20、R28→R15、R29→R09 的高路按当前新房结算；回到旧房再离开时不会重复 split。
- `split_recorded(id, cumulative_ms, segment_ms)` 同时输出房间和幕记录，`elapsed_ms()` 可供 HUD 显示。最佳单段为时长，整轮 PB 保存同一轮的总时长与累计分段，写入 `user://wr_records.json`。通过同目录临时文件替换旧记录。
- `record_event(id)` 接收已发生的玩法事件。硬壁、软壁及黏壁打滑沿用音效 ID；把 `octo_suction_attach` 映射到 `octo_cling`，确认鼓起时上报 `puffer_inflate`，吃到橘子上报 `orange_eaten`，R30 终锚脱槽上报 `anchor_pulled`。在 `_die` 内上报 `death`。每次实际开枪调用 `shot_fired(aim)`。重复事件不会重复发放成就。
- 有 GodotSteam 时由宿主完成 App ID、Steam 初始化与回调泵配置，在 Steamworks 发布 JSON 表中相同的 16 个 API Name。插件调用 `setAchievement`、`storeStats`，统计就绪会重放本地解锁；重连或延迟初始化后也可调用 `WRRun.sync_steam()`。离线记录先落盘。多账户共用设备时，宿主应按本地档案或 Steam 用户分开记录路径。[Steam 用户统计与成就接口](https://partner.steamgames.com/doc/api/ISteamUserStats)
- 本套件把 **低于 30 分钟** 与 **本轮零死亡** 作为两项通关挑战，辅助模式仍可解锁。Windows 已关联 LiveSplit 的机器可以直接双击任一 `.lss`；也可在 LiveSplit 选择 Open Splits。两个文件都是空白 PB 模板，可手动分段。外部 LiveSplit 自动按键、自动分段和 IGT 同步需要宿主另接 LiveSplit 桥；游戏内计时器独立记录毫秒时间。[LiveSplit 官方格式解析器](https://github.com/LiveSplit/livesplit-core/blob/master/src/run/parser/livesplit.rs)

## 重建与验收

在套件根目录运行。Python 依赖 Pillow 和 NumPy。下列首条命令直接读取仓库原图；省略 `--repo ..` 会读取包内相同的三张原始 PNG。非默认字体环境可使用 `--font` 选择 CJK 字体。

```sh
python3 -B colorblind_audit/build_audit.py --repo ..
python3 -B validate_a11y_kit.py
python3 -B validate_a11y_kit.py --godot /path/to/Godot
```

基础验收会重新计算 5 种视觉下 15 对样本的全部指标，将检视图的 30 个取样区域与模拟结果逐像素对比，再检查成就双语条目、图标裁切、LiveSplit 分段结构、脚本词法与预加载路径。可选安装 gdtoolkit 进行完整的 GDScript 语法解析；发现 glslc 时会编译原 Shader 的两个函数体。主机验收在包内临时工程调用 4.4.1 的 GDScript 解析器，再运行引擎探针；测试存档与临时工程随验收结束清理。完整通过时输出 `WR_A11Y_PASS`。

本次基础验收、gdtoolkit 的 GDScript 语法解析、着色器两个阶段的 GLSL 编译、两份 LSS 的 xmllint 解析均通过。检视图已直接使用仓库原图重建并目检。本机 macOS Godot 4.4.1 在受限会话中执行 `--headless --version` 即以 SIGABRT 退出，尚未执行引擎探针。实体手柄手感、Deck 掌机显示、Steam 在线发奖，以及 Windows LiveSplit 客户端双击导入仍待对应平台验证。
