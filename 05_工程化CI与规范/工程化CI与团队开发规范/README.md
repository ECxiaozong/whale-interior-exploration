# 鲸魂曲 · 工程化 CI 与团队开发规范

[全库资产总目录与晨起收菜总报告](00_鲸魂曲_全库资产总目录与晨起收菜总报告.md) 收录试玩入口、逐目录文件数与磁盘占用、验收范围和五分钟体验路线。

从仓库任意位置都可以按脚本路径启动巡检。最常用的入口是在本目录运行：

```sh
python3 ci_verify_all.py --fast
```

看 [CI 健康报告](CI_HEALTH_REPORT.md) 确认通过的模块与覆盖范围。追查单项失败时看 [JSON 报告](ci_report.json) 的 `checks[].output`，里面保留了验证器原始输出、退出码与毫秒耗时。

## 命令速查

以下命令均在本目录执行。Godot 示例中的 `GODOT_BIN` 指向 4.4.1 编辑器可执行文件；macOS 可设为 `"$HOME/Applications/Godot-4.4.1.app/Contents/MacOS/Godot"`。

| 时机 | 命令 | 产出 |
|---|---|---|
| 日常改动、提 PR | `python3 ci_verify_all.py --fast` | 全模块静态与离线回归，两份健康报告 |
| 新房设计验收 | `python3 ci_verify_all.py --strict` | 房间设计警告也计为门禁失败 |
| 媒体、浏览器或发布前验收 | `python3 ci_verify_all.py --full` | 加入完整解码、浏览器交互、NPC 重建、51 房全收集回放 |
| 检查引擎导入与运行 | `python3 ci_verify_all.py --full --with-godot "$GODOT_BIN"` | 向支持的模块追加引擎探针，含已就绪的着色器库，也可与 fast 组合 |
| 留存一次结果 | `python3 ci_verify_all.py --fast --json-out runs/pr-review.json` | 更新默认报告，另存本目录下的指定副本 |
| 检查工作树素材 | `python3 team_asset_linter.py ../美术精灵动画帧包/hippo_base_sheet.png` | 文件、目录均可，可同时传多个路径 |
| 检查待提交内容 | `python3 team_asset_linter.py --staged` | 校验 Git 索引中的实际字节，支持部分暂存、改名、空格和中文路径 |
| 预览 / 安装本机钩子 | `./install_git_hooks.sh` 或 `./install_git_hooks.sh --dry-run` / `./install_git_hooks.sh --apply` | 预览显示目标及脚本。安装后每次提交自动执行暂存区检查 |
| 接入 GitHub Actions | `mkdir -p ../.github/workflows && cp -i github_actions_ci_template.yml ../.github/workflows/ci.yml` | 在目标仓库启用矩阵流水线 |
| 查岗位交付步骤 | [四角色开发与协作实操手册](团队四角色开发与协作实操手册.md) | 改房、出图、混音、引擎接线与交接示例 |

## 单一真源资产同步

在本目录执行以下命令。同步器只依赖 Python 3.9+ 标准库，适用于 macOS / Linux。默认和 `--check` 都只读；有差异时表格列出上下游路径和两侧 SHA-256，退出码为 1。全部一致时输出 `SSOT_SYNC_PASS`，退出码为 0。

```sh
./sync_assets_to_builds.py --check
./sync_assets_to_builds.py --apply --target godot --dry-run
./sync_assets_to_builds.py --apply --target godot
python3 -B test_sync_tool.py
```

`--target` 接受 `godot`（正式工程的 `assets/`）、`website`（官网）或相应的仓库相对路径。默认检查两个目标。

正式工程登记 38 个 WAV、音频清单、八个房间着色器与部分图集。分发时一并更新 `assets/source_sha256.json` 中登记资产的哈希。官网登记发布用素材，包括 GIF、Steam 截图和六幕视差图。官网瓦片图集是发布快照，由官网校验器检查。完整映射见 [asset_sync_map.json](asset_sync_map.json)。

