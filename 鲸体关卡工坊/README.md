# 鲸体关卡工坊 WhaleForge

默认打开 [《鲸魂曲》六幕战役](samples/whale-requiem-full.whaleforge.json)。标题页可开始、续玩或进入关卡工坊。游戏使用 A/D 移动、空格跳跃、鼠标左键八向开钳、E 切换河豚、长按 Shift 吸附、F 调查、M 海图、R 复位本房、Esc 暂停。编辑器的「试玩」从选中房间进入独立临时进度。操作、分幕内容与验证命令见[制作与验证报告](docs/鲸魂曲制作与验证.md)。


macOS 双击「启动工坊.command」，Windows 双击「启动工坊.bat」。也可在本目录运行 `python3 -m http.server 8130`，再打开 http://localhost:8130。「+ 新建」以 24×15 格起步并生成边框和出生点。房间标题旁可调整尺寸、删除、导出或合并房间，房间操作支持撤销。多人修改见[团队协作指南](团队协作指南_GitHubDesktop.md)。工程会自动保存在浏览器中，「保存」下载 `*.whaleforge.json`。

画笔、矩形、填充、橡皮用 B、U、G、E。V 选择或拖动实体，风道与消化液可拖右下角调整尺寸。右键擦除，空格或中键平移，滚轮缩放。Tab 切换编辑和试玩，Shift+Tab 从鼠标格试玩。旧五房样板的独立沙盒使用 A/D 或左右方向键移动，Space 跳跃，J 手枪虾，K 河豚膨胀，L 章鱼触腕，R 重置。手枪虾用 WASD 或方向键瞄准。

编辑画布按世界坐标显示所有房间。单击邻室切换编辑焦点，拖动房名或按住 Alt 拖动房间可移动整房。房间按 1 格对齐，贴边时显示对齐线。按 O 或使用「适应」切换总览，绿色标记表示墙边通道，紫色箭头表示传送门，双击房间返回编辑。墙边通道需要在两侧边界的同一位置留空。

## 素材库

`assets/manifest.json` 管理 `tileset.png` 和 23 张独立 PNG。顶栏「白盒」可在编辑与试玩中切换语义色块和贴图，也可用 `?whitebox=1` 打开。「素材库」显示每张图的来源。把 PNG 拖进对应槽位会立即更新画布，并标为正式美术。可单槽还原，也可导出或导入覆盖包 JSON。浏览器优先使用 IndexedDB 保存覆盖，受限环境下使用本地存储或当前会话。

`python3 tools/build_assets.py` 检查并初始化清单和美术规格，保留磁盘上已替换的 PNG 及来源。磁盘替换沿用文件名，按需将清单里的 `source` 改为 `art` 或 `ai`。软肉壁、硬骨壁和单向台共用 39 列图集。所有文件名和尺寸见 [给美术的素材规格](assets/README_给美术的素材规格.md)。现有 Öoo 研究素材仅限本地研究。

## whaleforge CLI

Python 3.9+。离屏渲染及读取覆盖包需要 Pillow，可用 `python3 -m pip install Pillow` 安装。也可用 `python3 tools/whaleforge` 调用。所有子命令接受 `--json`，使用 `--help` 查看参数。编辑命令会原地保存工程，示例先复制示范工程。

```sh
cp samples/whale-starter.whaleforge.json /tmp/whale.whaleforge.json
P=/tmp/whale.whaleforge.json
WF=./tools/whaleforge

$WF inspect "$P" --room room_01_mouth --json
$WF room list "$P"
$WF room export "$P" --room room_01_mouth --out /tmp/room_01_mouth.room.json
$WF room merge "$P" /tmp/room_01_mouth.room.json
$WF room add "$P" --id room_06_work --name "06 练习房" --cols 28 --rows 15
$WF room move "$P" --room room_06_work --world-x 85 --world-y -15
$WF room resize "$P" --room room_06_work --cols 30 --rows 18
$WF paint "$P" --room room_05_brain --rect 5,12,6,1 --tile H --rect 15,11,4,1 --tile=-
printf 'SSBBS\n.....\n' | $WF paint "$P" --room room_05_brain --ascii - --at 4,4
$WF entity add "$P" --room room_05_brain --type wind --x 12 --y 4 --props '{"dir":"up","channel":"W1"}' --json
$WF decorate "$P" --room room_05_brain --style brain --seed 42
$WF validate "$P" --json
$WF render "$P" --room room_05_brain --out /tmp/brain.png --scale 3 --grid --rulers
$WF render "$P" --world --out /tmp/whale-world.png --scale 2
$WF export-godot "$P" --out /tmp/whale_godot
```

