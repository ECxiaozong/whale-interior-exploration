# 《鲸魂曲》NPC 与鲸魂动画帧包

[打开 1920 × 1080 总览](00_NPC与Boss动画总览检视图.png) · [交付清单与校验实录](输出报告.md)

6 张图集共 104 帧。三种动物灵各有一组完整的献身、显骨与遗骨待机动作。鲸魂朝左追逐，只有头部接触框扣 1 心。肩肋、胸肋、尾柄和尾鳍均供穿行。总览右上保留原生 1:1 合成，下方为同一画面的 3 倍整数放大，小河马取自主角本体图集第一帧。

## 图集

| 文件基名 | 单格 | 列 × 行 | 有效帧 | 定位 |
|---|---:|---:|---:|---|
| [shrimp_spirit](spirits_and_skeletons/shrimp_spirit.json) | 32×32 | 4×5 | 18 | 胃囊 · 青绿手枪虾，扇尾与单侧巨钳 |
| [puffer_spirit](spirits_and_skeletons/puffer_spirit.json) | 32×32 | 4×5 | 18 | 肺气道 · 蓝色圆鼓河豚，刺冠与屏障 |
| [octopus_spirit](spirits_and_skeletons/octopus_spirit.json) | 32×32 | 4×5 | 18 | 心脏 · 紫色章鱼，卷腕与吸盘 |
| [whale_ghost_head](whale_ghost_boss/whale_ghost_head.json) | 96×64 | 6×4 | 18 | 颈部接点 (96, 32)，逐帧头部判伤 |
| [whale_ghost_body](whale_ghost_boss/whale_ghost_body.json) | 64×64 | 4×4 | 16 | 每帧给出入端与出端接点 |
| [ambient_creatures](ambient_creatures/ambient_creatures.json) | 16×16 | 4×4 | 16 | 格中心 (8, 8) |

每行对应一个动作，帧从左向右播放。PNG 为原始尺寸 8 位 RGBA，无切片间距或图集边距，行尾空格全透明。与主角包同用左上角原点、向右的 X 轴和向下的 Y 轴。JSON 的所有矩形均为像素单位的 `[x, y, w, h]`，右边界与下边界不计入矩形。

角色和微生态以整像素绘制。灵体采用主角的墨色内边 `#0D1020` 和暖白高光 `#FFF9ED`，外沿分别取青、蓝、紫色。遗骨依照设定表的轮廓、骨节和负空间，收为六级干骨色。鲸魂上下颌分层转动，骨面保持高亮，躯干用离散的半透明色阶呈现肋骨和海水之间的层次。

## 动作与时序

| 三灵共用动作 | 帧 / FPS | 播放 | 姿势与衔接 |
|---|---:|---|---|
| `idle` | 4 / 6 | 循环 | 虾尾漂浮、河豚鼓腮、章鱼卷腕 |
| `cheer` | 4 / 8 | 循环 | 举钳、吹泡、翻身跃起 |
| `hold_boss` | 4 / 9 | 循环 | 虾钳蓄力顶住颌骨、河豚撑起光弧、章鱼伸腕扣住骨面 |
| `skeleton_reveal` | 4 / 7 | 单次 | 待机原姿 → 下半身显骨 → 镜线上移 → 完整遗骨 |
| `skeleton_idle` | 2 / 3 | 循环 | 松脱的小骨微颤，躯干原位停留 |

三灵的格内锚点均为 `(16, 31)`。显骨结束时直接接遗骨待机，两段交界帧的像素相同。返程由分身播放阻挡动作，小河马保留三项能力。策划中的返程依次经过心、肺、胃，总览将三个阻挡姿态合在一幅画中供比例核对。

| 鲸魂头部 | 帧 / FPS | 播放 | 驱动 |
|---|---:|---|---|
| `chase_glide` | 6 / 8 | 循环 | 颌骨浮动，眼窝和颅顶魂火随游动起伏 |
| `roar_telegraph` | 4 / 5 | 单次 | 张颌蓄力、蓝紫魂火，首帧带 WAV 事件 |
| `chomp_lunge` | 4 / 12 | 单次 | 预张、前探、合颌、回收 |
| `stunned_held` | 4 / 9 | 循环 | 骨面反向挣扎，三色牵扯线随动作绷紧 |

躯干四行依次为 `shoulder`、`ribcage`、`peduncle`、`flukes`，均为 4 帧、6 FPS 循环。微生态四行依次为 `jellyfish`（5 FPS）、`bone_crab`（7 FPS）、`phosphor`（6 FPS）、`bubble_column`（6 FPS），均为 4 帧循环。

## Godot 4 接入

