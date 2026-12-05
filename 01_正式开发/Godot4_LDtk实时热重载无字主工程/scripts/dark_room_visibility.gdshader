shader_type canvas_item;
render_mode unshaded;
uniform vec2 room_size;
uniform vec2 hero_center;
uniform float radius_px = 32.0;

void fragment() {
    float distance_px = distance(UV * room_size, hero_center);
    float darkness = smoothstep(radius_px - 3.0, radius_px, distance_px);
    COLOR = vec4(0.0, 0.0, 0.0, darkness);
}