- `room add` 和 `room move` 可用 `--world-x`、`--world-y` 指定 16 像素格坐标，支持负值。
- `room resize` 从左上角保留地形，新增格补空地。裁剪时缩短部分超界的实体，保留并迁移超界的出生点，移除落在边界外的其他实体和装饰。`room delete --room ID` 会断开指向该房间的出口。
- `paint --ascii FILE` 覆盖整房，尺寸须与房间一致。用 `--ascii -` 读标准输入，带 `--at X,Y` 时局部贴入。ASCII 字符为 `. S H - B`。
- `entity update --room ROOM --id ID` 合并指定的坐标、尺寸和属性。`entity remove --room ROOM --id ID` 删除实体。`entity connect FILE --from ROOM:EXIT --to ROOM:SPAWN` 连接出口与出生点。
- `decorate` 支持 `mouth`、`stomach`、`lungs`、`brain`。相同房间和种子可复现布局，已有人工装饰会保留。`--clear` 仅清除自动装饰。
- `validate` 检查结构、出生点、出口目标及房间内的机关频道。通过返回 0，发现错误返回 1。`inspect` 的 `edgeLinks` 以世界格记录可通行的边界，`axis` 和 `coordinate` 标记边界所在位置，`start` 到 `end` 表示另一轴上的开口区间（不含终点）。`unreachableRooms` 列出还没从首房接入的房间，允许独立编辑这些房间。
- `render --whitebox` 输出语义色块预览。渲染采用固定画面时刻，自动拼接索引与编辑器一致。`render` 和 `export-godot` 均可带 `--overrides FILE`，使用从浏览器下载的覆盖包。

## 导出 Godot 4.3+

CLI 导出完整目录，包含关卡 JSON、加载脚本、当前贴图和接入说明。浏览器顶栏「导出 Godot」下载一个 ZIP，内含相同格式的关卡 JSON 与加载脚本。接入时将完整目录放入 Godot 项目，把脚本挂到 2D 场景根节点。碰撞层、角色出生点和信号用法见 [Godot 接入说明](tools/README_Godot4接入.md)。

## 嵌入和自检

本目录的 `manifest.json` 声明 Living Atlas 的 `atlas-widget-v1` 插件。画板可绑定一个 `*.whaleforge.json` 工程。「保存」或 `⌘/Ctrl+S` 会回写工程、当前房间预览与模式。

嵌入示例 `?embed=1&room=room_01_mouth&whitebox=1`。`?open=同源工程地址` 可打开指定工程，旧的 `?pack=whitebox` 仍可使用。子窗口发出 `source: 'whaleforge'`，事件有 `ready`、`room`、`mode`、`whitebox`、`change`、`project`。父页面可用 `source: 'whaleforge-host'` 调用 `setRoom`（`room`）、`setMode`（`mode: 'play' | 'edit'`）或 `getProject`。父页面应校验消息来源和 origin。

```sh
python3 tools/build_assets.py
python3 tools/check_project.py
node --test tools/test_play_physics.mjs tools/test_atlas_widget.mjs
for file in js/*.js; do node --input-type=module --check < "$file" || exit; done
prettier --check --single-quote --print-width 100 index.html styles.css 'js/*.{js,json}' tools/test_play_physics.mjs tools/test_atlas_widget.mjs
```
