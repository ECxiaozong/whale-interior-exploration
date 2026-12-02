# 团队工具箱速查

**画完房**双击「双击体检正式关卡设计」。**收到 PNG** 双击「双击一键检图_美术交图验收」。在本地仓库找到下表中的同名文件，Mac 选 `.command`，Windows 选 `.bat`。

| 要做什么 | 双击文件 | Mac / Windows | 结果 |
| --- | --- | --- | --- |
| 检查关卡设计 | 双击体检正式关卡设计 | [Mac](双击体检正式关卡设计.command) ／ [Windows](双击体检正式关卡设计.bat) | [validate_room_design.py](../Tiled_鲸魂曲大世界关卡工程/validate_room_design.py) 以 `--strict` 检查正式世界。每房显示开放面积，错误和警告都要处理。 |
| 一次跑项目验收 | 双击运行全项目健康总检 | [Mac](双击运行全项目健康总检.command) ／ [Windows](双击运行全项目健康总检.bat) | [doctor_all.py](doctor_all.py) 汇总正式房设计、世界格式、示例接缝及 Godot 无头回归。全部通过时显示 `DOCTOR_ALL_PASS`。 |
| 给队友看实机图 | 双击生成正式关卡实机画廊 | [Mac](双击生成正式关卡实机画廊.command) ／ [Windows](双击生成正式关卡实机画廊.bat) | 按正式世界登记的房间逐房截图，生成后打开总览 PNG。输出在仓库的 `04_策划文档与会议纪要/最新实机画廊/`。 |
| 验收美术 PNG | 双击一键检图_美术交图验收 | [Mac](../../02_权威美术与音频资产/双击一键检图_美术交图验收.command) ／ [Windows](../../02_权威美术与音频资产/双击一键检图_美术交图验收.bat) | [verify_art_delivery.py](../../02_权威美术与音频资产/verify_art_delivery.py) 只读检图。把 PNG 或目录拖进窗口，回车查看逐图报告及失败总数。 |

**运行环境。** 双击工具需要 Python 3.9 或更新版本。检图、画廊和总检还需 Pillow。Mac 用 `python3 -m pip install Pillow`，Windows 用 `py -3 -m pip install Pillow`，或在已激活的 Python 环境中安装。总检和画廊需要 Godot 4.4.1 标准版。探测不到时，将环境变量 `GODOT_BIN` 设为 Godot 可执行文件的完整路径，再运行工具。

## 美术交付，从检图到入库

1. **先在交付目录检图。** 砖块和小道具按 16×16 像素、主角和三灵按 32×32、河豚膨胀态按 48×48 对齐。六幕视差背景为 320×180。逐项复核尺寸、透明边缘和像素清晰度，红色失败项修好后再检。
2. **预演同名替换。** 在 [权威美术与音频资产目录](../../02_权威美术与音频资产/) 打开终端，用下面第一行列出拟替换的源图、引擎镜像和清单。把引号内文字换为实际路径。Windows 可将 `python3` 换成 `py -3`。
3. **核对清单后入库。** 第二行会先备份再写入，并校验结果。保存输出的时间戳备份目录。需要撤回该批次时运行第三行，脚本会核对哈希以保护后续修改。[import_art_asset.py](../../02_权威美术与音频资产/import_art_asset.py) 提供这三个操作。

```sh
python3 import_art_asset.py "交付文件或目录" --dry-run
python3 import_art_asset.py "交付文件或目录"
python3 import_art_asset.py --rollback "本批次备份目录"
```

## 日常同步

开工前先拉取进度，按 [六幕分工表](团队领地与防撞车分工表.json) 认领 `A1_*` 至 `A6_*` 房号。每次提交前先向队友列出修改文件，核对所属幕和共享世界索引。遇到冲突先备份，再与负责人核对。

| 日常操作 | 本目录的 Mac 入口 | Windows 操作 |
| --- | --- | --- |
| 查看环境与 Git 配置 | [04_双击新人环境体检.command](04_双击新人环境体检.command) | 在本地工具箱目录运行 `py -3 team_sync.py doctor` |
| 拉最新进度 | [01_双击拉取团队最新进度.command](01_双击拉取团队最新进度.command) | GitHub Desktop 点 Fetch origin，有更新时点 Pull origin |
| 同步已有权威资产到引擎 | [03_双击美术资源一键同步到引擎.command](03_双击美术资源一键同步到引擎.command) | 在本地工具箱目录运行 `py -3 team_sync.py sync-art` |
| 自检并提交、推送 | [02_双击自检并提交我的修改.command](02_双击自检并提交我的修改.command) | 在本地工具箱目录运行 `py -3 team_sync.py push --role designer --dry-run` 预演。按实际分工填写角色，清单经队友确认后去掉 `--dry-run` 并用 `-m` 填写提交说明 |

[team_sync.py](team_sync.py) 的提交检查包含 [正式大世界.world](../Tiled_鲸魂曲大世界关卡工程/正式关卡/正式大世界.world)。即使跳过其余工程验证，正式世界检查也会执行。关卡只做自检用表首的「双击体检正式关卡设计」。提交说明使用英文前缀和中文正文，例如 `art(hero): 更新小河马待机像素图`。

[回到新人入口](../../README.md) · [Tiled 五分钟上手](../Tiled_鲸魂曲大世界关卡工程/README_全中文Tiled5分钟上手指南.md) · [正式关卡开工说明](../Tiled_鲸魂曲大世界关卡工程/正式关卡/00_正式关卡开工说明.md)
