# 《鲸魂曲》主角像素动画帧包

**12 月 2 日 16:00 美术对齐**　[打开 1920 × 1080 投屏总览](00_全套动画帧总览检视图.png)

共 4 套图集、14 个动作、52 帧。每套含透明 RGBA PNG、逐帧坐标 JSON 和可直接赋给 Godot 4 `AnimatedSprite2D` 的 `.tres`。脸部与耳形取自《15_主角小河马最终定型像素形象》，起跳、抱橘、鼓胀与扒墙关键姿势沿用《21_鲸魂曲_主角四形态最终定稿总表》，在目标网格上整理了月牙眼、领巾和接触点。

## 图集与锚点

以每个完整帧格左上角为原点，X 向右，Y 向下。矩形用 `[x, y, w, h]` 表示，右、下边界为开区间。JSON 的 `anchor_px` 是格内像素坐标。帧格间距、四周切片边距均为 0，全部帧保留原始画布大小。

| 图集及 Godot 资源 | 整图 | 单帧 | 列 × 行 | 有效帧 | 锚点 |
| --- | --- | --- | --- | ---: | --- |
| [河马本体](hippo_base_sheet.tres) · `hippo_base_sheet` | 192×192 | 32×32 | 6×6 | 24 | 脚底 (16, 31) |
| [河豚膨胀](hippo_puffer_sheet.tres) · `hippo_puffer_sheet` | 192×144 | 48×48 | 4×3 | 9 | 脚底 (24, 47) |
| [手枪虾特效](shrimp_claw_vfx_sheet.tres) · `shrimp_claw_vfx_sheet` | 192×96 | 48×48 | 4×2 | 8 | 发射点或环心 (24, 24) |
| [章鱼帽吸附](octopus_hat_cling_sheet.tres) · `octopus_hat_cling_sheet` | 128×96 | 32×32 | 4×3 | 11 | 脚底 (16, 31) |

脚底锚点落在蹄底像素的下边缘。本体、章鱼的最低着色行是 y=30，河豚是 y=46。播放跳跃、浮空与退弹时，由角色节点控制世界位移。河豚贴图按 1 倍显示即可占 1.5×1.5 格，第一帧与本体待机共享同一脚底。推箱、拉箱和扒右墙的接触边界均在格内 x=31，即相对脚底向右 15 px。场景墙体、箱子和碰撞体由关卡提供。

## 动作与推荐帧率

表中行号从 1 开始，JSON 的 `row` 和 `indices` 从 0 开始。每行从左向右播放，行尾空格保持透明。FPS 和循环标志已经写入 JSON 与 Godot 资源。

| 图集 | 行 | 动作名 | 帧 | FPS | 播放与触发 |
| --- | ---: | --- | ---: | ---: | --- |
| 本体 | 1 | `idle` | 4 | 6 | 循环，轻呼吸与领巾摆动 |
| 本体 | 2 | `walk` | 6 | 10 | 循环，短腿交替迈步 |
| 本体 | 3 | `jump_fall_land` | 4 | 10 | 单次预览。实机依次对应起跳、滞空、下落、落地压缩 |
| 本体 | 4 | `push` | 4 | 8 | 循环，前蹄抵住箱面 |
| 本体 | 5 | `eat_orange` | 4 | 6 | 单次，坐姿抱橘、举到嘴边、红心上浮 |
| 本体 | 6 | `hurt` | 2 | 12 | 单次，先闪白，再向后仰 |
| 河豚 | 1 | `inflate` | 3 | 9 | 单次，本体、鼓腮、圆气球，完成后接浮游 |
| 河豚 | 2 | `float_glide` | 4 | 6 | 循环，月牙眼睁开，短蹄轻摆 |
| 河豚 | 3 | `spike_poke` | 2 | 12 | 单次，触刺抖动、缩小漏气 |
| 手枪虾 | 1 | `claw_flash` | 4 | 16 | 单次，张钳蓄力、猛夹、十字冲击、火花消散 |
| 手枪虾 | 2 | `muzzle_ring` | 4 | 16 | 全行供对照。实机按命中材质选择两帧分支 |
| 章鱼 | 1 | `hat_pop` | 3 | 8 | 单次，帽子冒出、睁眼、眨眼。接 `hat_idle` 可循环眨眼 |
| 章鱼 | 2 | `wall_cling_climb` | 4 | 8 | 循环，三颗吸盘交替点亮，贴右墙上移 |
| 章鱼 | 3 | `pull_box` | 4 | 8 | 循环，前爪吸住箱面，短腿倒退 |

`ring_air` 复用波环行第 1、2 帧，`ring_solid` 复用第 3、4 帧，都是 16 FPS 单次播放。`hat_idle` 以 4 FPS 播放帽子行第 2、3、2 帧。`hat_overlay` 直接裁取睁眼帧中 8×6 px 的独立帽子，供倒吊行走叠加。这些名字均已写入对应的 `.tres`，共享现有像素。

## Godot 4 导入

