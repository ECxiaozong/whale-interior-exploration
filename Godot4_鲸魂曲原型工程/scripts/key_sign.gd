@tool
extends Node2D

const SHEET := preload("res://assets/ui/keycaps_sheet.png")
const SPEC := "res://assets/ui/keycaps.json"
const CODES := {"A": KEY_A, "D": KEY_D, "W": KEY_W, "S": KEY_S, "SPACE": KEY_SPACE,
	"E": KEY_E, "SHIFT": KEY_SHIFT, "R": KEY_R, "ESC": KEY_ESCAPE}
@export var keys := PackedStringArray(["A","D"])
var atlas: Dictionary

func _ready() -> void:
	atlas = JSON.parse_string(FileAccess.get_file_as_string(SPEC))["keys"]

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var x := 0.0
	for key in keys:
		if not atlas.has(key):
			continue
		var pressed := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) if key == "LMB" else Input.is_physical_key_pressed(CODES[key])
		var r: Array = atlas[key].frames["pressed" if pressed else "normal"].rect
		draw_texture_rect_region(SHEET, Rect2(x, 0, r[2], r[3]), Rect2(r[0], r[1], r[2], r[3]))
		x += r[2] + 1