把所需资源子目录复制到 Godot 工程中，保留 PNG、JSON、WAV 和对应的 .tres 相对位置。PNG 选择 Lossless、关闭 Mipmaps。将 .tres 赋给 AnimatedSprite2D 的 Sprite Frames，设置 Texture Filter 为 Nearest、Centered 为 Off。三灵节点以 `offset = Vector2(-16, -31)` 对齐落点。显示比例以 32 px 为一格。

**头部判伤。** 头部节点原点设在颈部接点，精灵的 offset 为 `(-96, -32)`。在同一局部坐标系下放一个 Area2D 和 RectangleShape2D。取当前帧的 `hurtbox_rect` 更新尺寸和中心。追逐首帧为 `[15, 23, 59, 12]`。它包住发光骨面的主要接触区域，颌外火星和颈后拖影留有躲避余量。节点翻面时让精灵与检测区域共同继承父节点变换。

```gdscript
# head_sprite 与 contact_area 是同一父节点下、同原点的子节点。
# head_meta 是 whale_ghost_head.json 解析后的 Dictionary。
func sync_head_contact() -> void:
    var track: Dictionary = head_meta["animations"][String(head_sprite.animation)]
    var frame_data: Dictionary = track["frames"][head_sprite.frame]
    var r: Array = frame_data["hurtbox_rect"]
    var size_px := Vector2(r[2], r[3])
    var box := contact_area.get_node("CollisionShape2D") as CollisionShape2D
    (box.shape as RectangleShape2D).size = size_px
    box.position = head_sprite.offset + Vector2(r[0], r[1]) + size_px * 0.5
```

在进入状态及 `frame_changed` 时同步判伤框。碰到玩家时，交给现有受伤与无敌帧逻辑扣 1 心。为每个独立鲸魂实例使用独立的 Shape 资源。

**咆哮音效。** 将同目录的 `whale_ghost_roar.wav` 赋给 AudioStreamPlayer2D。进入 `roar_telegraph` 时从第 0 帧开始，消费该帧 JSON 中的 `events`，调用音频节点的 `play()` 一次。.tres 负责画面时序，音频由状态机触发。预警画面为 0.8 秒，项目原声约 3.01 秒，尾音可延续至扑咬。

**躯干拼接。** 从身体 JSON 读取格内 `socket_in_px` 与 `socket_out_px`。接点使用像素边界，出端的 X 为 64，恰好接到下一格 X 为 0 的入端。尾鳍出端为 null。按照肩肋 → 可重复胸肋 → 尾柄 → 尾鳍排列。每增加一节胸肋，鲸身增加 64 个世界像素。四种相位均可相接。

```gdscript
# body_textures[kind][phase] 是预先按对应帧 rect 裁好的 AtlasTexture。
# 节点挂在与鲸魂头部同一坐标系下，head_joint 为颈部世界位置换算的局部坐标。
var joint := head_joint
for i in range(segment_nodes.size()):
    var kind: String = segment_kinds[i]
    var phase := (tick + i) % 4
    var f: Dictionary = body_meta["animations"][kind]["frames"][phase]
    var inlet: Array = f["socket_in_px"]
    var sprite: Sprite2D = segment_nodes[i]
    sprite.centered = false
    sprite.texture = body_textures[kind][phase]
    sprite.position = joint - Vector2(inlet[0], inlet[1])
    if f["socket_out_px"] != null:
        var outlet: Array = f["socket_out_px"]
        joint = sprite.position + Vector2(outlet[0], outlet[1])
```

躯干节点使用 Sprite2D，保持 `modulate.a = 1` 以保留原画的离散透明度。每节的伤害为 0，关卡只给头部挂接触检测。相位错开即可得到连续波动。

## 重建与校验

在本目录执行以下命令。标准构建需要 Python 3 和 Pillow。交付字节基线使用 Python 3.14.6 和 Pillow 12.3.0，同一工具链下可核对整文件 SHA-256。

```sh
python3 -B build_npc_boss_pack.py
python3 -B validate_npc_boss_pack.py --rebuild
```

构建器内含角色关键姿势、颅骨与遗骨像素模板、小河马对照帧。总览使用 `source/overview_lettering.json` 保存的定稿字模，常规重建无需系统字体。WAV 复用随包音频；若需从空输出重建，会读取相邻工程的 `音频与原声带包/sfx/whale_ghost_roar.wav` 并核对原声指纹。若要重新编排总览文案，可在原 Mac 上以 `--refresh-lettering` 重新排字。

单独运行校验脚本即完成全部静态检查。`--rebuild` 会在本包内部的临时目录从干净的输入重新生成全套产物，按路径和 SHA-256 比对后清理。可选的 `--godot` 会额外做一次导入和资源加载检查，也接受 Godot 4 可执行文件的完整路径。

```sh
python3 -B validate_npc_boss_pack.py --godot /Users/zongyi/Applications/Godot-4.4.1.app/Contents/MacOS/Godot
```