1. 将需要的 `*_sheet.png` 与同名 `.tres` 放进项目的同一目录。把 `.tres` 拖入 `AnimatedSprite2D → Sprite Frames`，选 `idle` 或其他动作即可播放。通用引擎或自定义导入器可直接读取同名 JSON 的 `animations[name].frames`。
2. 在 PNG 的 Import 面板选择 `Texture2D`、`Compress > Mode = Lossless`、`Mipmaps > Generate = Off`。在精灵节点上设 `Texture Filter = Nearest`、`Centered = Off`、`Speed Scale = 1`。整数倍缩放可保留单像素描边和眼睛高光。
3. 将精灵节点放在角色脚底，设置 `offset = -anchor_px`。切换本体与河豚时同时更换 `sprite_frames` 和 `offset`。例如本体用 `Vector2(-16, -31)`，河豚用 `Vector2(-24, -47)`。
4. 如需在编辑器里重新切片，打开 SpriteFrames 底栏的 **Add frames from a Sprite Sheet**，按上表设置 Horizontal 与 Vertical，按每行有效帧数选取。逐帧裁切须保留表中的锚点。

[Godot 官方精灵表导入说明](https://docs.godotengine.org/en/stable/tutorials/2d/2d_sprite_animation.html) · [AnimatedSprite2D 属性](https://docs.godotengine.org/en/stable/classes/class_animatedsprite2d.html) · [纹理导入参数](https://docs.godotengine.org/en/stable/tutorials/assets_pipeline/importing_images.html)

### 倒吊行走

将视觉父节点 `CeilingVisual` 放在天花板接触点。下面的两个 `AnimatedSprite2D` 子节点与父节点同原点，`Body` 使用本体资源，`Hat` 使用章鱼资源。翻转视觉父节点即可让蹄底保持贴顶，角色碰撞由物理节点管理。

```gdscript
$CeilingVisual.scale = Vector2(1, -1)
$CeilingVisual/Body.centered = false
$CeilingVisual/Body.offset = Vector2(-16, -31)
$CeilingVisual/Body.play(&"walk")
$CeilingVisual/Hat.centered = false
$CeilingVisual/Hat.offset = Vector2(-5, -31)
$CeilingVisual/Hat.play(&"hat_overlay")
```

### 八向发射与反冲

特效原画朝本地 +X。将发射标记放在河马身前，向右站立时可从相对脚底 `(12, -14)` 开始对位。将巨钳节点原点放在发射标记，使用 `centered = false` 和 `offset = Vector2(-24, -24)`。波环采用同一偏移，空气环在气流反馈点播放，硬物环在碰撞命中点播放。

```gdscript
var aim := get_global_mouse_position() - muzzle.global_position
if aim.length_squared() > 0.0:
    var angle := snappedf(aim.angle(), PI / 4.0)
    claw.global_position = muzzle.global_position
    claw.global_rotation = angle
    claw.stop()
    claw.play(&"claw_flash")
    var recoil_direction := -Vector2.RIGHT.rotated(angle)
    # 将 recoil_direction 传给现有角色运动逻辑，冲量大小由关卡数值决定。
```

跳跃的四个姿势也可由物理状态选帧。起跳时选 0，滞空选 1，下落选 2，与地面接触时选 3，再返回待机或行走。

## 美术对接核对清单

- [ ] 在原尺寸和整数倍预览中对照母版，检查月牙眼、鼻孔、双蓝点、耳内粉色、脸颊和红领巾的辨识度。
- [ ] 循环播放待机与行走，观察脚底、领巾和落地缓冲。在同一脚底位置切换本体与 48 px 河豚。
- [ ] 分别触发空气环和硬物环。向八个方向开火，核对巨钳开口、反冲 180° 和碰撞点的位置。
- [ ] 将角色贴右墙播放攀爬，核对三颗吸盘的交替节奏。沿天花板倒吊行走时核对帽子和蹄底。
- [ ] 在同一只场景箱子前连续推、拉，检查前爪与箱面的接触，并核对倒退步频。

## 校验与复查

在本目录运行下列命令，环境需有 Python 3 和 Pillow。

```sh
python3 validate_sheets.py
```

交付时通过了 5 张 PNG 的文件签名、逐块 CRC、完整解码、尺寸、位深与通道检查。4 张精灵表均为 8-bit RGBA，Alpha 仅含 0 和 255。总览为 8-bit RGB，主背景色为 `#070b1e`。脚本核验全部 52 个裁切矩形、锚点、脚底线、空格、接触面与动作内帧差异，并将总览中的可见像素逐帧与图集对照。

另在 Godot 4.4.1 独立 headless 测试项目中导入了 4 张纹理、加载了 4 份 SpriteFrames，并播放全部 14 个主动作。逐一观察到 52 帧，切片区域、帧率、循环标志、单次播放终点、波环分支和倒吊脚底变换均通过检查。正式关卡的碰撞形状与角色状态机联动留待项目接入时核对。
