# 《鲸魂曲》新人零基础同步教程（Mac / Windows 通用懒人版）

> **一句话原则**：全队不需要背任何 Git 黑框命令，装好 **3 个免费中文软件**，以后每天干活只需要做 **3 次鼠标点击**：**拉最新 → 改自己那间房 → 点提交推送**。

---

## 第一步：只装 3 个免费软件（一次性，5 分钟）

> **全部都是免费开源软件，官网直接下安装包，一路点「下一步 / 拖进应用程序」即可。**

| 序号 | 软件名 | 用来干嘛 | Mac 直链下载 | Windows 直链下载 |
| :---: | :--- | :--- | :--- | :--- |
| **1** | **GitHub Desktop** | 点鼠标同步团队文件（**替代敲黑框命令**） | [Mac (Apple芯片 M1–M4)](https://desktop.github.com/download/darwin-arm64) / [Intel](https://desktop.github.com/download/darwin) | [Windows 64-bit 安装包](https://desktop.github.com/download/win32) |
| **2** | **Tiled 1.12.2** | **全中文**画地图软件（看整条大鲸鱼 30 房） | [macOS 13+ 压缩包](https://github.com/mapeditor/tiled/releases/download/v1.12.2/Tiled-1.12.2_macOS-13%2B.zip) | [Windows 64-bit 安装包 (.msi)](https://github.com/mapeditor/tiled/releases/download/v1.12.2/Tiled-1.12.2_Windows-10%2B_x86_64.msi) |
| **3** | **Godot 4.4.1（标准版）** | 运行试玩游戏（改完地图/换完图实时热刷新） | [macOS 通用标准版](https://github.com/godotengine/godot/releases/download/4.4.1-stable/Godot_v4.4.1-stable_macos.universal.zip) | [Windows 64-bit 标准版](https://github.com/godotengine/godot/releases/download/4.4.1-stable/Godot_v4.4.1-stable_win64.exe.zip) |

*(全员统一装齐这 3 个免费软件，所有人都能随时打开 Tiled 看整张鲸鱼地图、在 Godot 里亲自跑实机！注意 Godot 认准 **Standard 标准版**，不要下 `.NET` 版。)*

---

## 第二步：把公开开源仓库拉到自己电脑上（一次性，1 分钟！）

> **🎉 仓库已直接公开开源，零等待！** 地址：`https://github.com/ECxiaozong/whale-interior-exploration`
> 任何人不用等私有权限邀请，立刻就能克隆下来试玩、改图、画地图（只有**第一次点 Push 提交代码**前，把你的 GitHub 用户名发群里加一次协作者即可）。

1. 打开 **GitHub Desktop**，点 **`Clone a repository from the Internet...`**（克隆仓库）。
2. 切到最右侧的 **`URL`** 标签页，粘贴开源仓库地址：
   - `https://github.com/ECxiaozong/whale-interior-exploration`
3. 选一个**路径尽量简单、别放桌面临时文件夹**的位置：
   - **Mac 建议**：`/Users/你的名字/Workspace/whale-requiem`
   - **Windows 建议**：`D:\whale-requiem`（**尽量放英文路径，少踩 Windows 中文编码坑**）
4. 点蓝色的 **`Clone`**，等进度条拉完就搞定！（如需往云端提交改动，再在菜单登录一次 GitHub 账号并让队长加 Collaborator。）

---

## 第三步：每天干活的 3 句傻瓜口诀（核心！）

### 1. 开工前：先点「拉取最新」（10 秒）
- 打开 **GitHub Desktop**，点最上面中间的 **`Fetch origin`**；如果按钮变成 **`Pull origin`**，再点一下，把队友昨晚的改动拉下来。

### 2. 干活时：各管各的抽屉，绝不撞车
- **策划 / 关卡同学**：
  - 打开全中文 **Tiled** → 顶部菜单「世界 → 打开世界」选 `01_正式开发/Tiled_鲸魂曲大世界关卡工程/whale_requiem.world`（整条大鲸鱼 30 间房无缝拼在一起）；
  - **只改自己认领的那几间房**（比如你负责第一幕 `R01–R05`，别人改第二幕 `R06–R10`——每间房都是独立 `.tmj` 文件，**两人同时干活 0 冲突**）；
  - 旁边开着 **Godot 4.4.1** 试玩窗口：你在 Tiled 按 **`⌘S`（Windows 按 `Ctrl+S`）**，Godot 窗口 **0.15 秒自动刷出你刚改的新地图**！
- **美术同学**：
  - 只往固定素材文件夹里覆盖同名 PNG（像素尺寸、透明底与命名对齐原占位图即可），不用碰任何引擎或代码。
- **音频同学**：
  - 只往 `02_权威美术与音频资产/音频与原声带包/` 放无缝 WAV / 音效文件。
- **程序同学**：
  - 只改 `Godot` 的 `scripts/` 代码和总配置。

### 3. 收工前：点 2 下鼠标传给全队（10 秒）
1. 切回 **GitHub Desktop**，左侧确认只勾选了自己改的房间或素材；
2. 左下角 **Summary（摘要）** 随便写一句大白话（比如：`改了 R02 酸池跳跃宽度` 或 `更新小河马待机图`）；
3. 点左下角蓝色 **`Commit to main`** → 再点上方 **`Push origin`**，完成！

---

## 遇到意外怎么办？（3 条保命指南，别慌）

- **点 Push 时提示先 Pull**：说明刚才有队友也提交了，先点一下 `Pull origin` 再点 `Push origin` 即可（只要你们没改同一间房，自动秒合并）。
- **不小心改乱了想反悔**：在 GitHub Desktop 左侧右键那个改乱的文件 → 点 **`Discard Changes...`**，立刻恢复原样。
- **真弹出「冲突（Conflict）」提示**：**千万别瞎点覆盖**，直接截一张图发群里叫程序同学 1 分钟帮你处理就行。

---

## 附：哪些必须人干 vs 哪些直接丢给 AI 干？（含「一整段」万能总控提示词）

### 一张表看懂人机分工
| 环节 | 必须人干（创意 / 审美 / 拍板） | 直接丢给 AI 干（Codex / Agent 代办） |
| :--- | :--- | :--- |
| **装环境与同步** | 登录一次 GitHub 账号、确认自己认领哪几间房/哪个目录 | 自动判断 Mac/Windows 装软件配中文、拉仓库、每日 Pull、核对防撞车并 Commit/Push |
| **策划 / 关卡** | 定机关创意、谜题节奏、亲自试玩判断好不好玩 | 按 16px 标尺批量调 `.tmj`、保门洞畅通、跑自动校验、开 Godot 热重载 |
| **美术 / 音频** | 画定调图、像素动画、做原声与音效风格把关 | 自动查 PNG 尺寸/透明底/网格、备份旧图、替换进对应槽位并开游戏看实机 |
| **排错与救急** | 把报错截图或文字发给 AI，不瞎点覆盖 | 自动备份本地改动、排查 Git 冲突/Tiled/Godot 报错并安全修复 |

---

### 一整段万能总控提示词（复制这一整段发给 Codex / Agent 即可！）

> 新人只需要把第 1 条里的括号改成自己的角色和负责范围，**整段发给你的 Codex / Agent**。之后每天不用记命令，直接跟 AI 说大白话就行！

```text
你是《鲸魂曲》团队的专属开发协作助手，请严格按下面规则帮我处理所有繁琐的工程、同步和校验工作（只让我专注创意、美术和试玩本身）：

1. 我的身份与领地：
   - 我的角色是：【策划 / 美术 / 音频 / 程序，留一个】
   - 我负责的范围是：【例如：第一幕 R01-R05 房间 / 小河马像素精灵 / 音频包】

2. 首次环境配置（我让你“装环境”时执行）：
   - 自动检测我当前是 Mac 还是 Windows；
   - 检查/安装 Git，并把公开开源仓库 https://github.com/ECxiaozong/whale-interior-exploration 克隆到干净的英文路径（Mac 用 ~/Workspace/whale-requiem，Windows 用 D:\whale-requiem）；
   - 统一帮我装好全中文版 Tiled 1.12.2（设为简体中文，启动时带 --project 打开 01_正式开发/Tiled_鲸魂曲大世界关卡工程/whale_requiem.tiled-project）和 Godot 4.4.1 标准版（导入 01_正式开发/Godot4_LDtk实时热重载无字主工程/project.godot）。

3. 日常防撞车同步（我说“开工”或“收工”时执行）：
   - 我说「开工」：拉取 origin/main 最新代码并告诉我队友刚更新了什么；
   - 我说「收工」：先列出我改动了哪些文件，帮我核对有没有误改别人负责的房间或目录；确认无误后只提交我自己的改动，写一句清晰中文 commit 说明并 push 到 main。

4. 按角色辅助干活：
   - 策划辅助：修改指定房间 01_正式开发/Tiled_鲸魂曲大世界关卡工程/rooms/Rxx.tmj 前先跟我确认改动点，严禁动别人房间，保持相邻门洞畅通，改完跑校验脚本；
   - 美术辅助：我给一张新图路径时，自动检查尺寸、透明底和 16×16 / 32×32 像素网格，备份旧图再替换到对应槽位并同步进 Godot，然后启动游戏窗口让我直接看实机效果。

5. 安全底线（遇报错/冲突必守）：
   - 遇到任何 Git 冲突、Tiled 或 Godot 报错，绝对不要直接 discard 或 force push 覆盖我的本地修改；必须先备份我当前改动，再排查根因并用最安全的方式修复。

现在请先帮我检查电脑环境和仓库状态，然后用大白话告诉我下一步只需要我点什么。
```

### 发完上面一整段后，每天只需说这 6 句大白话：
1. 首次上手：**`帮我装环境并打开工程`**
2. 每天开工：**`开工，拉最新`**
3. 策划辅助：**`按标尺帮我调一下 R02 酸池宽度并校验`**
4. 美术入库：**`把桌面 xxx.png 检图替换进游戏，开窗口给我看实机`**
5. 每天收工：**`收工，帮我检查防撞车并提交推送`**
6. 遇到报错：**`报错了（贴截图/文字），别丢我改动，先备份再帮我修`**
