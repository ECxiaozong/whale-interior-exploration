extends SceneTree

const NAMES = ["Hard Bone", "Soft Flesh", "Slick Hard", "Mucus Soft"]
const BITS = [TileSet.CELL_NEIGHBOR_TOP_SIDE, TileSet.CELL_NEIGHBOR_TOP_RIGHT_CORNER,
    TileSet.CELL_NEIGHBOR_RIGHT_SIDE, TileSet.CELL_NEIGHBOR_BOTTOM_RIGHT_CORNER,
    TileSet.CELL_NEIGHBOR_BOTTOM_SIDE, TileSet.CELL_NEIGHBOR_BOTTOM_LEFT_CORNER,
    TileSet.CELL_NEIGHBOR_LEFT_SIDE, TileSet.CELL_NEIGHBOR_TOP_LEFT_CORNER]
const OFF = [Vector2i.UP, Vector2i(1,-1), Vector2i.RIGHT, Vector2i(1,1),
    Vector2i.DOWN, Vector2i(-1,1), Vector2i.LEFT, Vector2i(-1,-1)]
var failures: Array[String] = []

func check(ok: bool, message: String) -> void:
    if not ok:
        failures.append(message)

func _initialize() -> void:
    call_deferred("run_probe")

func inspect_tile(data: TileData, m: int) -> int:
    check(data.terrain_set == m and data.terrain == 0, "terrain " + NAMES[m])
    check(data.get_custom_data("material_name") == NAMES[m], "name")
    check(data.get_custom_data("can_shrimp_recoil") == (m in [0, 2]), "recoil")
    check(data.get_custom_data("can_octo_cling") == (m in [0, 1]), "cling")
    for layer in 4:
        check(data.get_collision_polygons_count(layer) == int(m == layer), "polygon count")
    if data.get_collision_polygons_count(m) == 1:
        var square := PackedVector2Array([Vector2(-8,-8), Vector2(8,-8), Vector2(8,8), Vector2(-8,8)])
        check(data.get_collision_polygon_points(m, 0) == square, "polygon points")
    var mask := 0
    for j in 8:
        if data.get_terrain_peering_bit(BITS[j]) == 0:
            mask |= 1 << j
    return mask

func test_connect(ts: TileSet, m: int) -> void:
    var layer := TileMapLayer.new()
    layer.tile_set = ts
    root.add_child(layer)
    var cells: Array[Vector2i] = []
    for y in 5:
        for x in 6:
            if Vector2i(x,y) not in [Vector2i(2,2), Vector2i(3,2), Vector2i(5,0)]:
                cells.append(Vector2i(x,y))
    cells.append(Vector2i(6,4))
    cells.append(Vector2i(9,4))
    layer.set_cells_terrain_connect(cells, m, 0, false)
    check(layer.get_used_cells().size() == cells.size(), "autotile count")
    for cell in cells:
        var data := layer.get_cell_tile_data(cell)
        if data == null:
            check(false, "empty painted cell")
            continue
        for j in 8:
            var connected: bool = cells.has(cell + OFF[j])
            if j % 2 == 1:
                connected = connected and cells.has(cell + OFF[j-1]) and cells.has(cell + OFF[(j+1)%8])
            check(data.get_terrain_peering_bit(BITS[j]) == (0 if connected else -1), "paint " + str(cell))
    layer.free()

func run_probe() -> void:
    var ver := Engine.get_version_info()
    check(ver.major == 4 and ver.minor == 4 and ver.patch == 1, "Godot 4.4.1 required")
    var ts := load("res://pack/tilesets/wall_2x2_tileset.tres") as TileSet
    if ts == null:
        push_error("TileSet load returned null")
        quit(1)
        return
    check(ts.tile_size == Vector2i(16,16) and ts.get_source_count() == 2, "atlas setup")
    check(ts.get_physics_layers_count() == 4 and ts.get_terrain_sets_count() == 4, "wall layers")
    check(ts.get_custom_data_layers_count() == 3, "custom layer count")
    var keys := ["can_shrimp_recoil", "can_octo_cling", "material_name"]
    for i in 3:
        check(ts.get_custom_data_layer_name(i) == keys[i], "layer key")
        check(ts.get_custom_data_layer_type(i) == [TYPE_BOOL, TYPE_BOOL, TYPE_STRING][i], "layer type")
    var wall := ts.get_source(0) as TileSetAtlasSource
    check(wall.texture_region_size == ts.tile_size and wall.get_tiles_count() == 200, "wall atlas")
    var patterns := [{},{},{},{}]
    for i in wall.get_tiles_count():
        var uv := wall.get_tile_id(i)
        var mat := int(uv.x >= 10) + 2 * int(uv.y >= 5)
        patterns[mat][inspect_tile(wall.get_tile_data(uv, 0), mat)] = true
    for m in 4:
        check(patterns[m].size() == 47, "topology count")
        check(ts.get_physics_layer_collision_layer(m) == (1 << m), "physics bit")
        test_connect(ts, m)
    var fluids := ts.get_source(1) as TileSetAtlasSource
    check(fluids.get_tiles_count() == 4, "surface and depth tile count")
    for a in 2:
        for x in [0,4]:
            var uv := Vector2i(x,a)
            var data := fluids.get_tile_data(uv, 0)
            check(data.get_custom_data("material_name") == ["Water","Acid"][a], "fluid label")
            for layer in 4:
                check(data.get_collision_polygons_count(layer) == 0, "solid fluid")
            check(fluids.get_tile_animation_frames_count(uv) == (4 if x==0 else 1), "frame count")
            if x == 0:
                check(fluids.get_tile_animation_speed(uv) == [6.0,5.0][a], "animation speed")
                for frame in 4:
                    check(fluids.get_tile_texture_region(uv, frame) == Rect2i(frame*16,a*16,16,16), "frame region")
    var inventory: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://inventory.json"))
    for path in inventory.textures:
        var tex := load("res://pack/" + path) as Texture2D
        var size: Array = inventory.textures[path]
        check(tex != null and tex.get_size() == Vector2(size[0],size[1]), "texture " + path)
    for path in inventory.scenes:
        var scene := load("res://pack/" + path) as PackedScene
        if scene == null:
            check(false, "scene " + path)
            continue
        var instance := scene.instantiate()
        root.add_child(instance)
        if path.ends_with("act5_brain/parallax.tscn"):
            var eye = instance.get_node("Gaze/AbyssEye")
            var player := Node2D.new()
            root.add_child(player)
            eye.target = player
            player.global_position = eye.global_position + Vector2(100,0)
            eye._process(0.0)
            check(eye.get_node("Pupil").position.x > 0, "eye did not track right")
            player.global_position = eye.global_position - Vector2(100,0)
            eye._process(0.0)
            check(eye.get_node("Pupil").position.x < 0, "eye did not track left")
            player.free()
        instance.free()
    if failures.is_empty():
        print("WHALE_QA_PASS ", ver.string, " | 200 wall cells, 4 terrain-connect maps, 2 animations, all runtime textures/scenes")
        quit(0)
    else:
        for failure in failures: push_error(failure)
        quit(1)
