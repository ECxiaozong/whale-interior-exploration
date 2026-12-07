extends Node2D
## 暗室岩墙 2D 实时阴影遮挡器：
## 仅对实心不透明墙体（排除单向骨台 kind=5 与空气 kind=0）生成内缩 4px 的合并遮挡矩形，
## 使朝向虾光爆点的墙面边缘清晰受光，而墙后/柱后拉出真实深海投影；脆岩击碎后即时重建放光。

const INSET := 4.0
const OPAQUE_KINDS := [1, 2, 3, 4, 6, 7]

var _grid: Node = null

func setup(grid: Node) -> void:
	name = "DarkWallOccluders"
	_grid = grid
	rebuild()

func rebuild() -> void:
	for child in get_children():
		child.free()
	if _grid == null or _grid._terrain_w <= 0 or _grid._terrain_h <= 0 or _grid._terrain_raw.is_empty():
		return
	var w: int = _grid._terrain_w
	var h: int = _grid._terrain_h
	var origin: Vector2 = _grid.terrain.position
	var broken: Dictionary = _grid.broken_cells
	for y in h:
		var run_start := -1
		var run_key := -1
		for x in range(w + 1):
			var key := -1
			if x < w and _is_solid(x, y, w, h, broken):
				var top_air := 1 if not _is_solid(x, y - 1, w, h, broken) else 0
				var bot_air := 2 if not _is_solid(x, y + 1, w, h, broken) else 0
				key = top_air | bot_air
			if key != run_key:
				if run_start >= 0:
					_add_run(origin, run_start, x - 1, y, run_key, w, h, broken)
				run_start = x if key >= 0 else -1
				run_key = key

func _is_solid(x: int, y: int, w: int, h: int, broken: Dictionary) -> bool:
	if x < 0 or x >= w or y < 0 or y >= h:
		return true
	var k: int = int(_grid._terrain_raw[y * w + x])
	return k in OPAQUE_KINDS and not (k == 2 and broken.has(Vector2i(x, y)))

func _add_run(origin: Vector2, x0: int, x1: int, y: int, key: int, w: int, h: int, broken: Dictionary) -> void:
	# 仅在贴邻空气的一侧内缩 4px：既保留砖壁正面受光高光，又确保连续厚墙之间零漏光缝隙。
	var left_inset := INSET if not _is_solid(x0 - 1, y, w, h, broken) else 0.0
	var right_inset := INSET if not _is_solid(x1 + 1, y, w, h, broken) else 0.0
	var top_inset := INSET if (key & 1) != 0 else 0.0
	var bot_inset := INSET if (key & 2) != 0 else 0.0

	var l := origin.x + float(x0) * 16.0 + left_inset
	var r := origin.x + float(x1 + 1) * 16.0 - right_inset
	var t := origin.y + float(y) * 16.0 + top_inset
	var b := origin.y + float(y + 1) * 16.0 - bot_inset
	if r - l < 2.0 or b - t < 2.0:
		return

	var occ := LightOccluder2D.new()
	var poly := OccluderPolygon2D.new()
	poly.closed = true
	poly.cull_mode = OccluderPolygon2D.CULL_DISABLED
	poly.polygon = PackedVector2Array([
		Vector2(l, t), Vector2(r, t), Vector2(r, b), Vector2(l, b)
	])
	occ.occluder = poly
	add_child(occ)
