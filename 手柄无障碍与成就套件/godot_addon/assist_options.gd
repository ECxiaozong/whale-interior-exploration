extends VBoxContainer
## Embeddable focusable controls. Add this list inside the host pause menu.
const SWITCHES := {
	"single_stick": "单摇杆瞄准 / Single-stick aim",
	"extra_hearts": "五颗心 / Five hearts",
	"acid_safe": "胃酸无伤 / Acid immunity",
	"high_contrast": "墙面纹样 / Wall patterns",
	"captions": "声音字幕 / Sound captions"
}

func _ready() -> void:
	process_mode = PROCESS_MODE_ALWAYS
	var assist := get_node("/root/WRAssist")
	var speed := OptionButton.new()
	for tier in [70, 80, 90, 100]:
		speed.add_item("游戏速度 / Game speed   %d%%" % tier, tier)
	speed.select(speed.get_item_index(assist.get("speed_percent")))
	speed.item_selected.connect(func(i): assist.call("configure", {"speed_percent": speed.get_item_id(i)}))
	add_child(speed)
	for key in SWITCHES:
		var toggle := CheckButton.new()
		toggle.text = SWITCHES[key]
		toggle.button_pressed = assist.get(key)
		toggle.toggled.connect(_apply_value.bind(assist, key))
		add_child(toggle)
	_add_reduction(assist, "flash_reduction", "减弱闪白 / Flash reduction")
	_add_reduction(assist, "hitstop_reduction", "减弱顿帧 / Hitstop reduction")

func _apply_value(value: Variant, assist: Node, key: String) -> void:
	var change := {}
	change[key] = value
	assist.call("configure", change)

func _add_reduction(assist: Node, key: String, title: String) -> void:
	var value := int(assist.get(key))
	var label := Label.new()
	label.text = "%s   %d%%" % [title, value]
	add_child(label)
	var slider := HSlider.new()
	slider.min_value = 0
	slider.max_value = 100
	slider.step = 1
	slider.value = value
	slider.value_changed.connect(func(v):
		label.text = "%s   %d%%" % [title, int(v)]
		_apply_value(int(v), assist, key)
	)
	add_child(slider)

func focus_first() -> void:
	if get_child_count():
		(get_child(0) as Control).grab_focus()
