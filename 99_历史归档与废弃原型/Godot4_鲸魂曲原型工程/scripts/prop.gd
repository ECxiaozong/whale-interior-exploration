@tool
extends Sprite2D

const SHEET := preload("res://assets/environment/props/props_sheet.png")
const CATALOG := "res://assets/environment/props/props_sheet.json"
static var sprites: Dictionary
@export var kind := "orange"
var phase := -1

func _ready() -> void:
	if sprites.is_empty():
		var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(CATALOG))
		sprites = data.sprites
	texture = SHEET
	region_enabled = true
	set_frame_index(0)
	if not Engine.is_editor_hint() and kind in ["orange", "rust_anchor", "altar_white", "altar_blood"]:
		get_node("/root/AccessibilityManager").bind_effect(self,
			preload("res://assets/shaders/07_hitstop_flash_and_pixel_outline.gdshader"), {"outline":0.88})

func set_frame_index(index: int) -> void:
	if phase == index:
		return
	var r: Array = sprites[kind].frames[index].rect
	region_rect = Rect2(r[0], r[1], r[2], r[3])
	phase = index

