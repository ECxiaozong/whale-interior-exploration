# 《鲸魂曲》新人零基础同步教程（Mac / Windows 通用懒人版）

> **一句话原则**：全队不需要背任何 Git 黑框命令，装好 **3 个免费中文软件**，以后每天干活只需要做 **3 次鼠标点击**：**拉最新 → 改自己那间房 → 点提交推送**。

---

## 第一步：只装 3 个免费软件（一次性，5 分钟）

> **全部都是免费开源软件，官网直接下安装包，一路点「下一步 / 拖进应用程序」即可。**

| 序号 | 软件名 | 用来干嘛 | Mac 怎么装 | Windows 怎么装 |
| :---: | :--- | :--- | :--- | :--- |
| **1** | **GitHub Desktop** | 点鼠标同步团队文件（**替代敲黑框命令**） | 去 [desktop.github.com](https://desktop.github.com) 下 macOS 版拖进「应用程序」 | 去 [desktop.github.com](https://desktop.github.com) 下 Windows 版双击安装 |
| **2** | **Tiled 1.12.2** | **全中文**画地图软件（策划/关卡必装） | 去 [mapeditor.org](https://www.mapeditor.org/) 下 macOS 版拖进「应用程序」 | 去 [mapeditor.org](https://www.mapeditor.org/) 下 Windows 64-bit 安装包 |
| **3** | **Godot 4.4.1** | 运行试玩游戏（改完地图实时热刷新） | 去 [godotengine.org/download](https://godotengine.org/download/archive/4.4.1-stable/) 下 macOS Standard 版拖进「应用程序」 | 去 [godotengine.org/download](https://godotengine.org/download/archive/4.4.1-stable/) 下 Windows 64-bit Standard 版解压即用 |

*(纯美术同学只装 **第 1 个 GitHub Desktop** 就够了，不需要装 Tiled 和 Godot！)*

---

## 第二步：把团队仓库拉到自己电脑上（一次性，1 分钟）

1. 打开 **GitHub Desktop**，点 **`Sign in to GitHub.com`** 登录你的 GitHub 账号（确保队长已经把你拉进私有库 `ECxiaozong/whale-interior-exploration`）。
2. 点 **`Clone a repository from the Internet...`**（克隆仓库）。
3. 在列表里选中 **`ECxiaozong/whale-interior-exploration`**。
4. 选一个**路径尽量简单、别放桌面临时文件夹**的位置：
   - **Mac 建议**：`/Users/你的名字/Workspace/whale-requiem`
   - **Windows 建议**：`D:\whale-requiem`（**尽量放英文路径，少踩 Windows 中文编码坑**）
5. 点蓝色的 **`Clone`**，等进度条拉完就搞定！

---

## 第三步：每天干活的 3 句傻瓜口诀（核心！）

### 1. 开工前：先点「拉取最新」（10 秒）
- 打开 **GitHub Desktop**，点最上面中间的 **`Fetch origin`**；如果按钮变成 **`Pull origin`**，再点一下，把队友昨晚的改动拉下来。

### 2. 干活时：各管各的抽屉，绝不撞车
- **策划 / 关卡同学**：
  - 打开全中文 **Tiled** → 顶部菜单「世界 → 打开世界」选 `Tiled_鲸魂曲大世界关卡工程/whale_requiem.world`（整条大鲸鱼 30 间房无缝拼在一起）；
  - **只改自己认领的那几间房**（比如你负责第一幕 `R01–R05`，别人改第二幕 `R06–R10`——每间房都是独立 `.tmj` 文件，**两人同时干活 0 冲突**）；
  - 旁边开着 **Godot 4.4.1** 试玩窗口：你在 Tiled 按 **`⌘S`（Windows 按 `Ctrl+S`）**，Godot 窗口 **0.15 秒自动刷出你刚改的新地图**！
- **美术同学**：
  - 只往固定素材文件夹里覆盖同名 PNG（像素尺寸、透明底与命名对齐原占位图即可），不用碰任何引擎或代码。
- **音频同学**：
  - 只往 `音频与原声带包/` 放无缝 WAV / 音效文件。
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

## 附：有 Codex / AI Agent 的同学，直接复制下面 5 条提示词让 AI 代办！

> **装软件、拉仓库、防撞车提交、改房间、检图入库、排报错**，全都可以直接把对应提示词丢给你的 Codex / Agent，不用自己手敲命令！

### 便签 ① · 一键装环境 + 拉仓库（新人首次必发）
```text
请检测我当前电脑是 Mac 还是 Windows，帮我安装并配置《鲸魂曲》开发环境：
1) 检查/安装 Git 与 GitHub CLI（或引导我登录 GitHub）；
2) 把私有库 ECxiaozong/whale-interior-exploration 克隆到干净的英文路径（Mac 用 ~/Workspace/whale-requiem，Windows 用 D:\whale-requiem）；
3) 如果我是策划/关卡或程序，帮我安装全中文版 Tiled 1.12.2（设为简体中文）和 Godot 4.4.1，并打开大世界工程验证能正常启动（如果我是纯美术，只克隆仓库即可）。
```

### 便签 ② · 开工拉最新 / 收工防撞车提交
```text
帮我处理《鲸魂曲》仓库同步：
1) 开工前先拉取 origin/main 最新代码；
2) 收工前先列出我改动了哪些文件，帮我核对有没有误改别人负责的房间或目录；
3) 确认无误后只提交我自己的改动，写一句清晰的中文 commit 说明并 push 到 main。
如果遇到任何合并冲突，绝对不要强制覆盖，先备份我的改动并告诉我怎么安全处理。
```

### 便签 ③ · 策划让 AI 辅助改 Tiled 房间并热重载验收
```text
帮我修改 Tiled_鲸魂曲大世界关卡工程/rooms/Rxx.tmj（修改前先和我确认要改哪几处）：
按《鲸魂曲》16px 网格与主角跳高/跳跃标尺调整地形或机关，保持与相邻房间互通的真实门洞不被封死，严禁修改其他队友负责的 .tmj 文件；改完后运行校验脚本确认通过，方便我直接在 Godot 窗口里热重载试玩。
```

### 便签 ④ · 美术让 AI 自动检图、替换槽位并看实机
```text
我刚导出了一张新像素素材（路径/文件名：xxx.png），请帮我检查尺寸、透明底和像素网格是否符合《鲸魂曲》槽位规范（瓦片 16×16 / 主角 32×32），先保留原图备份，再替换到仓库对应素材目录并同步到 Godot 工程，最后启动 Godot 让我直接看实机效果。
```

### 便签 ⑤ · 遇到报错 / Git 冲突一键急救
```text
我的 Git 同步、Tiled 或 Godot 报错了（报错截图或文字见下）。请先帮我备份当前所有未提交的本地修改，绝对不要直接 discard 或强推覆盖，排查出根因后用最安全的方式帮我恢复正常工作状态。
```
