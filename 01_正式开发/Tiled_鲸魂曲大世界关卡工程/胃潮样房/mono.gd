extends RefCounted

static func attach(tree: SceneTree) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = 120
	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;
render_mode unshaded;
uniform sampler2D screen_texture : hint_screen_texture, repeat_disable, filter_nearest;
void fragment() {
	vec3 px = textureLod(screen_texture, SCREEN_UV, 0.0).rgb;
	float l = dot(px, vec3(0.299, 0.587, 0.114));
	COLOR = vec4(l,l,l,1.0);
}
"""
	var mat := ShaderMaterial.new()
	mat.shader = shader
	var filter := ColorRect.new()
	filter.material = mat
	filter.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(filter)
	tree.root.add_child(layer)
	filter.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	return layer
