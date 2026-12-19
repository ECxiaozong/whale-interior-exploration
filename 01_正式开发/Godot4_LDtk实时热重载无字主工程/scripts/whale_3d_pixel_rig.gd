extends Node2D
## Local +X runs from the jaw hinge to the tail. Y is up, Z is port/starboard.
## Set the pose in radians (swim_phase) and camera in degrees. No internal clock.
## The output is centered on this node. Keep its transform at integer translation.

const Sculpt := preload("res://scripts/whale_3d_sculpt.gd")
const TOON := preload("res://scripts/whale_3d_toon.gdshader")
const INK := preload("res://scripts/whale_3d_outline.gdshader")
const Bones := preload("res://scripts/whale_3d_bones.gd")
enum { LIVING, WRAITH }
const BLUE := [Color("#0e1b31"), Color("#192e49"), Color("#21334f"),
	Color("#385073"), Color("#435c7f"), Color("#799cba")]
const PENS := [&"outline_col", &"deep_shade", &"body_dark", &"body_mid", &"body_lit", &"rim_light"]

@export_enum("Living", "Wraith") var mode: int = LIVING
@export var canvas_size := Vector2i(152, 96)
@export_range(1,6) var pixel_scale := 1
@export_range(-180,180) var yaw := 0.0
@export_range(-85,85) var pitch := 0.0
@export_range(-180,180) var roll := 0.0
@export_range(20,60) var fov := 32.0
@export var orthographic := true
@export var view_height := 96.0
@export var focus := Vector3(11.5, 3, 0)
@export_range(0,1) var gape := 0.0
@export var swim_phase := 0.0
@export_range(0,1.5) var spine_arch := 1.0
## Fold the rear body away from the lens for the 45-degree close-up.
@export_range(0,1) var turn := 0.0
@export_range(0,1) var fog := 0.0
@export_enum("Silhouette","Volume","Ramp","Finish") var stage := 3
@export var palette: Array[Color] = [BLUE[0], BLUE[1], BLUE[2], BLUE[3], BLUE[4], BLUE[5]]

# Mesh data is immutable. Share it between concurrent near/far passes.
static var _hulls := [null, null]
var viewport := SubViewport.new()
var camera := Camera3D.new()
var sprite := Sprite2D.new()
var _model := MeshInstance3D.new()
var _skin := ShaderMaterial.new()
var _ink := ShaderMaterial.new()
var _skeleton := Node3D.new()
var _jaw := Node3D.new()
var _bone_mat := ShaderMaterial.new()
var _last := []

func _ready() -> void:
	viewport.name = "WhalePass"
	viewport.own_world_3d = true
	viewport.disable_3d = false
	viewport.transparent_bg = true
	viewport.msaa_3d = Viewport.MSAA_DISABLED
	viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
	viewport.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(viewport)
	viewport.add_child(camera)
	camera.current = true
	viewport.add_child(_model)
	_skin.shader = TOON
	_skin.set_shader_parameter("eye_center",Sculpt.EYE)
	_ink.shader = INK
	sprite.light_mask = 0
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = viewport.get_texture()
	sprite.material = _ink
	add_child(sprite)
	_model.name = "BodyMesh"
	_model.material_override = _skin
	_model.extra_cull_margin = 130
	_skeleton.name = "SkeletonGroup"
	viewport.add_child(_skeleton)
	_jaw.name = "JawPivot"
	_jaw.position = Vector3(-2,0,0)
	_skeleton.add_child(_jaw)
	_bone_mat.shader = TOON
	_bone_mat.set_shader_parameter("bone",true)
	for lower in [false,true]:
		var part := MeshInstance3D.new()
		part.name = "Mandible" if lower else "CraniumAndSpine"
		part.mesh = Bones.new().build(lower)
		part.material_override = _bone_mat
		part.extra_cull_margin = 130
		if lower:
			_jaw.add_child(part)
			part.position = -_jaw.position
		else:
			_skeleton.add_child(part)
	apply_pose()

func _process(_dt: float) -> void:
	apply_pose()

func apply_pose() -> void:
	var pose := [canvas_size, yaw, pitch, roll, fov, orthographic, view_height,
		focus, gape, swim_phase, spine_arch, turn, fog, stage, palette, mode, pixel_scale]
	if pose == _last:
		return
	if _model.mesh == null or _skeleton.visible != (mode == WRAITH):
		var cached: WeakRef = _hulls[mode]
		_model.mesh = cached.get_ref() if cached != null else null
		if _model.mesh == null:
			_model.mesh = Sculpt.new().build(mode == LIVING)
			_hulls[mode] = weakref(_model.mesh)
	_last = pose.duplicate(true)
	viewport.size = canvas_size
	sprite.scale = Vector2.ONE * pixel_scale
	viewport.render_target_update_mode = SubViewport.UPDATE_ONCE
	var orbit := Basis(Vector3.UP, deg_to_rad(yaw)) * Basis(Vector3.RIGHT, -deg_to_rad(pitch)) * Basis(Vector3.BACK, deg_to_rad(roll))
	var distance := view_height * 0.5 / tan(deg_to_rad(fov) * 0.5)
	camera.transform = Transform3D(orbit, focus + orbit.z * (160.0 if orthographic else distance))
	camera.projection = Camera3D.PROJECTION_ORTHOGONAL if orthographic else Camera3D.PROJECTION_PERSPECTIVE
	camera.size = view_height
	camera.fov = fov
	camera.near = 2.0
	camera.far = 600.0
	var opening := clampf(gape,0,1)
	_jaw.rotation.z = deg_to_rad(52.0)*opening
	_skeleton.visible = mode == WRAITH
	_skin.set_shader_parameter("gape",opening)
	for mat in [_skin,_bone_mat]:
		mat.set_shader_parameter("turn",turn)
		mat.set_shader_parameter("fog",fog)
		mat.set_shader_parameter("focus_depth",distance if not orthographic else 160.0)
		mat.set_shader_parameter("phase",swim_phase)
		mat.set_shader_parameter("arch",spine_arch)
		mat.set_shader_parameter("stage",stage)
	for mat in [_skin,_ink]:
		mat.set_shader_parameter("wraith",mode == WRAITH)
	_ink.set_shader_parameter("phase",swim_phase)
	_ink.set_shader_parameter("stage", stage)
	for i in PENS.size():
		_ink.set_shader_parameter(PENS[i], palette[i] if i < palette.size() else BLUE[i])