`--apply` 先核对真源，在目标目录准备文件并复核 SHA-256，再逐文件原子替换。发布途中遇到替换错误会尝试回滚。机器中断后可重跑同一命令并运行 `--check`。历史归档只供参考，原型、灰盒、工坊与手感实验室的副本均已冻结。

## 运行环境

- 基础环境为 macOS 或 Linux、Python 3.9+、Node 22.12+ 或 24、Git 和 Bash。两档均使用 Pillow、NumPy、SciPy、pypdf、Poppler 命令行工具、FFmpeg 与 ffprobe；VFX 会重编码 PNG 并逐字节比较，需匹配作者所用的 Pillow 12.3.0、FreeType 2.14.3 与 zlib-ng 后端。新环境可用 Python 3.12/3.13 建立虚拟环境后执行 `python -m pip install 'Pillow==12.3.0' numpy scipy pypdf jsonschema`。
- CI 对每类验证器在隔离环境中实际导入所需库，按当前解释器、PATH 的 python3、系统 Python、Codex runtime 以及 Homebrew 路径择优。音频源包需要 NumPy / SciPy，数字专辑与无障碍需要 NumPy / Pillow，双语画册需要 pypdf / Pillow。VFX 和 full 的 NPC 字节重建优先使用与交付物匹配的 Pillow 12.3.0。可用 `WHALE_CI_PYTHON` 固定单个解释器；依赖不可用时对应项报 FAIL 并列出探测路径。JSON 的 `checks[].runtime` 记录实际选择。
- 两档均须能从 PATH 找到 `pdfinfo`、`pdffonts`、`pdftotext`、`pdftoppm`、`ffmpeg` 与 `ffprobe`。遥测协议使用 Python jsonschema 或 Node Ajv。
- `--full` 另需装好 Chromium 的 Playwright。可在本地工具环境中运行 `npm install playwright@1.62.1` 和 `npx playwright install chromium`，将 `PLAYWRIGHT_MODULE` 设为该环境的 `node_modules/playwright/index.mjs` 绝对路径。有独立浏览器时可设 `CHROMIUM_EXECUTABLE`。CI 也识别仓库、工坊及本机 Codex 运行时已有的 Playwright。
- 无障碍包在发现 `glslc` 时还会编译两个 shader 阶段；缺少编译器时原验证器在日志中注明。Godot 运行时单独由 `--with-godot` 启用。显式要求实机后，启动中止或上游跳过引擎探针都会让门禁失败。

## 两档验收如何计数

`ci_verify_all.py` 在本目录的临时子目录复制工作树，保留跨包相对路径与 Git 尚未跟踪的模块。本工具目录仅复制同步 CLI 与映射表。副本排除 Git 元数据、Godot 导入缓存、官网临时浏览器与 .qa 预演目录和依赖缓存。验证器在副本中执行，可写的临时目录、用户数据目录也指向本目录；结束后清理副本。仓库内正在开发的新套件按复制时已落盘的内容验收。

| 检查面 | fast | full 追加的工作 |
|---|---|---|
| 素材、蓝图、调参、三个 Godot 工程 | 原生结构、引用、数值、哈希及验证器自带的重建检查；音频直接运行 `build_audio.py --verify` | NPC 图集独立重建并比对字节 |
| 路演 PDF、数字专辑、Steam 截图 | 两本 PDF 各渲染 12 页并校验内嵌 ZIP；七曲两种格式逐一解码测响度和校验指纹；20 张截图核对 6 倍像素网格、HUD 区域与接触表 | 同一套原生验收 |
| 宣传片和六段 GIF | 复用原验证器检查 MP4 faststart、GIF 清单 / 帧数 / 无限循环头、接触表 PNG | 原生 `validate_media_pack.py` 解码音视频、检查 1,800 帧时钟、顿帧、留白、真峰值和接触表对应帧 |
| 官网与工坊 | 官网 `--static`，工坊物理、图集、媒体、GitHub 同步、热更新、基础通关回放；浏览器专用脚本做语法检查 | 实际启动 Chromium 验证桌面和移动布局、媒体与交互，工坊回放改为全收集 |
| 瓦片与手柄无障碍 | 瓦片原生静态检查，手柄无障碍为历史快照观察项 | 两档均可叠加显式引擎探针 |

