# 用 GitHub Desktop 一起做关卡（零编程门槛版）

> **无需安装 Python，不会弹黑框！** Mac 和 Windows 都有一键桌面图标启动器。

## 首次拿到项目（只做一次）
1. 安装并登录 **GitHub Desktop**，点 **File → Clone repository**，选择团队私有仓库克隆到本地。

## 日常做关卡 3 步走
1. **先拉取最新进度**：打开 GitHub Desktop → 点右上角 **Fetch origin**；如果变成 **Pull origin**，点它同步队友的最新改动。
2. **双击打开编辑器**：
   - **Mac**：直接双击 `鲸体关卡工坊/鲸体关卡工坊.app`（带小河马图标，不会弹终端黑框；也可以拖到程序坞或 `/Applications` 以后一键启动）。
   - **Windows**：直接双击 `鲸体关卡工坊/鲸体关卡工坊（Windows双击）.vbs`（不需要装 Python，不弹黑框，直接以独立窗口打开；如果双击 `.bat` 也会自动走同一个无黑框启动器）。
   - 打开后点左上角「**打开**」载入 `samples/whale-starter.whaleforge.json`（首次启动会自动载入默认 5 房大世界），按 `Tab` 随时切换编辑 / 试玩。
   - 改完自己负责的房间后，点「**导出本房**」，把 `<房间 ID>.room.json` 存到 `鲸体关卡工坊/rooms/` 目录。
3. **提交给队友**：回到 GitHub Desktop，在左下角写一句改动说明（如“调整 02 软肉壁台阶高度”）→ 点 **Commit to main** → 点 **Push origin**。

## 汇总多人的房间（由汇总人操作）
1. 在 GitHub Desktop 点 **Pull origin** 拉取所有队友的 `rooms/*.room.json`。
2. 打开工坊 → 载入主工程 `samples/whale-starter.whaleforge.json` → 点「**合并房间**」一次多选要收录的 `.room.json` 文件（同名房间按 ID 更新，新房间自动加入大世界，支持一键撤销）。
3. 按 `Tab` 跑一圈确认穿房无缝衔接后，点「**保存**」覆盖 `samples/whale-starter.whaleforge.json`，回到 GitHub Desktop 提交并推送。

> **小约定**：同一间房同一时间只由一位同学编辑；公共主工程文件只由汇总人提交，避免冲突。
