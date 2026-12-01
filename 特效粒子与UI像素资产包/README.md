# 鲸魂曲 · 像素特效与界面

[打开 1920×1080 总览检视图](./00_VFX与UI资产总览检视图.png)。左侧用第一幕口腔视差图和小河马待机帧模拟 320×180 画面，按最近邻放大 3 倍；此刻生命为 2.5 心，虾和河豚已就绪，章鱼尚未解锁。右侧按实际播放顺序排出所有有效帧。

## 交付清单

| 目录 | 基名 | 规格 |
| --- | --- | --- |
| vfx | vfx_combat_impact | 192×128，4 段、22 帧，含帧表 PNG、JSON、SpriteFrames |
| vfx | vfx_world_magic | 192×256，8 段、46 帧，含帧表 PNG、JSON、SpriteFrames |
| ui | hud_icons | 96×64，6 列 × 4 行，24 张 16×16 状态图标及 JSON |
| ui | keycaps | 184×32，10 种实体键帽，正常与按下两行及 JSON |
| ui | ui_panels | 72×48，3 个面板、3 个按钮状态及 JSON；纹理名为 ui_panels_ninepatch.png |
| ui | whale_ui_theme.tres | 六个 StyleBoxTexture，含 Panel、PanelContainer、两种主题变体和 Button 的样式绑定 |
| ui | whale_requiem_title_logo.png | 320×96 透明双语题字，骨白字面、青色刻边、微缩鲸形与尾鳍 |

PNG 与配套配置均放在同一子目录。5 份 JSON 的坐标从纹理左上角算起，`rect` 的顺序为 `[x, y, width, height]`，单位为原生像素。运行时纹理均为 8 位 RGBA，透明度只取 0 与 255。

## Godot 4.4 接入

将 `vfx/` 和 `ui/` 复制到项目中的资源目录，保留各文件的相邻关系。`.tres` 使用同目录 PNG 相对路径，可随目录迁移。2D 节点或所属 CanvasItem 父节点的 **Texture Filter** 设为 **Nearest**，纹理导入采用 Lossless 且关闭 Mipmaps。在 320×180 逻辑视口上使用整数显示倍率和整数像素位置。Logo 以原尺寸居中时左上角为 `(0, 42)`。

### 播放特效

把对应的 `.tres` 赋给 `AnimatedSprite2D.sprite_frames`，然后按表中的名字调用 `play()`。每个序列占一行，格尺寸为 32×32。五帧、四帧行末的透明余格未加入动画。若以接触点定位节点，可设 `centered = false`，把 `offset` 设为 JSON 中 `anchor_px` 的负值。镜桥锚在脚下波心，祭坛锚在光柱底部，其余默认以格中心定位。

| 动画 ID | 帧数 | FPS | 触发与读法 |
| --- | ---: | ---: | --- |
| shrimp_hard_hitstop | 6 | 60 | 硬骨或光滑硬壁命中，首帧青白爆星停留 2/60 秒 |
| shrimp_soft_muffle | 5 | 15 | 软肉或黏液墙吸能，粉紫烟团向接触侧收缩 |
| rock_shatter | 6 | 18 | 多面骨屑弹开后下落 |
| hippo_hurt_flash | 5 | 18 | 角色受伤，红白闪环撑开 |
| acid_splash_bubble | 6 | 12 | 胃酸液面冒出幽绿毒泡，泡膜碎开 |
| water_breach_spray | 6 | 18 | 清水破面，两侧蓝色浪冠扬起 |
| orange_heal_sparkle | 6 | 12 | 吃下橘子回复一心，金橙粒子升起 |
| altar_white_cleanse | 6 | 10 | 前期祭坛成功回血时的白光柱 |
| altar_purple_corrupt | 6 | 10 | 大脑揭晓后的祭坛，紫色竖瞳从深红波纹中睁开 |
| mirror_ripple | 6 | 12 | 脚已踩实隐形真桥时，从接触点发出星光涟漪 |
| wind_streak | 4 | 16 | 循环向上，顺时针旋转 90° 可作向右风带，四帧接回首帧 |
| k17_anchor_spark | 6 | 18 | 保持章鱼吸附并借虾反冲拔开重锚，金青火花从压力环迸出 |

