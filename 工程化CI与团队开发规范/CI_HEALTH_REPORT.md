# 鲸魂曲 · CI 健康报告

2026-12-01T23:40:33.847035+00:00 · fast · Godot 未启用 · 57019 ms

| 统计 | PASS | FAIL | SKIP |
|---|---:|---:|---:|
| 模块 | 22 | 0 | 0 |
| 验证项 | 29 | 0 | 0 |

| 模块 | 结果 | ms |
|---|---|---:|
| Godot4_30房全图灰盒工程 | PASS | 259 |
| Godot4_像素着色器与氛围特效库 | PASS | 577 |
| Godot4_手感调参实验室 | PASS | 78 |
| Godot4_鲸魂曲原型工程 | PASS | 131 |
| NPC与Boss精灵动画帧包 | PASS | 142 |
| Steam商店实机截图包 | PASS | 216 |
| 出海宣发与Playtest套件 | PASS | 2968 |
| 原声带数字专辑包 | PASS | 21618 |
| 叙事壁画与宣发资产包 | PASS | 345 |
| 场景瓦片与视差背景包 | PASS | 145 |
| 多语种出海本地化包 | PASS | 92 |
| 完整关卡策划蓝图 | PASS | 73 |
| 官网与宣发展示页 | PASS | 194 |
| 宣传片与实机GIF素材包 | PASS | 76 |
| 工程化CI与团队开发规范 | PASS | 109 |
| 手柄无障碍与成就套件 | PASS | 550 |
| 技术验证_Godot与数值标定 | PASS | 1061 |
| 特效粒子与UI像素资产包 | PASS | 366 |
| 立项宣讲与世界观设定集 | PASS | 12744 |
| 美术精灵动画帧包 | PASS | 183 |
| 音频与原声带包 | PASS | 5152 |
| 鲸体关卡工坊 | PASS | 5279 |

