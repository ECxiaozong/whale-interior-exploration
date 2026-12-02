extends "res://scripts/room.gd"

const SPIRITS := [
	preload("res://assets/npc/spirits_and_skeletons/shrimp_spirit.tres"),
	preload("res://assets/npc/spirits_and_skeletons/puffer_spirit.tres"),
	preload("res://assets/npc/spirits_and_skeletons/octopus_spirit.tres")]
# The middle parallax plate briefly recalls each chamber on the way back.
const MEMORIES := [
	preload("res://assets/environment/parallax/act5_brain/bg_mid.png"),
	preload("res://assets/environment/parallax/act4_heart/bg_mid.png"),
	preload("res://assets/environment/parallax/act3_lung/bg_mid.png"),
	preload("res://assets/environment/parallax/act2_stomach/bg_mid.png"),
	preload("res://assets/environment/parallax/act1_mouth/bg_mid.png")]
const BOUNDARIES := [0,176,330,480,745,1056]
const CROSSINGS := [164, 400, 792]
var holds := 0
var broken_teeth := false
var checkpoint_holds := 0
var apparition: AnimatedSprite2D

func _physics_process(dt: float) -> void:
	super(dt)
	var x := clampf(player.position.x, 0, width-1)
	for i in MEMORIES.size():
		if x < BOUNDARIES[i+1]:
			$Memory.position = $Camera.position
			$Memory.texture = MEMORIES[i]
			$Memory.modulate.a = 0.68 * smoothstep(0,32,minf(x-BOUNDARIES[i],BOUNDARIES[i+1]-x))
			break
	if holds < CROSSINGS.size() and player.position.x >= CROSSINGS[holds]:
		$WhaleGhost.hold_boss()
		if is_instance_valid(apparition):
			apparition.queue_free()
		apparition = AnimatedSprite2D.new()
		apparition.sprite_frames = SPIRITS[holds]
		apparition.position = Vector2(28, -10)
		apparition.z_index = 7
		$WhaleGhost.add_child(apparition)
		apparition.play(&"hold_boss")
		holds += 1
		message.emit("return.powers")
	if is_instance_valid(apparition) and $WhaleGhost.held_left <= 0:
		apparition.queue_free()

func _on_impact(target: Object, point: Vector2) -> void:
	super(target, point)
	if target == $Teeth and anchor_free and not broken_teeth:
		broken_teeth = true
		$Teeth.hide()
		$Teeth.collision_layer = 0
		FX.play(self, &"rock_shatter", point)
		_audio("teeth_snap")

func _finish_room() -> void:
	if broken_teeth and holds == 3:
		super()
	else:
		message.emit("return.exit")

func _on_altar(area: Area2D) -> void:
	checkpoint_holds = holds
	super(area)

func _reset_mechanisms() -> void:
	super()
	holds = 0
	broken_teeth = false
	$Teeth.show()
	$Teeth.collision_layer = 1
	$WhaleGhost.reset_chase(player.room_spawn)

func _restore_altar_gate() -> void:
	holds = checkpoint_holds
	$WhaleGhost.reset_chase(player.altar_spawn)

func snapshot(at_altar: bool) -> Dictionary:
	var state := super(at_altar)
	state["holds"] = holds
	return state

func restore(state: Dictionary, gathered: Array) -> void:
	super(state, gathered)
	holds = clampi(int(state.get("holds",0)), 0, 3)
	checkpoint_holds = holds
	$WhaleGhost.reset_chase(player.position)
