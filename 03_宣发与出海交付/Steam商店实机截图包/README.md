# 《鲸魂曲》十景截图包 · Whale Requiem

**公开选图用 01–08。09–10 的两个版本及整张接触表均含后期剧情，仅供评委或发售后使用。** 每组提供同名的英文 HUD 版与洁净版。洁净版保留角色、机关、光照和技能特效，可直接按 16:9 排版。

这组图片由 Python 读取 Godot 六幕房间的 TileMapLayer、节点坐标和游戏原始像素图集离线渲染。机位、部分机关摆位、表情、光照及特效时刻经过编排。Godot 4.4.1 图形启动探针在本机以退出码 134 中止，本包没有运行中游戏视口的直接截帧。需要提交运行时实拍证明时，应另行从送审构建采集。图片质检结果仅覆盖下列文件与像素指标。

## 选图

| 编号 | 场景与可见玩法 | HUD 版 | 洁净版 |
| --- | --- | --- | --- |
| 01 | 齿隙天光下，奶白河马回头看见橘子。水沟两侧露出软肉和硬骨。 | [口腔首屏](with_hud/01_mouth_first_contrast.png) | [口腔首屏](clean_no_hud/01_mouth_first_contrast.png) |
| 02 | 虾螯从右下方命中骨沿，青白冲击环与向左上方弹开的主角同屏。 | [手枪虾反冲](with_hud/02_shrimp_recoil_hitstop.png) | [手枪虾反冲](clean_no_hud/02_shrimp_recoil_hitstop.png) |
| 03 | 酸池旁的四块墙面按 2×2 排列。粗糙在上、光滑在下，硬质在左、软质在右。骨箱压住右岸的压板。 | [胃囊材质谜题](with_hud/03_stomach_2x2_material_puzzle.png) | [胃囊材质谜题](clean_no_hud/03_stomach_2x2_material_puzzle.png) |
| 04 | 取得河豚能力后回到胃囊。月牙眼河豚滑过酸面，三颗心同时亮起护盾边框。 | [河豚免酸](with_hud/04_puffer_acid_glide.png) | [河豚免酸](clean_no_hud/04_puffer_acid_glide.png) |
| 05 | 深潜积蓄的浮力将河豚送出水面，右侧风线标出下一段上升气流。 | [肺部破水](with_hud/05_lung_deep_water_breach.png) | [肺部破水](clean_no_hud/05_lung_deep_water_breach.png) |
| 06 | 小章鱼帽随主角倒挂在骨梁下，脚下的光滑鳍、粘液与尖刺一览可见。 | [心脏倒挂](with_hud/06_heart_octopus_ceiling.png) | [心脏倒挂](clean_no_hud/06_heart_octopus_ceiling.png) |
| 07 | 重锚脱槽。粉色吸附连线、青色虾螯和锚槽处的金色火花分别标出受力位置。 | [K17 拔锚](with_hud/07_k17_heavy_anchor_yank.png) | [K17 拔锚](clean_no_hud/07_k17_heavy_anchor_yank.png) |
| 08 | 小河马来到白光祭坛，水母漂过第一幕石刻。取景使用白坛的脉冲帧。 | [壁画与白坛](with_hud/08_ancient_mural_and_altar.png) | [壁画与白坛](clean_no_hud/08_ancient_mural_and_altar.png) |
| 09 | **[SPOILER]** 第五幕镜像揭示。 | [评委图 09](with_hud/09_SPOILER_brain_mirror_truth.png) | [评委图 09](clean_no_hud/09_SPOILER_brain_mirror_truth.png) |
| 10 | **[SPOILER]** 第六幕鲸魂追逐。 | [评委图 10](with_hud/10_SPOILER_whale_ghost_chase.png) | [评委图 10](clean_no_hud/10_SPOILER_whale_ghost_chase.png) |

[含剧透 · 5×2 接触表](00_Steam商店十图预览接触表.png) 按 HUD 版序号排列。末两组在文件名中保留 `SPOILER`，PNG 内置标题、接触表图注和清单另标 `[SPOILER]`。[机器清单](screenshots_manifest.json) 提供相对路径、字节数、SHA-256、房间来源、编排说明、HUD 状态及使用范围。

## 渲染与重建

在本目录运行下列命令。第一条生成整套成品，第二条在包内临时目录独立重绘并与交付文件逐字节比对。只做文件与像素校验可省略 `--rebuild`。

```sh
python3 -B build_screenshots.py
python3 -B validate_screenshots.py --rebuild
```

构建需要 Python 3.10+、Pillow 和 NumPy。保留本包与原型工程、四个角色/环境/UI 素材目录、叙事壁画包、宣传片脚本目录的相对位置。验证器单独运行需要 Pillow，以及相邻素材包的 HUD 图集和 JSON。此 Mac 的默认 Python 缺少 NumPy 时，构建器会使用已有的 Codex Python。此次用于字节级复建的版本为 Python 3.12.14、Pillow 13.0.0、NumPy 2.3.5 和 zlib 1.2.12。字形取自游戏工程内的字体文件。

六幕共用宣传片脚本的图集切片、视差与鲸骨接口，房间固体和流体从原型场景的 12 字节格记录解码。第 04 张以 16 像素为一格，从物理标定取得 1.5 格河豚尺寸，在世界中绘为 24×24，再做场景近摄。第 05 张从同一套浮力标定取出水后的物理帧。所有取景先落在 320×180 世界底图上。构建器复制底图后，按原型 `interface.gd` 的位置、图集状态、九宫格按钮和英文文案绘制 HUD，再将两版分别以最近邻精确放大六倍。

## 交付质检

| 检查项 | 实测结果 |
| --- | --- |
| PNG 格式与完整性 | 全部 21 张通过 IHDR、完整解码、PNG 结束块和 SHA-256 校验。均为 1920×1080、每通道 8 bit 的不透明 RGB 单帧 PNG。 |
| 整数网格 | 20 张截图各自缩回 320×180 再最近邻放大，逐像素比较无差异，覆盖每个 6×6 色块。 |
| HUD 隔离 | 十对的原生第 20–160 行完全相同。允许变化的区域为第 0–19 行与第 161–179 行，行号从零开始。 |
| HUD 内容 | 70 个图标逐个与源图集的不透明像素比对通过，包括 04、05 的护盾心，以及 07 同时激活的虾螯和章鱼帽。 |
| 信息熵 | 20 张截图原生灰度 Shannon 熵为 5.0835–6.4294 bit/像素。包内阈值为 4.75。 |
| 场景去重 | 排除 HUD 后，把世界画面缩至 32×18 灰度图，检查全部 45 个配对的平均绝对亮度差。最接近的 01/08 为 18.854，阈值为 12，亮度范围为 0–255。 |
| 预览与复建 | 接触表十格均与对应 HUD 图的缩略图逐像素相同。独立复建的 21 张 PNG 和 JSON 清单逐字节相同。 |

HUD 十图共 467,061 字节，洁净十图共 439,218 字节，接触表 335,113 字节。图像合计 **1,241,392 字节**。