| 验证器 | 覆盖范围 | 结果 | ms | 指标 / 诊断 |
|---|---|---|---:|---|
| `工程化CI与团队开发规范/sync_assets_to_builds.py` | 上游与下游副本 SHA-256 | PASS | 109 | 133 个源文件 · 312 条映射 · 0 处差异 |
| `Godot4_30房全图灰盒工程/validate_30_world.py` | 原生验证器 | PASS | 259 | STATIC_30_WORLD_PASS ／ 30 rooms + SEA ／ 57 directed exits ／ 13520 native cells ／ 445 resource references ／ 38 audio clips ／ 9 oranges / 3 paired altars · STATIC_30_RICH_PASS ／ 90 parallax layers / 5 tracking eyes / R26 mirror / 3 holdouts ／ 2 clean rebuilds match shipped bytes ／ SHA-256 825aca29b4bed401edd83ab4ab0e65c3db89cf2032ed99864117abbacbf79c18 |
| `Godot4_像素着色器与氛围特效库/validate_shaders.py` | 原生验证器 | PASS | 577 | STATIC_SHADERS_PASS   8 shaders   ／   40 resource paths   ／   28 PNG assets |
| `Godot4_手感调参实验室/validate_tuning_lab.py` | 原生验证器 | PASS | 78 | STATIC_TUNING_LAB_PASS  refs=40  PNG=10  WAV=38  JSON=5  controls=16  presets=3 |
| `Godot4_鲸魂曲原型工程/validate_project.py` | 原生验证器 | PASS | 131 | STATIC_SIX_ACT_PASS ／ 43 PNG ／ 52 player + 104 NPC/Boss + 68 VFX frames ／ 38 verified WAV ／ 204 atlas cells ／ 6 rooms + 6 BGM ／ EN + zh_CN · STATIC_GOLD_EDITION_PASS ／ 141 keys × 8 locales ／ 16 achievements ／ 8 bilingual sound cues |
| `NPC与Boss精灵动画帧包/validate_npc_boss_pack.py` | 原生验证器 | PASS | 142 | PASS  7 PNG signatures / CRC / decoding, integer grids, transparent gutters and alpha palettes · PASS  6 atlases, 27 tracks, 104 frame slices, all poses distinct within each track · PASS  original PCM roar + single cue, reveal endpoints, native scene and 3x nearest copy |
| `Steam商店实机截图包/validate_screenshots.py` | PNG 哈希、6 倍像素、HUD 与接触表 | PASS | 216 | 21/21 decoded RGB8 PNGs with verified SHA-256; 20/20 exact 6 x 6 grids. · 10/10 pixel-identical playfields outside HUD; 70/70 atlas icons; 10/10 contact thumbnails. · Public 01-08; spoiler metadata confirmed on both 09-10 pairs and the review contact sheet. |
| `出海宣发与Playtest套件/validate_launch_kit.py` | 原生验证器 | PASS | 2968 | PASS local links 124/124 · 91 unique files · 38 WAV hashes · 6 murals · 5 capsules · press ZIP · PASS copy lengths 30/100/300 · contiguous 60 s / 3 hooks · questionnaire and atlas · 25 checks · three presets · PASS official Draft 7 + session semantics · 707 events / 5 end-to-end sessions · two reports reproduced · negative fixtures · observer round trip |
| `原声带数字专辑包/validate_ost_album.py` | 双格式解码、母带哈希与响度 | PASS | 21618 | PASS  14 files  726.001s  56,726,887 bytes |
| `叙事壁画与宣发资产包/validate_murals_store.py` | 原生验证器 | PASS | 345 | PASS  1280×720  8-bit RGB    747,913 B  σ=41.3  murals/mural_01_swallowed_harmony.png · PASS  1280×720  8-bit RGB    740,206 B  σ=40.7  murals/mural_02_shrimp_sacrifice.png · 12/12 expected PNGs passed; 12 PNGs found; 0 error(s). |
| `场景瓦片与视差背景包/validate_tiles_pack.py` | 原生 static_checks | PASS | 145 | 25 张 PNG 全部通过签名、完整解码、RGBA、尺寸和透明底检查。 · 六幕共 18 层的 x=0 与 x=319 各 180 个 RGBA 像素完全相等。远层全不透明，中、近层保留硬边透明窗口。 · 场景外部依赖均存在，六幕最近邻和重复间距正确。抽查 69 个瞳孔偏移位置，均未越出眼窝。 |
| `多语种出海本地化包/validate_localization.py` | 原生验证器 | PASS | 92 | Godot 141 keys (134 source, 31 slice); Web 416 keys (253 source phrases, 22 additional keys); 51 room titles. All 8 locales agree with source coverage. |
| `完整关卡策划蓝图/03_房间连通与数值标尺自动校验.py` | 原生验证器 | PASS | 73 | PASS 七问 30/30（210/210），00、01 与 JSON 逐字一致 · PASS BFS 30/30 + SEA，84 个可达状态；四级能力与破脑/断后/终锚/破齿阻断测试通过 · PASS 38/38 个不同音频 ID 实际绑定，类型、路径与触发点齐全 |
| `官网与宣发展示页/test_showcase.mjs` | 资源、脚本与引用静态校验 | PASS | 194 | PASS static · 133 images, 39 Opus originals and byte-identical file adapters, 51 rooms, references and scripts |
| `宣传片与实机GIF素材包/validate_media_pack.py` | MP4/GIF/接触表静态结构 | PASS | 76 | MP4 faststart 14917976 B · 6 GIF / 330 frames · 1920×1080 PNG |
| `手柄无障碍与成就套件/validate_a11y_kit.py` | 原生验证器 | PASS | 550 | PASS 16 bilingual achievements, 16 distinct icon crops, LiveSplit 1.7 XML with 6 + 30 ordered segments · PASS 3 source sheets, 30 image patches, 75 pair/mode comparisons, 1920×1080 PNG |
| `技术验证_Godot与数值标定/simulate_physics.py` | 原生验证器 | PASS | 1061 | PASS  60 Hz 弹道、8 向、硬面射线、虾脉冲、沉底跳、慢落与水面深度标尺。 |
| `特效粒子与UI像素资产包/validate_vfx_ui_pack.py` | 原生验证器 | PASS | 366 | PASS  8 RGBA PNGs, alpha, native palettes, geometry and 3x preview · PASS  12 animations / 68 distinct drawings within their strips, 68 atlas references, timing and loops · PASS  15 generated files match manifest and in-memory rebuild byte for byte |
| `立项宣讲与世界观设定集/validate_decks.py` | 双语 PDF 内容、嵌入 ZIP 与 24 页渲染 | PASS | 12744 | PASS EN ／ 12 pages ／ 960 × 540 pt ／ 6,135,899 bytes ／ 3 embedded Unicode subsets ／ keywords, bounds, bookmarks, 51-room ZIP (3,881,257 bytes), 12 renders · PASS ZH ／ 12 pages ／ 960 × 540 pt ／ 8,597,165 bytes ／ 5 embedded Unicode subsets ／ keywords, bounds, bookmarks, 51-room ZIP (3,881,257 bytes), 12 renders · PASS matching demo SHA-256 443e9da310c3a7f411fa491dff1c52d5528ca1251773cd5c9cdc1b8c39c6f54f |
| `美术精灵动画帧包/validate_sheets.py` | 原生验证器 | PASS | 183 | PASS  hippo_base_sheet          192×192  6 actions  24 frames · PASS  hippo_puffer_sheet        192×144  3 actions  9 frames · PASS  5 PNGs, 4 JSONs, 14 actions, 52 unique action frames checked against overview |
| `音频与原声带包/build_audio.py` | 原生验证器 | PASS | 5152 | PASS  6 music loops + 32 one-shots = 38 WAV |
| `鲸体关卡工坊/tools/check_project.py` | 原生验证器 | PASS | 158 | OK: 51 rooms, connected edge links and exits, valid terrain, synced physics, atlas and 23 PNG slots |
| `鲸体关卡工坊/tools/replay_requiem.mjs` | 原生验证器 | PASS | 975 | Ending reached with input only: 20063 physics frames, 1032 instrument inputs, 45 rooms. { falls: 0, hits: 0, resets: 0, deaths: 0, shots: 37 } |
| `鲸体关卡工坊/tools/test_atlas_widget.mjs` | 原生验证器 | PASS | 335 | tests 2, pass 2, fail 0, skipped 0 |
| `鲸体关卡工坊/tools/test_github_sync.mjs` | 原生验证器 | PASS | 590 | tests 13, pass 13, fail 0, skipped 0 |
| `鲸体关卡工坊/tools/test_play_physics.mjs` | 原生验证器 | PASS | 1589 | tests 26, pass 26, fail 0, skipped 0 |
| `鲸体关卡工坊/tools/test_requiem_browser.mjs` | 仅浏览器用例语法（交互见 full） | PASS | 82 | 退出码 0 |
| `鲸体关卡工坊/tools/test_requiem_media.mjs` | 原生验证器 | PASS | 250 | tests 8, pass 8, fail 0, skipped 0 |
| `鲸体关卡工坊/tools/test_self_update.mjs` | 原生验证器 | PASS | 1300 | tests 2, pass 2, fail 0, skipped 0 |
