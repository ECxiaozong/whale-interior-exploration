# 🐋 《鲸魂曲》（Whale Requiem）— 新人零基础上手与团队开发总指南

> 一款纯无字、知识锁驱动的 2D 像素银河恶魔城：小河马深入巨鲸六大器官，借手枪虾 / 河豚 / 章鱼三灵之力探索真相并破海归来。
>
> **🎉 本仓库已公开开源**，全队无需背任何 Git 黑框命令。照着下面 **4 步** 走完，5 分钟就能在自己电脑上**试玩最新实机、用全中文 Tiled 改地图、按保存 0.15 秒游戏内热刷新**！

---

## 第一步：全员装好这 3 个免费软件（一次性 · 5 分钟）

> **所有成员（策划 / 美术 / 音频 / 程序）统一装齐这 3 个免费开源软件**，一路点「下一步」或拖进「应用程序」即可。

| 序号 | 软件名 | 用来干嘛 | Mac 官方直链 | Windows 官方直链 |
| :---: | :--- | :--- | :--- | :--- |
| **1** | **GitHub Desktop** | 点鼠标同步团队文件（**替代敲黑框命令**） | [Apple 芯片 (M1–M4)](https://desktop.github.com/download/darwin-arm64) / [Intel 芯片](https://desktop.github.com/download/darwin) | [Windows 64-bit 安装包](https://desktop.github.com/download/win32) |
| **2** | **Tiled 1.12.2** | **全中文**画地图软件（查看与编辑 4 层立体巨鲸 30 间房） | [macOS 13+ 压缩包](https://github.com/mapeditor/tiled/releases/download/v1.12.2/Tiled-1.12.2_macOS-13%2B.zip) | [Windows 64-bit 安装包 (.msi)](https://github.com/mapeditor/tiled/releases/download/v1.12.2/Tiled-1.12.2_Windows-10%2B_x86_64.msi) |
| **3** | **Godot 4.4.1（标准版）** | 运行试玩游戏（改完地图/换完图实时热刷新） | [macOS 通用标准版](https://github.com/godotengine/godot/releases/download/4.4.1-stable/Godot_v4.4.1-stable_macos.universal.zip) | [Windows 64-bit 标准版](https://github.com/godotengine/godot/releases/download/4.4.1-stable/Godot_v4.4.1-stable_win64.exe.zip) |

- **⚠️ 安装小提醒**：
  - **Godot 务必下载 Standard 标准版**（不要下 `.NET` / C# 版）；
  - **Mac 同学**：解压后把 `GitHub Desktop.app`、`Tiled.app`、`Godot.app` 拖进「应用程序（Applications）」文件夹；首次打开若提示来自未知开发者，右键 →「打开」即可；
  - **Tiled 切中文**：如果首次打开是英文，点顶部菜单 `Edit → Preferences → General → Language` 选 **`简体中文`**，重启即全中文。

---

## 第二步：把仓库拉到自己电脑上（一次性 · 1 分钟）

1. **先接受协作者邀请**（需要上传改动给队友的成员必做）：
   - 登录你的 GitHub 账号后，点这里接受邀请 → **https://github.com/ECxiaozong/whale-interior-exploration/invitations**
2. **用 GitHub Desktop 克隆仓库**：
   - 打开 **GitHub Desktop** → 建议先点 **`Sign in to GitHub.com`** 登录你的账号；
   - 点 **`Clone a repository from the Internet...`**（克隆仓库）→ 切到最右侧 **`URL`** 标签，粘贴本仓库地址：
     ```text
     https://github.com/ECxiaozong/whale-interior-exploration
     ```
   - 选一个**简短的英文路径**保存（避免放桌面或带复杂中文路径导致 Windows 编码问题）：
     - **Mac 建议**：`/Users/你的名字/Workspace/whale-requiem`
     - **Windows 建议**：`D:\whale-requiem`
   - 点蓝色 **`Clone`**，等进度条拉完就大功告成！

---

## 第三步：立刻试玩游戏 & 打开全中文大世界地图！

### 🎮 怎么玩游戏？（Godot 4.4.1）
1. 打开 **Godot 4.4.1**（首次打开项目列表是空白的，正常！）；
2. 点左上角或中间的 **`导入（Import）`** 按钮；
3. 浏览到你刚克隆下来的目录，选中下面这个文件并点 **`导入并编辑`**：
   ```text
   01_正式开发/Godot4_LDtk实时热重载无字主工程/project.godot
   ```
4. 进编辑器后，直接点右上角的 **`▶`（播放按钮）**，或者按快捷键 **`⌘B`（Windows 按 `F5`）**，游戏窗口立刻弹出！
   - **默认操作**：方向键 / `WASD` 移动与瞄准、跳跃、能力键（可在设置中切换鼠标瞄准）、`R` 重置当前房。

### 🗺️ 怎么看 & 改 30 房大鲸鱼地图？（全中文 Tiled 1.12.2）
- **Mac 懒人一键开**：直接双击 `01_正式开发/Tiled_鲸魂曲大世界关卡工程/双击用Tiled打开大世界.command`；
- **Mac / Windows 通用开法**：
  1. 打开 **Tiled 1.12.2**；
  2. 顶部菜单 **`项目 → 打开项目`**，选择 `01_正式开发/Tiled_鲸魂曲大世界关卡工程/whale_requiem.tiled-project`（左侧立刻出现 `rooms` / `templates` / `tilesets` / `assets` 中文目录）；
  3. 顶部菜单 **`世界 → 打开世界`**，选择 `01_正式开发/Tiled_鲸魂曲大世界关卡工程/whale_requiem.world`，再展开左侧 `rooms/01_第一幕_口腔/` 双击 `R01.tmj` —— **整条 4 层立体大鲸鱼 30 间房无缝拼接在你眼前！**
- **🔥 实时热重载魔法**：左边开着 **Tiled** 改砖块/拖机关模板，右边开着 **Godot** 试玩窗口；在 Tiled 里按 **`⌘S`（Windows 按 `Ctrl+S`）**，Godot 窗口 **0.15 秒自动刷新**你刚改的关卡，不用重启游戏！

---

## 第四步：每天干活的 3 步口诀（防撞车 · 零命令行）

1. **开工前（10 秒）— 拉最新**：打开 **GitHub Desktop**，点最上方中间的 **`Fetch origin`**；按钮变成 **`Pull origin`** 时再点一下，拿到队友刚提交的最新进度。
2. **干活时 — 各管各的抽屉，绝不撞车**：
   - **策划 / 关卡**：展开 `01_正式开发/Tiled_鲸魂曲大世界关卡工程/rooms/` 下**自己认领那一幕的子文件夹**（`01_第一幕_口腔/` ~ `06_第六幕_逃亡与海面/`），只改里面的 `Rxx.tmj`（每间房独立文件，多人同时改不同幕 **0 冲突**）；
   - **美术**：往 `02_权威美术与音频资产/` 对应目录覆盖同名透明底 PNG（也可直接把画好的图发飞书群，由程序协助切图入库）；
   - **音频**：往 `02_权威美术与音频资产/音频与原声带包/` 放 WAV / 音效；
   - **程序**：修改 `01_正式开发/Godot4_LDtk实时热重载无字主工程/scripts/`。
3. **收工前（10 秒）— 传给全队**：切回 **GitHub Desktop** → 左侧确认只勾选了自己改的文件 → 左下角 **Summary** 写一句大白话（如 `调整 R02 跳跃间距`）→ 点 **`Commit to main`** → 点上方 **`Push origin`**！

> **🛟 遇到意外 3 条保命指南（别慌）**：
> - **点 Push 提示先 Pull**：刚有队友提交了，先点一下 `Pull origin` 再 `Push origin` 即可自动合并；
> - **不小心改乱想反悔**：在 GitHub Desktop 左侧右键该文件 → **`Discard Changes...`** 立刻还原；
> - **真弹出 Conflict（冲突）**：**千万别瞎点覆盖**，截张图发群里，程序 1 分钟帮你无损处理。

---

## 📂 一眼看懂仓库 6 大抽屉

| 编号抽屉 | 定位 | 平时谁进这里？ | 里面装了什么 |
| :--- | :--- | :--- | :--- |
| **`01_正式开发/`** | **每天唯一干活的主开发目录** | **全员** | 全中文 4 层立体巨鲸地图工程（`Tiled_鲸魂曲大世界关卡工程/`）、640×360 无字热重载主工程（`Godot4_LDtk实时热重载无字主工程/`）、新人同步教程与校验工具（`团队多人协作工具箱/`） |
| **`02_权威美术与音频资产/`** | **单一真理美术与音频源库** | **美术 / 音频** | 主角四形态精灵、NPC/Boss 精灵、2×2 墙面瓦片与六幕视差、UI/VFX、像素设定参考表、原声带与音效、八大像素着色器 |
| **`03_宣发与出海交付/`** | **对外展示与商店交付包** | **宣发 / 制作人** | 60s 1080p 预告片与 GIF、8 语种互动官网、Steam 商店截图、六幕叙事壁画、OST 数字专辑、多语种本地化与立项宣讲包 |
| **`04_策划文档与会议纪要/`** | **策划总表与决策记录** | **策划 / 全员** | 权威前置策划五张总表、30 房关卡蓝图、会议可视化图、历次深度会议纪要 |
| **`05_工程化CI与规范/`** | **全仓库自动校验与同步** | **程序 / CI** | 全模块自动化验收脚本（`ci_verify_all.py`）、资产同步脚本、美术规范检查器 |
| **`99_历史归档与废弃原型/`** | **冻结原型与历史参考** | **一般不碰** | 旧版 LDtk 工程、冻结版网页关卡工坊、早期白盒与手感实验工程 |

---

## 🤖 懒人终极外挂：把这一整段复制给你的 AI（Codex / Agent）

如果你电脑装着 Codex / AI 编程助手，把下面第 1 条括号改一下、**整段发给 AI**，以后每天只需说「开工」「收工」「帮我检图进游戏」就能全自动搞定：

```text
你是《鲸魂曲》团队的专属开发协作助手，请严格按下面规则帮我处理工程、同步和校验工作：

1. 我的角色是：【策划 / 美术 / 音频 / 程序，留一个】；我负责的范围是：【如：第一幕 R01-R05 / 小河马像素精灵】。
2. 首次装环境：自动识别我的系统（Mac 或 Windows），把公开开源仓库 https://github.com/ECxiaozong/whale-interior-exploration 克隆到英文路径（Mac 用 ~/Workspace/whale-requiem，Win 用 D:\whale-requiem），并装好全中文 Tiled 1.12.2（打开 01_正式开发/Tiled_鲸魂曲大世界关卡工程/whale_requiem.tiled-project）与 Godot 4.4.1 标准版（导入 01_正式开发/Godot4_LDtk实时热重载无字主工程）。
3. 日常防撞车：我说「开工」就拉取 origin/main 最新改动并告诉我队友更新了啥；我说「收工」先列出改动文件并核对有没有误改别人负责的房间/目录，确认无误再写中文 commit 并 push。
4. 角色辅助：策划改 .tmj 时严禁改他人房间、保门洞畅通并跑校验脚本；美术给新 PNG 时先检尺寸/透明底/像素网格、备份旧图替换进 02_权威美术与音频资产/ 并同步进 Godot 打开实机给我看。
5. 安全底线：遇到任何 Git 冲突或报错，绝对不要直接 discard 或 force push 覆盖我的本地修改，必须先备份再安全修复。

现在请先帮我检查电脑环境和仓库状态，然后用大白话告诉我下一步只需要我点什么。
```

---

### 更多文档直达
- **完整版新人同步与人机分工教程**：[00_发群版_新人极简同步教程_Mac与Windows通用.md](01_正式开发/团队多人协作工具箱/00_发群版_新人极简同步教程_Mac与Windows通用.md)
- **前置策划五张总表（权威策划书）**：[鲸鱼体内探索·前置策划五表.md](04_策划文档与会议纪要/鲸鱼体内探索·前置策划五表.md)
- **Living Atlas 团队主画板源文件**：[living-atlas-board.md](living-atlas-board.md)