`duration` 是帧时长倍率。硬壁命中的 6 个倍率为 `[2, 2, 3, 3, 4, 4]`，第一张图可覆盖 60 Hz 下两个逻辑帧的停顿。角色与物理世界的顿帧由游戏状态机触发。风线是唯一循环序列，其余可在 `animation_finished` 回收。 [Godot 4.4 SpriteFrames](https://docs.godotengine.org/en/4.4/classes/class_spriteframes.html)

### HUD、键帽与本地化

从 `hud_icons.json` 的 `groups[group].frames[state].rect` 或 `keycaps.json` 的 `keys[key].frames[state].rect` 读取切片。可给 `AtlasTexture` 指定 `atlas`、`region`，并启用 `filter_clip` 后赋给 TextureRect。

- **三心生命**用整数半心数 `0…6` 表示。从左到右，第 `i` 个槽（从 0 起）的剩余半心数为 `clampi(half_units - 2 * i, 0, 2)`，依次对应 `empty / half / full`。河豚态把有血的槽换成 `shield_half / shield_full`，受击瞬间可短暂换成 `flash`。鱼骨刺对普通态扣 1 心、河豚态扣 0.5 心；胃酸对河豚态伤害为 0。
- **三种能力**各有 `locked / ready / active`。河豚态可叠虾，收身后可使用章鱼。橘子和记忆碎片均有 `idle / glint` 两张，数量交给 HUD 数字显示。
- **键帽**以单键字样、鼠标左键高亮做无句子教学。A/D 移动，W/S 沿墙上下，Space 跳跃，LMB 虾钳，E 切换河豚，Shift 长按吸附，R 重置本房。ESC 提供键帽，可由接入项目绑定菜单。Space、Shift、Esc 占 24×16，其余占 16×16。按下时键面下沉 2 px。
- **语言**默认 `en`，另有 `zh_CN`。已有文案的 `copy_key` 对应项目双语文案包中的 ID，如 `hud.health`、`ability.puffer` 和 `controls.fire`。系统图标保留 EN / 中切换、音量开关和 R。按当前语言显示文案，场景文字与状态数值由运行时提供。

### 九宫格和主题

将 `whale_ui_theme.tres` 赋给界面根 Control 的 `theme`。普通 Panel 或 PanelContainer 自动使用骨雕框。祭坛弹窗和镜像提示使用 PanelContainer，把 `theme_type_variation` 分别设为 `AltarPanel` 或 `MirrorPanel`。按钮绑定 `normal / hover / pressed`。StyleBoxTexture 的图集区域和四侧纹理、内容边距都已写入资源。 [Godot 4.4 Theme](https://docs.godotengine.org/en/4.4/classes/class_theme.html) · [Godot 4.4 StyleBoxTexture](https://docs.godotengine.org/en/4.4/classes/class_styleboxtexture.html)

每块原图为 24×24，四边各保留 8 px，中心 8×8 负责拉伸。也可用 NinePatchRect 直接指定图集纹理，将 `region_rect` 设为 JSON 的 `rect`，四个 `patch_margin` 都设为 8。总览中的三个框从 24×24 拉伸至 150×24，再以 2× 显示。

## 重建与校验

在本目录运行。依赖 Python 3 与 Pillow，脚本使用 Pillow 自带的检视图字体，所有绘制坐标、字幕字模、配色和输入图都随包提供。

```sh
python3 build_vfx_ui_pack.py
python3 validate_vfx_ui_pack.py
```

构建脚本生成 15 个文件和 `SHA256SUMS`。校验器只读交付物，在内存中重新生成全部 15 个文件，与磁盘字节和清单中的 SHA-256 三方比对。若要验收收到的原包，直接先运行校验脚本。参考构建使用 CPython 3.14.6、Pillow 12.3.0、FreeType 2.14.3、Pillow PNG 压缩后端 1.3.1.zlib-ng。跨机比较编码字节请使用相同构建依赖。

默认校验覆盖全部 8 张 PNG（6 张运行时纹理、深色总览、口腔底图）、透明通道、尺寸和调色板、3× 画面逐像素还原、切片范围/重叠/空格、半心左右颜色、动画顺序/FPS/时长/循环、Godot 子资源引用、Theme 控件绑定及 8 px 边距。根目录的 `source/` 包含绘图模块和检视图输入。底图由现有 `act1_mouth` 的远中近三层和 `hippo_base_sheet` 的第一张 idle 合成，已固定在包内，以便独立重建。

可在装有 Godot 4.4.x 的机器上运行以下命令。它在包内建立临时项目，先导入纹理，再通过 headless 引擎读取 SpriteFrames 与 Theme、比较帧和切片，完成后清理临时目录。

```sh
python3 validate_vfx_ui_pack.py --godot
# 或指定可执行文件
python3 validate_vfx_ui_pack.py --godot /Applications/Godot.app/Contents/MacOS/Godot
```
