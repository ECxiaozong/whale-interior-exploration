# 鲸魂曲 · 工程化 CI 与团队开发规范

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
| 检查引擎导入与运行 | `python3 ci_verify_all.py --full --with-godot "$GODOT_BIN"` | 七个支持引擎的模块追加原生探针，也可与 fast 组合 |
| 留存一次结果 | `python3 ci_verify_all.py --fast --json-out runs/pr-review.json` | 更新默认报告，另存本目录下的指定副本 |
| 检查工作树素材 | `python3 team_asset_linter.py ../美术精灵动画帧包/hippo_base_sheet.png` | 文件、目录均可，可同时传多个路径 |
| 检查待提交内容 | `python3 team_asset_linter.py --staged` | 校验 Git 索引中的实际字节，支持部分暂存、改名、空格和中文路径 |
| 预览 / 安装本机钩子 | `./install_git_hooks.sh` 或 `./install_git_hooks.sh --dry-run` / `./install_git_hooks.sh --apply` | 预览显示目标及脚本。安装后每次提交自动执行暂存区检查 |
| 接入 GitHub Actions | `mkdir -p ../.github/workflows && cp -i github_actions_ci_template.yml ../.github/workflows/ci.yml` | 在目标仓库启用矩阵流水线 |
| 查岗位交付步骤 | [四角色开发与协作实操手册](团队四角色开发与协作实操手册.md) | 改房、出图、混音、引擎接线与交接示例 |

## 运行环境

- 基础环境为 macOS 或 Linux、Python 3.9+、Node 22.12+ 或 24、Git 和 Bash。全量巡检依赖 Pillow、NumPy、SciPy；VFX 会重编码 PNG 并逐字节比较，需匹配作者所用的 Pillow 12.3.0、FreeType 2.14.3 与 zlib-ng 后端。新环境可用 Python 3.12/3.13 建立虚拟环境后执行 `python -m pip install 'Pillow==12.3.0' numpy scipy`。
- 当前解释器优先。macOS 上若其缺少科学计算依赖，音频与无障碍验证器可复用已有的 `/usr/bin/python3` 环境。指定 `WHALE_CI_PYTHON` 可固定所有 Python 子验证器。每项的 `runtime` 记录实际使用的命令。本机单独执行音频校验或色觉取样时可用 `/usr/bin/python3`。
- `--full` 需要 PATH 中的 FFmpeg、ffprobe 及安装好 Chromium 的 Playwright。可在本地工具环境中运行 `npm install playwright@1.62.1` 和 `npx playwright install chromium`，将 `PLAYWRIGHT_MODULE` 设为该环境的 `node_modules/playwright/index.mjs` 绝对路径。有独立浏览器时可设 `CHROMIUM_EXECUTABLE`。CI 也识别仓库、工坊及本机 Codex 运行时已有的 Playwright。
- 无障碍包在发现 `glslc` 时还会编译两个 shader 阶段；缺少编译器时原验证器在日志中注明。Godot 运行时单独由 `--with-godot` 启用。显式要求实机后，启动中止或上游跳过引擎探针都会让门禁失败。

## 两档验收如何计数

`ci_verify_all.py` 在本目录的临时子目录复制工作树，保留跨包相对路径与 Git 尚未跟踪的模块。副本排除本工具目录、Git 元数据、Godot 导入缓存和依赖缓存。验证器在副本中执行，可写的临时目录、用户数据目录也指向本目录；结束后清理副本。仓库内正在开发的新套件按复制时已落盘的内容验收。

| 检查面 | fast | full 追加的工作 |
|---|---|---|
| 素材、蓝图、调参、三个 Godot 工程 | 原生结构、引用、数值、哈希及验证器自带的重建检查；音频直接运行 `build_audio.py --verify` | NPC 图集独立重建并比对字节 |
| 宣传片和六段 GIF | 复用原验证器检查 MP4 faststart、GIF 清单 / 帧数 / 无限循环头、接触表 PNG | 原生 `validate_media_pack.py` 解码音视频、检查 1,800 帧时钟、顿帧、留白、真峰值和接触表对应帧 |
| 官网与工坊 | 官网 `--static`，工坊物理、图集、媒体、GitHub 同步、热更新、基础通关回放；浏览器专用脚本做语法检查 | 实际启动 Chromium 验证桌面和移动布局、媒体与交互，工坊回放改为全收集 |
| 瓦片与手柄无障碍 | 复用瓦片脚本的 `static_checks`，实跑已落盘的 `validate_a11y_kit.py` | 两档均可叠加显式引擎探针 |

扫描会发现可直接执行的 `validate_*.py`、`check_*.py`、`*自动校验.py` 和 `test_*.mjs`。命名特殊或需要参数的入口登记在 `BASELINE` 和 `invocation()` 中。新增的必检入口也应登记，以便删除验证器时能捕获回归。已登记文件缺失计 FAIL；可选手柄套件整个目录缺席计 SKIP，目录存在而缺验证器计 FAIL。

每个验证器占一行，按顶层目录归为模块。任一子项 FAIL 即模块 FAIL；耗时为子项耗时之和，全程耗时另计复制与清理。退出码 0 表示本档要求的检查均通过或仅有允许的缺席项，1 表示门禁失败，参数错误为 2。两份默认报告对应最近一次运行；比较多次结果请用 `--json-out` 留档。

## 素材检查与提交

`team_asset_linter.py` 默认检查 16 px 网格及 PNG 透明度。支持 320×180 画面的整数倍、已有键帽 / 九宫格 / 眼窝尺寸、商店图的命名尺寸与鲸魂的固定透明色阶。显式传 `--grid N` 可按指定正整数网格验一批图。特殊规格要进入常规提交流程，应将经评审的窄范围规则写入检查器，并保留资产包自身的精确尺寸检查。

音频按 **44,100 Hz** 检查，WAV 直接读头，其他支持的音频容器用 ffprobe。已发行的网页 Opus 可能以 48 kHz 解码，修改这类派生文件时，素材检查会报出实际采样率；母版和网页播放分别有音频包与工坊媒体验证器覆盖。JSON 使用严格语法解析；系统文件、临时后缀、缓存目录及单文件超过 50 MiB 都会报出。静态色觉取样方法及 3:1 工作阈值见美术岗位页。

安装器尊重已有钩子和 `core.hooksPath`。重复安装相同钩子可直接成功；若已有自定义钩子，预览会给出可合并的调用。脚本使用 Git 公共目录定位目标，兼容 linked worktree。

## 流水线与本机验收

[GitHub Actions 模板](github_actions_ci_template.yml) 在 push、PR 和手动触发时运行 Python 3.12/3.13 × Node 22/24 的四个组合。其中一个运行 full，其余三个运行 fast。PR 另检本次改动的素材。每个组合独立上传 Markdown、JSON 报告，权限为仓库内容只读。

本机实跑中，fast、full 各通过 **17 个模块、24 个验证项**。full 验证了 60 秒宣传片、六段 GIF、官网双视口，以及工坊 51 房、零死亡的全收集通关。单独叠加 Godot 4.4.1 时，当前 macOS 沙箱启动引擎收到 SIGABRT，7 个引擎模块被判 FAIL。实机验收需在能启动该编辑器的主机会话中完成。
