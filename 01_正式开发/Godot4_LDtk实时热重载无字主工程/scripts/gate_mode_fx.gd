extends RefCounted
## Tiled 的单选值。旧房继续按门的 momentary 和压板的 hold_seconds 判定。
const AUTO := "沿用旧配置"
const HELD := "持续门"
const TIMED := "限时门"
const PUZZLE := "解谜门"
const SHORTCUT := "永久捷径门"
const MODES := [AUTO, HELD, TIMED, PUZZLE, SHORTCUT]
const DEFAULTS := {"gate_mode": AUTO, "gate_seconds": 2.0}

static func momentary(gate: StaticBody2D, timed_targets: Dictionary) -> bool:
	var f: Dictionary = gate.get_meta("fields")
	var mode: String = f.get("gate_mode", AUTO)
	if mode != AUTO:
		return mode == HELD or mode == TIMED
	return f.get("momentary", false) or (int(f.requires_plates) > 0 and (
		timed_targets.has("gate:" + str(gate.get_meta("iid"))) or timed_targets.has("channel:" + str(f.channel))))

# 计时属于整扇门。只有所有必要信号同时有效过，才允许松板后倒数。
static func timed_signal(gate: StaticBody2D, enough: bool, dt: float) -> bool:
	var duration := float(gate.get_meta("fields").get("gate_seconds", DEFAULTS.gate_seconds))
	var left := duration if enough else maxf(0.0, float(gate.get_meta("gate_time_left", 0.0)) - dt)
	gate.set_meta("gate_time_left", left)
	return left > 0.0

static func record_key(room_id: String, fields: Dictionary) -> String:
	return str(fields.get("unlock_key", room_id + ":" + str(fields.channel)))

# 复用原图集的分段与透明边距，按门型各烘焙一次。原贴图仍供旧门、害羞门使用。
static var _sheets := {}
static func sheet_for(mode: String, base: Texture2D, origin: Vector2) -> Texture2D:
	if mode not in [TIMED, SHORTCUT] or DisplayServer.get_name() == "headless":
		return base
	if _sheets.has(mode):
		return _sheets[mode]
	var image := base.get_image()
	var start := Vector2i(origin)
	if mode == TIMED:
		var amber := {"c8fff4":"fff3b9", "48e6c8":"ffbf49", "1c8c7c":"c46b29", "286363":"804027"}
		for y in 32:
			for x in 16:
				var p := start + Vector2i(x, y)
				var color := image.get_pixelv(p)
				if color.a > 0.0 and amber.has(color.to_html(false)):
					image.set_pixelv(p, Color(amber[color.to_html(false)]))
	else:
		# 靛青石柱、双金线与菱形封印。伸缩段只复用上下两行。
		var palette := {"o":"11152b","d":"222442","m":"394369","l":"758bb0",
			"g":"da9540","h":"ffe49a","w":"fffada","v":"a891ff"}
		var rows := [
			"  oooooooooooo  ", " ogghhhgggghhgo ", "olmmmdmggmdmmmdo",
			"oggggghhhhgggggo", " ooddgmmmmgddoo ", "  ohglddddlgho  ",
			"  ogmldmmdlmgo  ", "  ogmdmllmdmgo  ", "  omldmggmdlmo  ",
			"  omldmggmdlmo  ", "  omldoggodlmo  ", "  omdoghhgodmo  ",
			"  odoghvvhgodo  ", "  ooghvwwvhgoo  ", "  oghvwwwwvhgo  ", "  ohlvwwwwvlho  "]
		for y in 32:
			var row: String = rows[mini(y, 31 - y)]
			for x in 16:
				var symbol := row[x]
				image.set_pixelv(start + Vector2i(x, y), Color(palette[symbol]) if palette.has(symbol) else Color.TRANSPARENT)
	_sheets[mode] = ImageTexture.create_from_image(image)
	return _sheets[mode]
