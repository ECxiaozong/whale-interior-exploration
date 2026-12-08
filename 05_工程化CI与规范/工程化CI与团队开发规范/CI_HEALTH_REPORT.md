# 鲸魂曲 · CI 健康报告

2026-12-07T15:08:31.825514+00:00 · fast · Godot 未启用 · 50731 ms

| 统计 | PASS | FAIL | SKIP |
|---|---:|---:|---:|
| 门禁模块 | 5 | 0 | 0 |
| 门禁验证项 | 25 | 0 | 1 |
| 历史快照观察项 | 11 | 4 | 0 |

| 模块 | 结果 | ms |
|---|---|---:|
| 01_正式开发 | PASS | 18444 |
| 02_权威美术与音频资产 | PASS | 8140 |
| 03_宣发与出海交付 | PASS | 14486 |
| 04_策划文档与会议纪要 | PASS | 56 |
| 05_工程化CI与规范 | PASS | 90 |

| 验证器 | 覆盖范围 | 结果 | ms | 指标 / 诊断 |
|---|---|---|---:|---|
| `05_工程化CI与规范/工程化CI与团队开发规范/sync_assets_to_builds.py` | 上游与下游副本 SHA-256 | PASS | 90 | 116 个源文件 · 119 条映射 · 0 处差异 |
| `01_正式开发/Godot4_LDtk实时热重载无字主工程/validate_ldtk_godot.py` | 原生验证器 | PASS | 268 | Assets verified: 8 room shaders, 38 WAVs, 41 PNGs · LDtk 1.5.3 verified: 7 rooms, 52 entities — /Users/zongyi/Workspace/鲸鱼体内探索/05_工程化CI与规范/工程化CI与团队开发规范/.ci-g_so474i/repo/01_正式开发/Godot4_LDtk实时热重载无字主工程/assets/levels/whale_requiem.ldtk · Tiled verified: 60 rooms, 10 tilesets — /Users/zongyi/Workspace/鲸鱼体内探索/05_工程化CI与规范/工程化CI与团队开发规范/.ci-g_so474i/repo/01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/test_render_formal_overview.py` | 原生验证器 | PASS | 147 | Ran 1 test in 0.094s |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/test_validate_room_design.py` | 原生验证器 | PASS | 91 | Ran 15 tests in 0.021s |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_room_design.py` | 正式关卡设计（错误阻断，警告提示） | PASS | 926 | 11 间房有设计警告 · [WARN] A1_06  183/576 格，开放 31.77% · [WARN] A2_21  275/576 格，开放 47.74% · [WARN] A2_22  192/576 格，开放 33.33% · [WARN] A2_23  306/576 格，开放 53.12% · [WARN] A2_25  312/576 格，开放 54.17% · [WARN] A2_26  250/576 格，开放 43.40% · [WARN] A2_91  312/576 格，开放 54.17% · [WARN] A2_92  296/576 格，开放 51.39% · [WARN] A2_93  229/576 格，开放 39.76% · [WARN] A2_94  253/576 格，开放 43.92% · [WARN] A2_95  210/576 格，开放 36.46% |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_tiled_preview.py` | 原生验证器 | SKIP | 0 | Tiled 预览需要 --with-godot |
| `01_正式开发/Tiled_鲸魂曲大世界关卡工程/validate_tiled_world.py` | 原生验证器 | PASS | 1569 | Tiled verified: 60 rooms, 10 tilesets — /Users/zongyi/Workspace/鲸鱼体内探索/05_工程化CI与规范/工程化CI与团队开发规范/.ci-g_so474i/repo/01_正式开发/Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world · Tiled verified: 14 rooms, 8 tilesets — /Users/zongyi/Workspace/鲸鱼体内探索/05_工程化CI与规范/工程化CI与团队开发规范/.ci-g_so474i/repo/01_正式开发/Tiled_鲸魂曲大世界关卡工程/示例/01_14房精选示范大世界/14房精选示范大世界.world · 298 个生成文件经两次独立重建，逐字节一致。 |
| `01_正式开发/团队多人协作工具箱/test_doctor_all.py` | 原生验证器 | PASS | 128 | Ran 8 tests in 0.053s |
| `01_正式开发/团队多人协作工具箱/test_summarize_playtest.py` | 原生验证器 | PASS | 118 | Ran 9 tests in 0.074s |
| `01_正式开发/团队多人协作工具箱/test_team_sync.py` | 原生验证器 | PASS | 15197 | Ran 13 tests in 15.154s |
| `02_权威美术与音频资产/Godot4_像素着色器与氛围特效库/validate_shaders.py` | 原生验证器 | PASS | 589 | STATIC_SHADERS_PASS   8 shaders   ／   40 resource paths   ／   28 PNG assets |
| `02_权威美术与音频资产/NPC与Boss精灵动画帧包/validate_npc_boss_pack.py` | 原生验证器 | PASS | 74 | PASS  7 PNG signatures / CRC / decoding, integer grids, padding and alpha palettes · PASS  6 atlases, 27 tracks, 104 frame slices, distinct action poses and 4 body oscillations · PASS  original PCM roar + single cue, reveal endpoints, native scene and 3x nearest copy |
| `02_权威美术与音频资产/test_import_art_asset.py` | 原生验证器 | PASS | 3514 | Ran 11 tests in 3.459s |
| `02_权威美术与音频资产/test_verify_art_delivery.py` | 原生验证器 | PASS | 1649 | Ran 11 tests in 1.597s |
| `02_权威美术与音频资产/场景瓦片与视差背景包/validate_tiles_pack.py` | 原生静态检查 | PASS | 93 | 30 张 PNG 全部通过签名、完整解码、RGBA、尺寸和透明底检查。 · 装饰图集的 29 个切片均按 16 px 网格对齐，互不重叠，覆盖全部可见像素。 · 场景外部依赖均存在，六幕最近邻和重复间距正确。抽查 69 个瞳孔偏移位置，均未越出眼窝。 |
| `02_权威美术与音频资产/特效粒子与UI像素资产包/validate_vfx_ui_pack.py` | 原生验证器 | PASS | 201 | PASS  8 RGBA PNGs, alpha, native palettes, geometry and 3x preview · PASS  12 animations / 68 distinct drawings within their strips, 68 atlas references, timing and loops · PASS  15 generated files match manifest and in-memory rebuild byte for byte |
| `02_权威美术与音频资产/美术精灵动画帧包/validate_sheets.py` | 原生验证器 | PASS | 70 | PASS  hippo_base_sheet          192×192  6 actions  24 frames · PASS  hippo_puffer_sheet        192×144  3 actions  9 frames · PASS  5 PNGs, 4 JSONs, 14 actions, 52 unique action frames checked against overview |
| `02_权威美术与音频资产/音频与原声带包/build_audio.py` | 原生验证器 | PASS | 1950 | PASS  6 music loops + 32 one-shots = 38 WAV |
| `03_宣发与出海交付/Steam商店实机截图包/validate_screenshots.py` | PNG 哈希、6 倍像素、HUD 与接触表 | PASS | 208 | 21/21 decoded RGB8 PNGs with verified SHA-256; 20/20 exact 6 x 6 grids. · 10/10 pixel-identical playfields outside HUD; 70/70 atlas icons; 10/10 contact thumbnails. · Public 01-08; spoiler metadata confirmed on both 09-10 pairs and the review contact sheet. |
| `03_宣发与出海交付/原声带数字专辑包/validate_ost_album.py` | 双格式解码、母带哈希与响度 | PASS | 7460 | PASS  14 files  726.001s  56,726,887 bytes |
| `03_宣发与出海交付/叙事壁画与宣发资产包/validate_murals_store.py` | 原生验证器 | PASS | 205 | PASS  1280×720  8-bit RGB    747,913 B  σ=41.3  murals/mural_01_swallowed_harmony.png · PASS  1280×720  8-bit RGB    740,206 B  σ=40.7  murals/mural_02_shrimp_sacrifice.png · 12/12 expected PNGs passed; 12 PNGs found; 0 error(s). |
| `03_宣发与出海交付/多语种出海本地化包/validate_localization.py` | 原生验证器 | PASS | 63 | Godot 141 keys (134 source, 31 slice); Web 416 keys (253 source phrases, 22 additional keys); 51 room titles. All 8 locales agree with source coverage. |
| `03_宣发与出海交付/官网与宣发展示页/test_showcase.mjs` | 资源、脚本与引用静态校验 | PASS | 143 | PASS static · 133 images, 39 Opus originals and byte-identical file adapters, 51 rooms, references and scripts |
| `03_宣发与出海交付/宣传片与实机GIF素材包/validate_media_pack.py` | MP4/GIF/接触表静态结构 | PASS | 62 | MP4 faststart 14917976 B · 6 GIF / 330 frames · 1920×1080 PNG |
| `03_宣发与出海交付/立项宣讲与世界观设定集/validate_decks.py` | 双语 PDF 内容、嵌入 ZIP 与 24 页渲染 | PASS | 6345 | PASS EN ／ 12 pages ／ 960 × 540 pt ／ 6,135,899 bytes ／ 3 embedded Unicode subsets ／ keywords, bounds, bookmarks, 51-room ZIP (3,881,257 bytes), 12 renders · PASS ZH ／ 12 pages ／ 960 × 540 pt ／ 8,597,165 bytes ／ 5 embedded Unicode subsets ／ keywords, bounds, bookmarks, 51-room ZIP (3,881,257 bytes), 12 renders · PASS matching demo SHA-256 443e9da310c3a7f411fa491dff1c52d5528ca1251773cd5c9cdc1b8c39c6f54f |
| `04_策划文档与会议纪要/完整关卡策划蓝图/03_房间连通与数值标尺自动校验.py` | 原生验证器 | PASS | 56 | PASS 七问 30/30（210/210），00、01 与 JSON 逐字一致 · PASS BFS 30/30 + SEA，84 个可达状态；四级能力与破脑/断后/终锚/破齿阻断测试通过 · PASS 38/38 个不同音频 ID 实际绑定，类型、路径与触发点齐全 |

