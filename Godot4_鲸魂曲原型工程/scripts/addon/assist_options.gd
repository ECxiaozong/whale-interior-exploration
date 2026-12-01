extends VBoxContainer

const SWITCHES := ["single_stick", "extra_hearts", "acid_safe", "high_contrast", "captions", "timer_hud"]
@onready var assist = get_node("/root/AccessibilityManager")

func populate(ui: Control) -> void:
	var speed := OptionButton.new()
	for tier in assist.SPEEDS:
		speed.add_item("%s   %d%%" % [ui.localize("assist.speed"), tier], tier)
	speed.select(speed.get_item_index(assist.speed_percent))
	speed.item_selected.connect(func(i): assist.configure({"speed_percent": speed.get_item_id(i)}))
	add_child(speed)
	for key in SWITCHES:
		var toggle := CheckButton.new()
		toggle.name = key
		toggle.text = ui.localize("assist." + key)
		toggle.button_pressed = assist.get(key)
		toggle.toggled.connect(_apply_value.bind(key))
		add_child(toggle)
	for key in ["flash_reduction", "hitstop_reduction"]:
		_add_reduction(key, ui.localize("assist." + key))

func _apply_value(value: Variant, key: String) -> void:
	var change := {}
	change[key] = value
	assist.configure(change)

func _add_reduction(key: String, title: String) -> void:
	var value := int(assist.get(key))
	var label := Label.new()
	label.text = "%s   %d%%" % [title, value]
	add_child(label)
	var slider := HSlider.new()
	slider.max_value = 100
	slider.step = 1
	slider.value = value
	slider.value_changed.connect(func(v):
		label.text = "%s   %d%%" % [title, int(v)]
		_apply_value(int(v), key)
	)
	add_child(slider)
