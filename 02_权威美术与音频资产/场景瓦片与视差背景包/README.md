# 鲸魂曲 · 场景瓦片与视差背景包

[总览检视图](./00_瓦片与视差总览检视图.png)　·　[本次质检记录](./输出报告.md)

将 `tilesets/`、`props/`、`parallax/` 原样放入 Godot 项目的任意资源子目录。包内场景和资源均用相对路径。用 320 × 180 逻辑视口、整数倍显示，可保持 1 个源像素对应固定数量的屏幕像素。

## 绘制墙面与液面

实例化 `tilesets/wall_layer.tscn` 即可得到已绑定 TileSet、启用最近邻过滤的 TileMapLayer。已有图层可直接指定 `wall_2x2_tileset.tres`，并在 CanvasItem 的 Texture Filter 中选择 Nearest。PNG 使用 Lossless 压缩、关闭 mipmaps。采样由场景节点控制。[Godot 4.4 TileSetAtlasSource](https://docs.godotengine.org/en/4.4/classes/class_tilesetatlassource.html)

墙图集为 320 × 160，源 ID 为 0。每个材质面板占 10 × 5 格，面板左上 3 × 3 按实际拼接顺序排列，首行第 4 格为孤块。每种材质包含 47 种边与角组合及 3 个中心纹理变化。在编辑器 Terrains 面板中选材质并使用 Connect 画笔。

| 材质 / material_name | 图集面板原点（格） | Terrain Set | 虾反冲 | 章鱼吸附 | 物理层位值 |
| --- | --- | ---: | --- | --- | ---: |
| 硬骨壁 / Hard Bone | (0, 0) | 0 | 是 | 是 | 1 |
| 软肉壁 / Soft Flesh | (10, 0) | 1 | 否 | 是 | 2 |
| 光滑硬壁 / Slick Hard | (0, 5) | 2 | 是 | 否 | 4 |
| 粘液软壁 / Mucus Soft | (10, 5) | 3 | 否 | 否 | 8 |

四套 terrain 各自的 terrain ID 均为 0。不同材质需要紧贴时，可各用一个共享该资源的 TileMapLayer。每格碰撞是 16 × 16 方形，贴齐格线；轮廓微小缺角只参与美术表现。角色碰撞掩码勾选第 1–4 层时，可检测全部四类墙。

```gdscript
# wall_layer 是绑定本包 TileSet 的 TileMapLayer。以下绘制软肉壁。
var cells: Array[Vector2i] = [Vector2i(2, 3), Vector2i(3, 3), Vector2i(3, 4)]
wall_layer.set_cells_terrain_connect(cells, 1, 0, false)
var hit := wall_layer.get_cell_tile_data(Vector2i(2, 3))
var can_recoil: bool = hit.get_custom_data("can_shrimp_recoil")
var can_cling: bool = hit.get_custom_data("can_octo_cling")
var material: String = hit.get_custom_data("material_name")
```

流体源 ID 为 1。绘制表面的左端帧后，引擎自动播放整组。主体格向水平或垂直方向平铺。清水与胃酸使用半透明液体色阶，可叠在场景上，两个表面的高光保持实色。

| 类别 | 表面图集坐标 | 循环 | 主体坐标 | material_name |
| --- | --- | --- | --- | --- |
| 海水 | (0, 0) | 4 帧，6 fps | (4, 0) | Water |
| 胃酸 | (0, 1) | 4 帧，5 fps | (4, 1) | Acid |

流体格保留空碰撞。关卡可读取 `material_name` 或使用 Area2D 驱动涉水、起浮和胃酸伤害。按画板，普通态接触胃酸扣 1 心，河豚态免疫。

## 道具切片

`props_sheet.json` 使用左上角为原点的像素坐标。`sprites` 下每组包含 `pivot` 和有序 `frames`，每帧含 `state` 与 `rect=[x,y,width,height]`。枢轴是帧内局部坐标。可把同一图集赋给多个 AtlasTexture，以每帧的 rect 建立 region。

| 组 | 格 / 像素 | 状态 |
| --- | ---: | --- |
| fishbone、teeth_gate | 16 | 鱼骨上、下、左、右四向；鲸齿上颌、下颌可分别移动 |
| bone_crate、spring_plug | 16 | 骨箱静置；弹性骨刺塞住、拔出 |
| salt、bone_platform | 16 | 完整、过渡、碎裂 |
| orange、candle | 16 | 橘子两帧微光；烛台熄灭一帧、燃烧三帧 |
| heavy_hatch、rust_anchor | 32 | K17 锁紧、松动 |
| altar_white、altar_blood | 32 | 圣洁、血蚀各含静息和脉动两帧 |

尖刺方向、鲸齿上下与机关状态由玩法选择。烛台只循环 flame_1 至 flame_3。橘子作为回血点保留场景中饱和度最高的橙色。

## 六幕视差与追踪巨眼

每幕的 `parallax.tscn` 可直接实例化。三层均为 320 × 180 RGBA，远层为不透明底，中、近层使用透明遮片。每层水平重复间距为 320，三层水平滚动比例依次为 0.14、0.36、0.70。首尾像素列完全相同。320 像素宽的基准画面可直接使用预设，特别宽的视口可按需增加 repeat_times。[Godot 4.4 Parallax2D](https://docs.godotengine.org/en/4.4/classes/class_parallax2d.html)

| 目录 | 空间地标 |
| --- | --- |
| act1_mouth | 左侧齿缝天光、肋弓、鲸须与近处骨刺 |
| act2_stomach | 暗红肌褶、绿雾与胃酸池、折桅沉船 |
| act3_lung | 由近及远的肋骨风管、上升气流、孢孔状气道组织 |
| act4_heart | 献祭队列壁画、分支动脉与心室 |
| act5_brain | 粉紫神经星云、鲸族壁画、水上断桥与水下完整倒影 |
| act6_requiem | 红蓝错位鲸骨、坍塌骨桥、通向齿缝的冷白出口 |

大脑场景中的眼窝与瞳孔是两个居中的 Sprite2D。组件位于独立的 `Gaze` 视差节点，随近层滚动，保留单只眼睛。将该实例的 `target` 指向同一视口中的玩家即可驱动视线。

```gdscript
$BrainScenery/Gaze/AbyssEye.target = $Player
```

脚本在屏幕坐标中定位目标，再换算到眼窝局部坐标。瞳孔位移限制在水平 ±8、垂直 ±2 像素的椭圆内，并取整。眼窝画布 64 × 40，瞳孔画布 16 × 16，装配时两者中心重合。未绑定目标时瞳孔居中。

## 重建与验收

在本目录运行。生成器使用 Python 3 和 Pillow；本次使用 Pillow 12.3.0。检视图使用本机 macOS 系统字体，游戏 PNG 的生成不涉及字体。source/organ_relief.png 保留了从随附 04 号设定表提取的六块明度样本，用于远景组织纹理；肋弓、肌褶、桥、道具与墙块均在各自原生分辨率绘制。

```sh
python3 -B build_tiles_and_parallax.py
python3 -B validate_tiles_pack.py --rebuild
```

可选的 `--rebuild` 会在独立目录重建并逐字节比较输出。验证器先解码 PNG 并检查透明通道、逐层比较首尾列，再核对道具切片、地形邻接组合、碰撞和材质字段。随后在包内临时目录复制运行时素材与自包含编辑器，执行 Godot 的 `--headless --import` 和 `qa/probe.gd`，结束后清理临时工程。可通过 `--godot /path/to/Godot` 指定 4.4.1 可执行文件。

引擎探针会读取每格自定义数据、实际铺设含孔洞、窄路和孤块的四张地形测试图，核对液体帧索引，加载全部运行时纹理与场景，并向左右移动目标检查瞳孔。脚本以退出码 0 和 `WHALE_QA_PASS` 表示完整通过，每次运行更新[输出报告](./输出报告.md)。
