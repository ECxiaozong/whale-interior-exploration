@tool
extends Node2D

const SHEET := preload("res://assets/ui/keycaps_sheet.png")
const SPEC := "res://assets/ui/keycaps.json"
const CODES := {"A": KEY_A, "D": KEY_D, "W": KEY_W, "S": KEY_S, "SPACE": KEY_SPACE,
	"E": KEY_E, "SHIFT": KEY_SHIFT, "R": KEY_R, "ESC": KEY_ESCAPE}
const PAD_ACTIONS := {"A":"wr_left", "D":"wr_right", "W":"wr_up", "S":"wr_down",
	"SPACE":"wr_jump", "LMB":"wr_shoot", "SHIFT":"wr_cling", "E":"wr_inflate",
	"R":"wr_reset", "ESC":"wr_pause"}
const STICK := {"A":"LS ←", "D":"LS →", "W":"LS ↑", "S":"LS ↓"}
const FONT := preload("res://assets/fonts/whale_ui_font.tres")
@export var keys := PackedStringArray(["A","D"])
var atlas: Dictionary
@onready var inputs = get_node_or_null("/root/WRInput")

func _ready() -> void:
	atlas = JSON.parse_string(FileAccess.get_file_as_string(SPEC))["keys"]

func _process(_dt: float) -> void:
	queue_redraw()

func _draw() -> void:
	var x := 0.0
	for key in keys:
		if not Engine.is_editor_hint() and inputs != null and inputs.profile != inputs.KEYBOARD and PAD_ACTIONS.has(key):
			var glyph := str(STICK.get(key, inputs.glyph(PAD_ACTIONS[key])))
			var width := ceilf(FONT.get_string_size(glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 8).x) + 4
			var held := Input.is_action_pressed(PAD_ACTIONS[key])
			draw_rect(Rect2(x, 0, width, 12), Color("#324947") if held else Color("#172134"))
			draw_string(FONT, Vector2(x+2, 9), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, Color("#fff1d2"))
			x += width + 1
			continue
		if not atlas.has(key):
			continue
		var pressed := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) if key == "LMB" else Input.is_physical_key_pressed(CODES[key])
		var r: Array = atlas[key].frames["pressed" if pressed else "normal"].rect
		draw_texture_rect_region(SHEET, Rect2(x, 0, r[2], r[3]), Rect2(r[0], r[1], r[2], r[3]))
		x += r[2] + 1
