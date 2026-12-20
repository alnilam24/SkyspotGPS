shader_type spatial;
// Inverted hull outline: drawn on a copy of the mesh with smoothed normals, pushed outwards.
render_mode unshaded, cull_front, depth_draw_opaque, fog_disabled;

uniform vec4 color : source_color = vec4(0.18, 0.27, 0.31, 1.0);

void fragment() {
	ALBEDO = color.rgb;
}
