# 将鲸体关卡导入 Godot 4.3+

1. 将整个导出目录拖到 Godot 工程内，例如 `res://whale/`。
2. 新建 2D 场景，把 `WhaleLevelLoader.gd` 挂到根 `Node2D`。保存场景并按 F6，所有房间会按世界偏移搭建，默认从首房出生。也可以在检查器填入 `initial_room`。
3. 加入自己的 `CharacterBody2D`。加载器默认检测角色所在的碰撞第 5 层，角色的碰撞遮罩勾选第 1–4 层。将 `room_loaded` 接到角色定位，将 `exit_requested` 接到 `loader.call_deferred("load_room", room_id, spawn_id)`。出生点坐标相对加载器，角色请按自己的原点用 `loader.to_global(spawn_position)` 换算。

| 碰撞层 | 节点组 | 用途 |
| --- | --- | --- |
| 1 | `soft_wall` | 软肉壁 |
| 2 | `hard_wall` | 硬骨壁，实体占位刚体也使用这一层 |
| 3 | `oneway` | 单向台和漂浮板 |
| 4 | `breakable` | 可逐块移除的脆岩 |

`whale_world.godot.json` 含格坐标、像素坐标、装饰图层和 12/01 版物理参数。房间的 `worldX/worldY` 为 16 像素格坐标，`worldPixelX/worldPixelY` 为相对加载器的像素偏移。`edgeLinks` 记录共享边界上的开口。角色可通过这些缺口连续移动，远距离传送门通过 `exit_requested` 处理。`autotile_ids` 是 39 列图集的行优先索引，空地为 `-1`，脆岩优先使用独立 PNG。物理参数由 `loader.physics` 读取，距离为格，时间为秒。节点的 `whaleforge` 元数据保留实体属性。`entity_entered`、`entity_exited` 和 `channel_changed` 可接入玩法，三能力、箱体移动、开门和液面上升由接收工程实现。

打包游戏时，在 Godot 导出预设的资源筛选中加入 `*.json`。本地研究素材在公开发布前换成可发布的美术。
