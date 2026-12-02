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
./sync_assets_to_builds.py --apply --target world30 --dry-run
./sync_assets_to_builds.py --apply --target world30
./sync_assets_to_builds.py --apply
python3 -B test_sync_tool.py
```

`--target` 接受工程目录全名或下表中的别名。发布前运行一次无过滤的检查，可看见仍待分发的其他工程。

| 下游 | 别名 | 已登记副本 |
|---|---|---:|
| 六幕原型 | `prototype` | 100 |
| 30 房灰盒 | `world30` | 75 |
| 手感调参实验室 | `lab` | 51 |
| 鲸体关卡工坊 | `workshop` | 19 |
| 官网与宣发展示页 | `website` | 67 |

映射表按仓库相对路径登记 **133 个真源、312 条源→副本关系**。其中六幕和实验室各有 38 条 WAV 与音频清单，30 房有 32 条 SFX WAV。官网登记 6 张 GIF、20 张 Steam 截图，以及改名为 `1-far.png` 至 `6-near.png` 的 18 张视差图。登记新副本时，将实际发布路径加入对应源的 `copies` 列表并运行检查。改编码、裁切或重写资源路径的派生文件由各包的构建与验证器负责。[完整映射表](asset_sync_map.json)

`--apply` 预检所选真源，在目标所在目录准备文件并复核 SHA-256，再逐文件原子替换；发布中途遇到替换错误会尝试回滚。重复执行会跳过一致的文件。机器意外中断后重新执行同一命令并运行 `--check`。更新 30 房蓝图后还需要在仓库根目录运行 `python3 Godot4_30房全图灰盒工程/tools/compile_30_rooms.py` 重编场景，再跑统一 CI。

### 从手感实验室回流标定

策划在实验室点 **Export JSON**，从成功提示取绝对路径。下面采用 macOS 默认导出位置。先审阅预览列出的字段、旧值、新值及写入路径，再分发。

```sh
tuned="$HOME/Library/Application Support/WhaleRequiemMotionLab/physics_tuned.json"
./sync_assets_to_builds.py --from-tuned "$tuned" --dry-run
./sync_assets_to_builds.py --from-tuned "$tuned"
./sync_assets_to_builds.py --check
python3 ci_verify_all.py --fast
```

回流以主标定的字段结构和实验室 `assets/data/tuning.json` 的滑块范围为准。工具校验完整导出、版本、单位、数值范围和整数帧，过滤 `movement.coyote_s`、`boss.chase_speed`、`boss.accel_curve`、`wind.speed`，将认可值写入主标定和三份工程副本。版本或非滑块字段不匹配时，请用当前基准重新导出。`test_sync_tool.py` 在真实仓库只运行检查，所有修改、缺失和调参回流用例都在本目录的临时副本中完成并自动清理。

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
| 瓦片与手柄无障碍 | 复用瓦片脚本的 `static_checks`，实跑已落盘的 `validate_a11y_kit.py` | 两档均可叠加显式引擎探针 |

扫描会发现可直接执行的 `validate_*.py`、`check_*.py`、`*自动校验.py` 和 `test_*.mjs`。命名特殊或需要参数的入口登记在 `BASELINE` 和 `invocation()` 中。新增的必检入口也应登记，以便删除验证器时能捕获回归。两档均首先在原始快照中运行同步器的 `--check`。着色器验证器尚未落盘时单列 SKIP；入口出现后自动运行，依赖缺失、检查失败或缺少成功标记均计 FAIL。其他已登记必检入口缺失同样计 FAIL。

每个验证器占一行，按顶层目录归为模块。任一子项 FAIL 即模块 FAIL；耗时为子项耗时之和，全程耗时另计复制与清理。退出码 0 表示本档要求的检查均通过或仅有允许的缺席项，1 表示门禁失败，参数错误为 2。两份默认报告对应最近一次运行；比较多次结果请用 `--json-out` 留档。

## 素材检查与提交

`team_asset_linter.py` 默认检查 16 px 网格及 PNG 透明度。支持 320×180 画面的整数倍、已有键帽 / 九宫格 / 眼窝尺寸、商店图的命名尺寸与鲸魂的固定透明色阶。显式传 `--grid N` 可按指定正整数网格验一批图。特殊规格要进入常规提交流程，应将经评审的窄范围规则写入检查器，并保留资产包自身的精确尺寸检查。

音频按 **44,100 Hz** 检查，WAV 直接读头，其他支持的音频容器用 ffprobe。已发行的网页 Opus 可能以 48 kHz 解码，修改这类派生文件时，素材检查会报出实际采样率；母版和网页播放分别有音频包与工坊媒体验证器覆盖。JSON 使用严格语法解析；系统文件、临时后缀、缓存目录及单文件超过 50 MiB 都会报出。静态色觉取样方法及 3:1 工作阈值见美术岗位页。

安装器尊重已有钩子和 `core.hooksPath`。重复安装相同钩子可直接成功；若已有自定义钩子，预览会给出可合并的调用。脚本使用 Git 公共目录定位目标，兼容 linked worktree。

## 流水线与本机验收

[GitHub Actions 模板](github_actions_ci_template.yml) 在 push、PR 和手动触发时运行 Python 3.12/3.13 × Node 22/24 的四个组合。其中一个运行 full，其余三个运行 fast。PR 另检本次改动的素材。每个组合独立上传 Markdown、JSON 报告，权限为仓库内容只读。

门禁覆盖 **22 个模块、29 个验证项（含已就绪的着色器库）**。本次实跑按档位与日期记录在[全库总报告](00_鲸魂曲_全库资产总目录与晨起收菜总报告.md)，最新结果见 [CI 健康报告](CI_HEALTH_REPORT.md)。

`--with-godot` 向主角图集、瓦片、NPC/Boss、VFX/UI、无障碍、着色器库及三个 Godot 工程的入口传入同一可执行文件。主角图集的原验证器只检查 PNG / JSON，CI 另在其副本内导入四份 SpriteFrames，并逐帧对照 JSON 裁切矩形。六幕金版须输出 `STATIC_GOLD_EDITION_PASS`，指定引擎后还须输出 `GODOT_GOLD_EDITION_PASS`。启动失败或跳过引擎探针均计 FAIL。
