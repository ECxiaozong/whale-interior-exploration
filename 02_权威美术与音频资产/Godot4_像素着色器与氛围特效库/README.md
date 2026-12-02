# 鲸魂曲 · 深海像素着色器库

Godot 4.4.1 · CanvasItem · 320×180 原生画幅。直接打开 [project.godot](project.godot)，待导入完成后按 **F5**。只接入效果时，复制 [shaders/](shaders/) 即可，每个文件都可以独立使用。

![八大效果的同取景逐像素对比](00_八大像素着色器效果对比总览图.png)

## 展厅操作

| 输入 | 操作 |
|---|---|
| 1–8 / ← → | 直接选择或循环浏览效果 |
| Space | 切换同取景并排对比与完整增强画幅。对比模式两侧取同一块 160×180 区域，均放大 3 倍 |
| 底部滑块 | 调整当前效果的主参数。切换效果后保留本次调整 |
| W（03） | 依次选择水平向右、竖直向上、斜向左下、竖直向下的风 |
| R（05） | 触发 0.25 秒的三骸揭晓色差 |
| F / C / H（07） | 触发纯白、青白、受伤红闪，展厅时钟停两个 60 Hz 物理步 |

展厅以两个 320×180 SubViewport 合成源图和效果图。环境材质读取完整场景合成纹理，鲸魂和机关材质只作用于各自的 Sprite2D。导出展厅时，把 `scenes/catalog.json` 加入导出预设的非资源文件筛选，并选用导出所有项目资源以包含动态加载的纹理和着色器。

## 接入主工程

把以下脚本挂在显示完整场景的 Sprite2D 上，将同尺寸源 SubViewport 的输出赋给该精灵的 texture。让源 SubViewport 只绘制游戏世界，这个显示精灵放在源视口之外。也可直接给普通 Sprite2D 的像素纹理使用同一脚本。

```gdscript
extends Sprite2D

func apply_fx(item: CanvasItem, shader: Shader, parameters: Dictionary) -> ShaderMaterial:
    var fx := ShaderMaterial.new()
    fx.shader = shader
    for key in parameters:
        fx.set_shader_parameter(key, parameters[key])
    item.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
    item.material = fx
    return fx

func _ready() -> void:
    apply_fx(self, preload("res://shaders/01_deepsea_caustics_godrays.gdshader"), {"strength": 0.72})
```

所有采样都在第 0 级 mip 上读取整数 texel。纹理坐标来自当前完整纹理，整数倍放大、最近邻过滤和像素对齐的节点变换共同保持最终显示锐度。使用未经旋转的 Sprite2D 或 TextureRect，局部效果使用裁好的单帧纹理；从精灵表取帧时先裁出独立纹理，并在四周留至少 2px 透明边距，以容纳位移和外描边。整幅效果需要在场景颜色已合成后取样。颜色调校按此工程的 Compatibility / LDR 模式制作。所有材质保留节点的颜色与透明度调制。

共用资源时使用独立的 ShaderMaterial 实例来设置各节点参数。时钟采用秒，带时钟的材质默认跟随 Godot 的 TIME。需要跟随暂停、音乐或回放时传入自己的累计时间。下例把 96 BPM 双拍与歌曲中首个强拍对齐，默认该强拍在 0 秒。

```gdscript
func sync_heart(fx: ShaderMaterial, music: AudioStreamPlayer, first_beat: float = 0.0) -> void:
    var heard := music.get_playback_position() + AudioServer.get_time_since_last_mix()
    heard -= AudioServer.get_output_latency()
    fx.set_shader_parameter("clock_seconds", maxf(0.0, heard - first_beat))
```

主角的冲击闪可在战斗状态机中这样驱动。游戏的角色运动、动画和 AI 在同一个冻结分支跳过更新，输入或物理状态机负责触发事件。以下层只冻结当前对象，闪色持续两个物理更新间隔。

```gdscript
var frozen_ticks := 0
var pending_flash := 0

func on_shrimp_impact(cyan: bool = true) -> void:
    pending_flash = 2 if cyan else 1

func _physics_process(delta: float) -> void:
    var fx := material as ShaderMaterial
    if pending_flash != 0:
        fx.set_shader_parameter("flash_mode", pending_flash)
        pending_flash = 0
        frozen_ticks = 2
    if frozen_ticks > 0:
        frozen_ticks -= 1
        return
    fx.set_shader_parameter("flash_mode", 0)
    # 在此处继续主角的运动、动画及战斗状态更新。
```

## 材质与参数

### 01　口腔光井 · Caustic shafts

口腔齿列上方的宽光束沿深度衰减，两列不同频率的正弦波在交点勾出焦散。将材质挂在整幅口腔合成纹理上。

