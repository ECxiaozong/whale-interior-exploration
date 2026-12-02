# 鲸魂曲 · CI 健康报告

2026-12-02T19:55:39.442465+00:00 · fast · Godot 未启用 · 45766 ms

| 统计 | PASS | FAIL | SKIP |
|---|---:|---:|---:|
| 模块 | 6 | 0 | 0 |
| 验证项 | 37 | 0 | 3 |

| 模块 | 结果 | ms |
|---|---|---:|
| 01_正式开发 | PASS | 2164 |
| 02_权威美术与音频资产 | PASS | 13065 |
| 03_宣发与出海交付 | PASS | 22686 |
| 04_策划文档与会议纪要 | PASS | 51 |
| 05_工程化CI与规范 | PASS | 125 |
| 99_历史归档与废弃原型 | PASS | 2925 |

| 验证器 | 覆盖范围 | 结果 | ms | 指标 / 诊断 |
|---|---|---|---:|---|
| `05_工程化CI与规范/工程化CI与团队开发规范/sync_assets_to_builds.py` | 上游与下游副本 SHA-256 | PASS | 125 | 133 个源文件 · 312 条映射 · 0 处差异 |
| `01_正式开发/Godot4_LDtk实时热重载无字主工程/validate_ldtk_godot.py` | 原生验证器 | PASS | 218 | Assets verified: 8 room shaders, 38 WAVs, 37 PNGs · LDtk 1.5.3 verified: 7 rooms, 52 entities — /Users/zongyi/Workspace/鲸鱼体内探索/05_工程化CI与规范/工程化CI与团队开发规范/.ci-ptd2q2d5/repo/01_正式开发/Godot4_LDtk实时热重载无字主工程/assets/levels/whale_requiem.ldtk · Tiled verified: 14 rooms, 8 tilesets — /Users/zongyi/Workspace/鲸鱼体内探索/05_工程化CI与规范/工程化CI与团队开发规范/.ci-ptd2q2d5/repo/01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/test_render_formal_overview.py` | 原生验证器 | PASS | 279 | Ran 1 test in 0.222s |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/test_validate_room_design.py` | 原生验证器 | PASS | 99 | Ran 13 tests in 0.020s |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_room_design.py` | 正式关卡设计（警告也失败） | PASS | 55 | [PASS] A1_01  219/576 格，开放 38.02% · [PASS] A1_02  203/576 格，开放 35.24% · [PASS] A6_01  197/576 格，开放 34.20% |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_tiled_world.py` | 原生验证器 | PASS | 1262 | 4 层鲸体 8016 × 1776 px，12 处独立竖井，18 处水平门。 · 31 个房间零重叠，主路 30/30，51/57 个有向出口已打通双侧共墙。 · 75 个生成文件经两次独立重建，逐字节一致。 |
| `01_正式开发/团队多人协作工具箱/test_doctor_all.py` | 原生验证器 | PASS | 124 | Ran 8 tests in 0.046s |
| `01_正式开发/团队多人协作工具箱/test_summarize_playtest.py` | 原生验证器 | PASS | 127 | Ran 9 tests in 0.080s |
| `01_正式开发/团队多人协作工具箱/test_team_sync.py` | 按选项跳过 | SKIP | 0 | --skip-team-sync |
| `02_权威美术与音频资产/Godot4_像素着色器与氛围特效库/validate_shaders.py` | 原生验证器 | PASS | 630 | STATIC_SHADERS_PASS   8 shaders   ／   40 resource paths   ／   28 PNG assets |
| `02_权威美术与音频资产/NPC与Boss精灵动画帧包/validate_npc_boss_pack.py` | 原生验证器 | PASS | 134 | PASS  7 PNG signatures / CRC / decoding, integer grids, transparent gutters and alpha palettes · PASS  6 atlases, 27 tracks, 104 frame slices, all poses distinct within each track · PASS  original PCM roar + single cue, reveal endpoints, native scene and 3x nearest copy |
| `02_权威美术与音频资产/test_import_art_asset.py` | 原生验证器 | PASS | 4109 | Ran 11 tests in 4.047s |
| `02_权威美术与音频资产/test_verify_art_delivery.py` | 原生验证器 | PASS | 1998 | Ran 11 tests in 1.936s |
| `02_权威美术与音频资产/场景瓦片与视差背景包/validate_tiles_pack.py` | 原生 static_checks | PASS | 104 | 26 张 PNG 全部通过签名、完整解码、RGBA、尺寸和透明底检查。 · 装饰图集的 25 个切片均按 16 px 网格对齐，互不重叠，覆盖全部可见像素。 · 场景外部依赖均存在，六幕最近邻和重复间距正确。抽查 69 个瞳孔偏移位置，均未越出眼窝。 |
| `02_权威美术与音频资产/特效粒子与UI像素资产包/validate_vfx_ui_pack.py` | 原生验证器 | PASS | 261 | PASS  8 RGBA PNGs, alpha, native palettes, geometry and 3x preview · PASS  12 animations / 68 distinct drawings within their strips, 68 atlas references, timing and loops · PASS  15 generated files match manifest and in-memory rebuild byte for byte |
| `02_权威美术与音频资产/美术精灵动画帧包/validate_sheets.py` | 原生验证器 | PASS | 125 | PASS  hippo_base_sheet          192×192  6 actions  24 frames · PASS  hippo_puffer_sheet        192×144  3 actions  9 frames · PASS  5 PNGs, 4 JSONs, 14 actions, 52 unique action frames checked against overview |
| `02_权威美术与音频资产/音频与原声带包/build_audio.py` | 原生验证器 | PASS | 5704 | PASS  6 music loops + 32 one-shots = 38 WAV |
| `03_宣发与出海交付/Steam商店实机截图包/validate_screenshots.py` | PNG 哈希、6 倍像素、HUD 与接触表 | PASS | 450 | 21/21 decoded RGB8 PNGs with verified SHA-256; 20/20 exact 6 x 6 grids. · 10/10 pixel-identical playfields outside HUD; 70/70 atlas icons; 10/10 contact thumbnails. · Public 01-08; spoiler metadata confirmed on both 09-10 pairs and the review contact sheet. |
| `03_宣发与出海交付/出海宣发与Playtest套件/validate_launch_kit.py` | 原生验证器 | PASS | 4146 | PASS local links 124/124 · 91 unique files · 38 WAV hashes · 6 murals · 5 capsules · press ZIP · PASS copy lengths 30/100/300 · contiguous 60 s / 3 hooks · questionnaire and atlas · 25 checks · three presets · PASS official Draft 7 + session semantics · 707 events / 5 end-to-end sessions · two reports reproduced · negative fixtures · observer round trip |
| `03_宣发与出海交付/原声带数字专辑包/validate_ost_album.py` | 双格式解码、母带哈希与响度 | PASS | 9847 | PASS  14 files  726.001s  56,726,887 bytes |
| `03_宣发与出海交付/叙事壁画与宣发资产包/validate_murals_store.py` | 原生验证器 | PASS | 229 | PASS  1280×720  8-bit RGB    747,913 B  σ=41.3  murals/mural_01_swallowed_harmony.png · PASS  1280×720  8-bit RGB    740,206 B  σ=40.7  murals/mural_02_shrimp_sacrifice.png · 12/12 expected PNGs passed; 12 PNGs found; 0 error(s). |
| `03_宣发与出海交付/多语种出海本地化包/validate_localization.py` | 原生验证器 | PASS | 71 | Godot 141 keys (134 source, 31 slice); Web 416 keys (253 source phrases, 22 additional keys); 51 room titles. All 8 locales agree with source coverage. |
| `03_宣发与出海交付/官网与宣发展示页/test_showcase.mjs` | 资源、脚本与引用静态校验 | PASS | 140 | PASS static · 133 images, 39 Opus originals and byte-identical file adapters, 51 rooms, references and scripts |
| `03_宣发与出海交付/宣传片与实机GIF素材包/validate_media_pack.py` | MP4/GIF/接触表静态结构 | PASS | 74 | MP4 faststart 14917976 B · 6 GIF / 330 frames · 1920×1080 PNG |
| `03_宣发与出海交付/手柄无障碍与成就套件/validate_a11y_kit.py` | 原生验证器 | PASS | 572 | PASS 16 bilingual achievements, 16 distinct icon crops, LiveSplit 1.7 XML with 6 + 30 ordered segments · PASS 3 source sheets, 30 image patches, 75 pair/mode comparisons, 1920×1080 PNG |
| `03_宣发与出海交付/立项宣讲与世界观设定集/validate_decks.py` | 双语 PDF 内容、嵌入 ZIP 与 24 页渲染 | PASS | 7157 | PASS EN ／ 12 pages ／ 960 × 540 pt ／ 6,135,899 bytes ／ 3 embedded Unicode subsets ／ keywords, bounds, bookmarks, 51-room ZIP (3,881,257 bytes), 12 renders · PASS ZH ／ 12 pages ／ 960 × 540 pt ／ 8,597,165 bytes ／ 5 embedded Unicode subsets ／ keywords, bounds, bookmarks, 51-room ZIP (3,881,257 bytes), 12 renders · PASS matching demo SHA-256 443e9da310c3a7f411fa491dff1c52d5528ca1251773cd5c9cdc1b8c39c6f54f |
| `04_策划文档与会议纪要/完整关卡策划蓝图/03_房间连通与数值标尺自动校验.py` | 原生验证器 | PASS | 51 | PASS 七问 30/30（210/210），00、01 与 JSON 逐字一致 · PASS BFS 30/30 + SEA，84 个可达状态；四级能力与破脑/断后/终锚/破齿阻断测试通过 · PASS 38/38 个不同音频 ID 实际绑定，类型、路径与触发点齐全 |
| `99_历史归档与废弃原型/Godot4_30房全图灰盒工程/validate_30_world.py` | 原生验证器 | PASS | 247 | STATIC_30_WORLD_PASS ／ 30 rooms + SEA ／ 57 directed exits ／ 13520 native cells ／ 445 resource references ／ 38 audio clips ／ 9 oranges / 3 paired altars · STATIC_30_RICH_PASS ／ 90 parallax layers / 5 tracking eyes / R26 mirror / 3 holdouts ／ 2 clean rebuilds match shipped bytes ／ SHA-256 825aca29b4bed401edd83ab4ab0e65c3db89cf2032ed99864117abbacbf79c18 |
| `99_历史归档与废弃原型/Godot4_手感调参实验室/validate_tuning_lab.py` | 原生验证器 | PASS | 80 | STATIC_TUNING_LAB_PASS  refs=40  PNG=10  WAV=38  JSON=5  controls=16  presets=3 |
| `99_历史归档与废弃原型/Godot4_鲸魂曲原型工程/validate_project.py` | 只读归档兼容观察项（历史已知） · 按选项跳过 | SKIP | 0 | --no-frozen |
| `99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程/validate_ldtk_world.py` | 只读归档兼容观察项（历史已知） · 按选项跳过 | SKIP | 0 | --no-frozen |
| `99_历史归档与废弃原型/技术验证_Godot与数值标定/simulate_physics.py` | 原生验证器 | PASS | 720 | PASS  60 Hz 弹道、8 向、硬面射线、虾脉冲、沉底跳、慢落与水面深度标尺。 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/check_project.py` | 原生验证器 | PASS | 71 | OK: 51 rooms, connected edge links and exits, valid terrain, synced physics, atlas and 23 PNG slots |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/replay_requiem.mjs` | 原生验证器 | PASS | 387 | Ending reached with input only: 20063 physics frames, 1032 instrument inputs, 45 rooms. { falls: 0, hits: 0, resets: 0, deaths: 0, shots: 37 } |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_atlas_widget.mjs` | 原生验证器 | PASS | 104 | tests 2, pass 2, fail 0, skipped 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_github_sync.mjs` | 原生验证器 | PASS | 263 | tests 13, pass 13, fail 0, skipped 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_play_physics.mjs` | 原生验证器 | PASS | 735 | tests 26, pass 26, fail 0, skipped 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_requiem_browser.mjs` | 仅浏览器用例语法（交互见 full） | PASS | 24 | 退出码 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_requiem_media.mjs` | 原生验证器 | PASS | 97 | tests 8, pass 8, fail 0, skipped 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_self_update.mjs` | 原生验证器 | PASS | 197 | tests 2, pass 2, fail 0, skipped 0 |
