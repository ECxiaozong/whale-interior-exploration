shader_type canvas_item;
render_mode unshaded;
void fragment() {
    vec2 p = (UV - vec2(0.5)) * 2.0;
    float halo = pow(max(0.0, 1.0 - length(p)), 2.0);
    float core = 1.0 - smoothstep(0.12, 0.26, length(p));
    float pulse = 0.4 + 0.6 * (0.5 + 0.5 * sin(TIME * 3.14159265));
    COLOR = vec4(1.0, 0.78, 0.4, (halo * 0.5 + core * 0.5) * pulse);
}
