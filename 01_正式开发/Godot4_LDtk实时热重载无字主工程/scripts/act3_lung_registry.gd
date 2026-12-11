extends RefCounted

const MODULES := {
	"Act3FogBreath": preload("res://scripts/act3_lung_fog_fx.gd"),
	"Act3PufferShrine": preload("res://scripts/act3_puffer_shrine_fx.gd"),
	"Act3LungFan": preload("res://scripts/act3_wind_fan_fx.gd"),
	"Act3WindJelly": preload("res://scripts/act3_wind_jelly_fx.gd"),
	"Act3SlowGate": preload("res://scripts/act3_slow_gate_fx.gd"),
	"Act3Seesaw": preload("res://scripts/act3_seesaw_fx.gd"),
	"Act3MirrorV14": preload("res://scripts/act3_mirror_v14_fx.gd"),
	"Act3JellyBoss": preload("res://scripts/act3_jelly_boss_fx.gd"),
}

# The room centers the returned node on pos. Controllers using room coordinates set room_space.
static func spawn(kind: String, room: Node2D, player: Node2D, pos: Vector2, size: Vector2, f: Dictionary) -> Node2D:
	if not MODULES.has(kind):
		return Node2D.new()
	return MODULES[kind].configure(pos, size, f, player, room)
