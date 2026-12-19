# 鲸魂曲 · Whale Requiem 海外宣发与盲测套件

## 当前五幕版

打包入口使用[正式工程](../../01_正式开发/Godot4_LDtk实时热重载无字主工程/project.godot)。在本目录执行 `python3 -B validate_launch_kit.py --five-act` 核验正式工程与暂存地图，再按[发布清单](05_Release_Export_Checklist_and_Itch_Manifest.md)运行 `./itch_butler_release.sh --build five-rc4`，每次选未用过的版本号。构建会从三个成品逐间加载房间，检查标题、开发快捷键与地图跳转。构建不会上传。

内部测试使用 `./itch_butler_release.sh --build-qa qa-08`。输出在 `releases/qa/`，与正式版本分开，不生成上传清单。进入房间按 Tab 分幕选房、切换全技能、无敌、房号浮标或全图跳转。测试包默认开启这四项，临时技能不会写进祭坛存档。按 M 打开地图，滚轮缩放，右键拖动，0 或 Home 定位当前屏，开启全图跳转时左键选房。盲测和上架沿用 `--build`。

首次从 A5_21 右下方通过三烛闸门后进入无字尾声，自动回标题。带金冠的槽可以从上次祭坛继续。开启本地试玩记录时，通关事件为 `campaign_complete`，用[正式工程复盘工具](../../01_正式开发/团队多人协作工具箱/summarize_playtest.py)统计。

## 历史演示与宣发材料

下方旧版房间编号、表单和样例报告沿用原演示。未传 `--five-act` 的验证器仍检查归档原型。


要发给英文媒体，取 [Press Selection ZIP](Whale_Requiem_Press_Selection.zip)。里面是可独立打开的英文介绍、5 张商店与社交头图、首幕壁画、透明字标和图片说明。给评委的镜像解析在内部 Press Kit 下半部。寄出前在邮件或表单补齐团队署名、授权口径、联系邮箱和实际下载地址。

要做第一场真机盲测，准备一台运行游戏的电脑和一台记录机。从下表第 3 项开始。**Godot 六房演示、WhaleForge 51 房战役、30 房设计蓝图分别使用 G01–G06、英文房间 slug、R01–R30。** 打包后的 Godot HTML5 仍选 godot6。 [Godot 入口](../Godot4_鲸魂曲原型工程/project.godot) · [工坊入口](../鲸体关卡工坊/index.html) · [房间蓝图](../完整关卡策划蓝图/rooms_blueprint.json)

| # | 交付物 | 直接用途 |
| --- | --- | --- |
| 1 | [English Press Kit](01_English_PressKit_IGF_IndieCade_Steam.md) · [对外素材 ZIP](Whale_Requiem_Press_Selection.zip) | 对应栏位粘贴 30 / 100 / 300 词介绍。评委另取艺术阐述、创新点和试玩路线。资产表直达 38 个声音母带和整组壁画、头图。 |
| 2 | [60 秒首曝分镜与 Cue Sheet](02_60s_Trailer_Shotlist_and_Audio_CueSheet.md) | 60 fps 剪辑单、6 个可直选场景、6 首配乐、逐镜动作与音效、38 秒静音和双平台结尾板。 |
| 3 | [双语执行手册](03_Blind_Playtest_Protocol_and_Telemetry_Schema.md) · [独立材质卡](participant_sheet.html?order=0) · [离场问卷](participant_sheet.html?survey=1&order=0) · [观察台](observe_playtest.py) · [JSON Schema](playtest_telemetry_schema.json) | 15 分钟连续盲测或单房定点，各自独立分组。材质卡内嵌 Godot 图集，问卷可本地保存，独立观察台可采两种引擎。 |
| 4 | [Python 分析器](04_Playtest_Log_and_30Room_Pacing_Analyzer.py) · [30 房审计](pacing_audit_report.md) · [5 人仿真 JSONL](sample_blind_playtest.jsonl) · [样本诊断](sample_playtest_diagnosis.md) | 查设计难度、密度、补给间隔及情绪曲线，或按构建和平台诊断真实日志。 |
| 5 | [跨平台发版与 25 项自检](05_Release_Export_Checklist_and_Itch_Manifest.md) · [Godot 导出预设](export_presets.cfg) · [butler 脚本](itch_butler_release.sh) | 默认完全离线干跑，正式构建使用工程暂存副本。三端产物确认后才使用带账号参数的上传命令。 |
| 6 | [整包验证器](validate_launch_kit.py) · [共享遥测读写与校验逻辑](telemetry_io.py) | 校验全部本地文件链接、资产指纹与规格、Schema、报告可复现性、观察台、导出预设和干跑。 |

## 从命令行复跑

在本套件目录运行，Python 3.9+。蓝图审计仅需标准库。遥测与完整验收使用 Python jsonschema 4.x，或本机 Node.js 可加载的 Ajv（Draft 7）。此 Mac 可直接运行。新机器可在本目录用虚拟环境安装 `python -m pip install 'jsonschema>=4,<5'`。发布脚本需要 Bash，完整构建还需 rsync、Godot 4.4.1 和匹配的导出模板。

```sh
python3 validate_launch_kit.py
python3 04_Playtest_Log_and_30Room_Pacing_Analyzer.py
python3 04_Playtest_Log_and_30Room_Pacing_Analyzer.py --analyze-telemetry sample_blind_playtest.jsonl
./itch_butler_release.sh --dry-run
```

修改公开文案或母图后，运行 `python3 validate_launch_kit.py --pack-press` 更新媒体 ZIP。常规验证在套件内建临时目录重新生成报告，与已交付文件逐字节比对后清理。它检查仓库本地链接与 Godot 静态资源；联网门户、真人游玩、正式签名、导出和上传另在发布表里签收。

## 从第一场真人测试开始

```sh
python3 observe_playtest.py godot6 macos rc1 occasional --route continuous --language en
```

rc1 换成候选包标识。Windows 桌面换 windows，Godot 浏览器包换 html5；独立工坊用 forge51 html5。参与者同意后按回车开表。离开当前房后输入 end timebox，或走到海岸后输入 end coast。控制台打印日志路径；真实日志默认生成独立的 playtest_diagnosis.md，也可以用 --output 命名。合并场次时按完整行拼接，保留每个 SID 的内部顺序。题卡从浏览器打开即可，答卷 JSON 与动作 JSONL 单独保存。

## 怎样读这次实跑

- 30 房首访顺序中，最后一次补给机会在 R19 后要到 R27 才出现，中间连续 7 房为空。R10、R29 的负荷高点都包含可选路线。要判断真人难度，回看各路线的入段血量与独立成功率。 [逐房审计](pacing_audit_report.md)
- 样本用 5 个英文界面、不同熟练度的虚构玩家，从工坊 daybreak 走到 outlight，包含回访、求助和未解离房。镜桥独立 4/5，中位 40.5 秒；重锚独立 3/5，中位 48 秒。三个未设置观察机会的规则（K3、K4、K11）保留空分母。 [仿真诊断](sample_playtest_diagnosis.md)
- 对外提交还需要团队真实署名和链接、按分镜录制的成片，以及已签收的平台构建和真机证据。各节展的可投场次与必填素材以当期入口为准。 [IGF](https://igf.com/submission-info/) · [IndieCade](https://www.indiecade.com/submissions/) · [Next Fest](https://partner.steamgames.com/doc/marketing/upcoming_events/nextfest)