## 历史快照观察项

| 验证器 | 覆盖范围 | 结果 | ms | 指标 / 诊断 |
|---|---|---|---:|---|
| `03_宣发与出海交付/出海宣发与Playtest套件/validate_launch_kit.py` | 原生验证器 | FAIL | 2370 | PASS official Draft 7 + session semantics · 707 events / 5 end-to-end sessions · two reports reproduced · negative fixtures · observer round trip · PASS executable modes · dry runs · offline fixture export / rollback / integrity · no live upload · Validation failed: ['/opt/homebrew/opt/python@3.14/bin/python3.14', '-B', '/Users/zongyi/Workspace/鲸鱼体内探索/05_工程化CI与规范/工程化CI与团队开发规范/.ci-g_so474i/tmpdir/whale-launch-gkyji7yb/Godot4_鲸魂曲原型工程/validate_project.py']: exit 1 · Validation failed: Shader copy d |
| `03_宣发与出海交付/手柄无障碍与成就套件/validate_a11y_kit.py` | 原生验证器 | FAIL | 279 | ValueError: Audit metrics/provenance mismatch |
| `99_历史归档与废弃原型/Godot4_30房全图灰盒工程/validate_30_world.py` | 原生验证器 | PASS | 271 | STATIC_30_WORLD_PASS ／ 30 rooms + SEA ／ 57 directed exits ／ 13520 native cells ／ 445 resource references ／ 38 audio clips ／ 9 oranges / 3 paired altars · STATIC_30_RICH_PASS ／ 90 parallax layers / 5 tracking eyes / R26 mirror / 3 holdouts ／ 2 clean rebuilds match shipped bytes ／ SHA-256 825aca29b4bed401edd83ab4ab0e65c3db89cf2032ed99864117abbacbf79c18 |
| `99_历史归档与废弃原型/Godot4_手感调参实验室/validate_tuning_lab.py` | 原生验证器 | PASS | 82 | STATIC_TUNING_LAB_PASS  refs=40  PNG=10  WAV=38  JSON=5  controls=16  presets=3 |
| `99_历史归档与废弃原型/Godot4_鲸魂曲原型工程/validate_project.py` | 原生验证器 | FAIL | 127 | Validation failed: Expected eight shader sources and eight copies |
| `99_历史归档与废弃原型/LDtk_鲸魂曲大世界关卡工程/validate_ldtk_world.py` | 原生验证器 | FAIL | 79 | LDTK_WORLD_FAIL whale_requiem/R10.ldtkl: unexpected {'__header__'} |
| `99_历史归档与废弃原型/技术验证_Godot与数值标定/simulate_physics.py` | 原生验证器 | PASS | 723 | PASS  60 Hz 弹道、8 向、硬面射线、虾脉冲、沉底跳、慢落与水面深度标尺。 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/check_project.py` | 原生验证器 | PASS | 74 | OK: 51 rooms, connected edge links and exits, valid terrain, synced physics, atlas and 23 PNG slots |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/replay_requiem.mjs` | 原生验证器 | PASS | 359 | Ending reached with input only: 20063 physics frames, 1032 instrument inputs, 45 rooms. { falls: 0, hits: 0, resets: 0, deaths: 0, shots: 37 } |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_atlas_widget.mjs` | 原生验证器 | PASS | 91 | tests 2, pass 2, fail 0, skipped 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_github_sync.mjs` | 原生验证器 | PASS | 234 | tests 13, pass 13, fail 0, skipped 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_play_physics.mjs` | 原生验证器 | PASS | 646 | tests 26, pass 26, fail 0, skipped 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_requiem_browser.mjs` | 仅浏览器用例语法（交互见 full） | PASS | 26 | 退出码 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_requiem_media.mjs` | 原生验证器 | PASS | 87 | tests 8, pass 8, fail 0, skipped 0 |
| `99_历史归档与废弃原型/鲸体关卡工坊/tools/test_self_update.mjs` | 原生验证器 | PASS | 193 | tests 2, pass 2, fail 0, skipped 0 |