`01_deepsea_caustics_godrays.gdshader`

| Uniform | 类型 | 默认值 | 范围 | 美术控制 |
|---|---|---|---|---|
| `strength` | `float` | `0.72` | `0.0, 1.0` | 焦散与光束的混合强度 |
| `clock_seconds` | `float` | `-1.0` | `—` | 外部时钟（秒），负值跟随 TIME |

```gdscript
apply_fx(self, preload("res://shaders/01_deepsea_caustics_godrays.gdshader"), {"strength": 0.72})
```

### 02　胃酸潮线 · Acid tide

把液面放在胃腔危险区的实际高度。两列整像素波峰、液下染色、液面薄雾和按列错开的上升泡环共同标出酸池边界。

`02_gastric_acid_surface_glow.gdshader`

| Uniform | 类型 | 默认值 | 范围 | 美术控制 |
|---|---|---|---|---|
| `surface_y` | `float` | `0.60` | `0.1, 0.9` | 液面的相对高度，自顶向下 |
| `strength` | `float` | `0.83` | `0.0, 1.0` | 液体、毒雾和气泡的混合强度 |
| `clock_seconds` | `float` | `-1.0` | `—` | 外部时钟（秒），负值跟随 TIME |

```gdscript
apply_fx(self, preload("res://shaders/02_gastric_acid_surface_glow.gdshader"), {"surface_y": 0.6, "strength": 0.83})
```

### 03　肺管流场 · Bronchial drift

风带的长轴跟随风向，亮头朝下游移动，背景沿法线偏移至相邻整像素。每个风管可使用独立材质，传入局部纹理坐标系中的风向。

`03_lung_wind_stream_distort.gdshader`

| Uniform | 类型 | 默认值 | 范围 | 美术控制 |
|---|---|---|---|---|
| `wind` | `vec2` | `vec2(1.0, 0.0)` | `—` | 风向向量；零向量停风 |
| `strength` | `float` | `0.78` | `0.0, 1.0` | 风带亮度与背景整像素折射幅度 |
| `clock_seconds` | `float` | `-1.0` | `—` | 外部时钟（秒），负值跟随 TIME |

```gdscript
apply_fx(self, preload("res://shaders/03_lung_wind_stream_distort.gdshader"), {"wind": Vector2(-1, 0.5), "strength": 0.78})
```

### 04　双拍心室 · Ventricular pulse

每个周期固定 0.625 秒。第一拍从周期起点起压，第二拍延后 0.1625 秒起压、幅度较低。暗角和肉壁形变共用同一包络。需要随音乐暂停或跳段时，传入与音频拍点对齐的外部时钟。

`04_heart_organ_pulse_vignette.gdshader`

| Uniform | 类型 | 默认值 | 范围 | 美术控制 |
|---|---|---|---|---|
| `pressure` | `float` | `0.84` | `0.0, 1.0` | 心肌位移与暗角压力 |
| `clock_seconds` | `float` | `-1.0` | `—` | 外部时钟（秒）；接音轨时传播放位置 |

```gdscript
apply_fx(self, preload("res://shaders/04_heart_organ_pulse_vignette.gdshader"), {"pressure": 0.84})
```

### 05　脑海镜面 · Cerebral mirror

水线以下逐行取自水线上方的镜像行，水平折射与 RGB 采样偏移均取整。三骸揭晓时将 reveal 拉到 1，随后在 0.25 秒内回落至 0。水位过高、镜像行超出纹理时延展顶行。

`05_brain_mirror_water_reflection.gdshader`

| Uniform | 类型 | 默认值 | 范围 | 美术控制 |
|---|---|---|---|---|
| `waterline` | `float` | `0.59` | `0.1, 0.9` | 水平镜面相对高度，自顶向下 |
| `ripple_px` | `float` | `2.0` | `0.0, 6.0` | 整行错位的最大像素幅度 |
| `reveal` | `float` | `0.0` | `0.0, 1.0` | 三骸揭晓瞬时色差包络 |
| `clock_seconds` | `float` | `-1.0` | `—` | 外部时钟（秒），负值跟随 TIME |

```gdscript
apply_fx(self, preload("res://shaders/05_brain_mirror_water_reflection.gdshader"), {"waterline": 0.59, "ripple_px": 2.0})
```

### 06　鲸魂余焰 · Spectral anatomy

头与躯干用独立材质实例。躯干采样沿整数行偏移、透明度随焰纹起伏，边沿明灭；头部保持原始轮廓，以暖白外缘和骨面高光提示危险。实际伤害区域由游戏的 Area2D 控制。

`06_whale_ghost_spectral_aura.gdshader`