扫描会发现可直接执行的 `validate_*.py`、`check_*.py`、`*自动校验.py` 和 `test_*.mjs`。命名特殊或需要参数的入口登记在 `BASELINE` 和 `invocation()` 中。新增的必检入口也应登记，以便删除验证器时能捕获回归。两档均首先在原始快照中运行同步器的 `--check`。着色器验证器尚未落盘时单列 SKIP；入口出现后自动运行，依赖缺失、检查失败或缺少成功标记均计 FAIL。其他已登记必检入口缺失同样计 FAIL。

门禁验证器按顶层目录归组。默认房间设计检查只有硬错误阻断，完整设计警告保留在 JSON 日志里。Tiled 预览需要 `--with-godot`，未启用时显示 SKIP。

`99_历史归档与废弃原型/` 的验证器以及宣发 Playtest、手柄无障碍套件属于历史快照观察项。报告保留其原始结果和退出码，`--no-frozen` 可跳过整组观察项。CI 退出码取决于门禁项，0 表示门禁通过，1 表示门禁失败，2 表示参数错误。默认报告对应最近一次运行，可用 `--json-out` 留档。

正式 Godot 验证器仍会优先读取原型音频副本。CI 在正式门禁的临时副本中省去那份旧音频，使验证器使用权威源包。历史观察开始前，CI 将冻结音频原样复制进临时副本。

## 素材检查与提交

`team_asset_linter.py` 默认检查 16 px 网格及 PNG 透明度。支持 320×180 画面的整数倍、已有键帽 / 九宫格 / 眼窝尺寸、商店图的命名尺寸与鲸魂的固定透明色阶。显式传 `--grid N` 可按指定正整数网格验一批图。特殊规格要进入常规提交流程，应将经评审的窄范围规则写入检查器，并保留资产包自身的精确尺寸检查。

音频按 **44,100 Hz** 检查，WAV 直接读头，其他支持的音频容器用 ffprobe。已发行的网页 Opus 可能以 48 kHz 解码，修改这类派生文件时，素材检查会报出实际采样率；母版和网页播放分别有音频包与工坊媒体验证器覆盖。JSON 使用严格语法解析；系统文件、临时后缀、缓存目录及单文件超过 50 MiB 都会报出。静态色觉取样方法及 3:1 工作阈值见美术岗位页。

安装器尊重已有钩子和 `core.hooksPath`。重复安装相同钩子可直接成功；若已有自定义钩子，预览会给出可合并的调用。脚本使用 Git 公共目录定位目标，兼容 linked worktree。

## 流水线与本机验收

[GitHub Actions 模板](github_actions_ci_template.yml) 在 push、PR 和手动触发时运行 Python 3.12/3.13 × Node 22/24 的四个组合。其中一个运行 full，其余三个运行 fast。PR 另检本次改动的素材。每个组合独立上传 Markdown、JSON 报告，权限为仓库内容只读。

实际门禁范围及历史观察结果以 [CI 健康报告](CI_HEALTH_REPORT.md) 为准。

`--with-godot` 向主角图集、瓦片、NPC/Boss、VFX/UI、无障碍、着色器库及三个 Godot 工程的入口传入同一可执行文件。主角图集的原验证器只检查 PNG / JSON，CI 另在其副本内导入四份 SpriteFrames，并逐帧对照 JSON 裁切矩形。六幕金版须输出 `STATIC_GOLD_EDITION_PASS`，指定引擎后还须输出 `GODOT_GOLD_EDITION_PASS`。启动失败或跳过已请求的引擎探针会使对应验证项报 FAIL。