| Uniform | 类型 | 默认值 | 范围 | 美术控制 |
|---|---|---|---|---|
| `head_mask` | `float` | `0.0` | `0.0, 1.0` | 躯干设 0；致命头部独立材质设 1 |
| `aura` | `float` | `0.86` | `0.0, 1.0` | 魂火、躯干透明度变化与头部描边的强度 |
| `clock_seconds` | `float` | `-1.0` | `—` | 外部时钟（秒），负值跟随 TIME |

```gdscript
# 在鲸魂父节点调用，节点路径按实际场景替换。
apply_fx($Head, preload("res://shaders/06_whale_ghost_spectral_aura.gdshader"), {"head_mask": 1.0, "aura": 0.86})
apply_fx($Body, preload("res://shaders/06_whale_ghost_spectral_aura.gdshader"), {"head_mask": 0.0, "aura": 0.86})
```

### 07　冲击余像 · Impact response

在带透明边距的单帧上做四邻域扩展，仅给第一圈透明 texel 着色。角色可切换纯白、青白、红闪；橘子、K17 锚、祭坛各自保持呼吸描边。顿帧的起止由游戏物理时钟驱动。

`07_hitstop_flash_and_pixel_outline.gdshader`

| Uniform | 类型 | 默认值 | 范围 | 美术控制 |
|---|---|---|---|---|
| `flash_mode` | `int` | `0` | `0, 3` | 0 常态、1 纯白、2 青白、3 受伤红 |
| `outline` | `float` | `0.88` | `0.0, 1.0` | 四邻域 1px 互动描边的强度 |
| `clock_seconds` | `float` | `-1.0` | `—` | 外部时钟（秒），用于描边呼吸 |

```gdscript
apply_fx(self, preload("res://shaders/07_hitstop_flash_and_pixel_outline.gdshader"), {"flash_mode": 0, "outline": 0.88})
```

### 08　破齿黎明 · First light

以源纹理亮度映射晨光色板，在视野上方叠加圆日及径向衰减的暖金光晕。dawn 以平滑曲线推进，0 保留原图，1 完成结局调色。

`08_coast_sunrise_bloom_palette.gdshader`

| Uniform | 类型 | 默认值 | 范围 | 美术控制 |
|---|---|---|---|---|
| `dawn` | `float` | `0.80` | `0.0, 1.0` | 从原始深海到晨曦色板的过渡进度 |
| `sun_x` | `float` | `0.66` | `0.0, 1.0` | 旭日相对横坐标 |

```gdscript
apply_fx(self, preload("res://shaders/08_coast_sunrise_bloom_palette.gdshader"), {"dawn": 0.8, "sun_x": 0.66})
```

## 素材和评审图

- 视差层和巨眼来自《场景瓦片与视差背景包》。2×2 墙面由原自动瓦片表四个材质面板的中心格拼成，每格 16×16。橘子、重锚和白祭坛按道具元数据的首帧裁取。
- 小河马使用《美术精灵动画帧包》的 32×32 idle 首帧。鲸魂使用《NPC与Boss精灵动画帧包》的 96×64 头部及 64×64 肩肋、胸肋、尾鳍首帧。复制后的纹理均在 [assets/](assets/)。
- [review/render_overview.py](review/render_overview.py) 与展厅读取同一份构图清单。Python 用 Pillow / NumPy 在 320×180 坐标上独立实现各效果，截取相同的 111×116 源 texel，以 2 倍最近邻排入双栏。04 捕捉第一拍，05 捕捉色差峰值，07 捕捉青白冲击帧。画板上的数字是所示帧的参数。
- 评审图附带从项目霞鹜文楷 Lite 制作的专用字形子集，授权见 [OFL 文本](review/LXGWWenKai-OFL.txt)。重绘不依赖主机中文字库。

## 验收与重绘

在本目录运行，Python 3.10+，Pillow 10.1+ 和 NumPy。可用 `python3 -m pip install pillow numpy` 安装依赖。

```sh
python3 validate_shaders.py
python3 review/render_overview.py
python3 validate_shaders.py --godot "$HOME/Applications/Godot-4.4.1.app/Contents/MacOS/Godot"
```

静态验收逐项比对着色器声明、括号、带类型和默认值的文档、资源路径、八组真实纹理取景和 1920×1080 总览图，成功输出 `STATIC_SHADERS_PASS`。指定 Godot 后先核对精确版本、导入项目，再以 headless 加载展厅并逐个检查编译反射、材质读写、键盘、滑块、两步顿帧和节点释放。运行器还检查引擎退出后的错误与泄漏日志。完整通过才报告 `GODOT_SHADERS_PASS`。headless 验收覆盖引擎着色语言编译与场景逻辑；显示器上的最终画面和驱动表现用 F5 复核。
