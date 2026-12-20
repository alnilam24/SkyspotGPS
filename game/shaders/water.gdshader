shader_type spatial;
// Calm low-poly-friendly ocean: two scrolling wave normals, fresnel tint, soft sparkle.
render_mode blend_mix, cull_disabled, depth_draw_opaque;

uniform vec4 deep : source_color = vec4(0.25, 0.56, 0.63, 1.0);
uniform vec4 shallow : source_color = vec4(0.5, 0.83, 0.8, 1.0);
uniform vec4 foam : source_color = vec4(1.0, 0.97, 0.92, 1.0);

varying vec3 wpos;

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = wpos.xz;
	float t = TIME;
	float w1 = sin(p.x * 0.031 + t * 0.9) * cos(p.y * 0.027 - t * 0.7);
	float w2 = sin(p.x * 0.11 - p.y * 0.09 + t * 1.7) * 0.5;
	vec3 n = normalize(vec3(w1 * 0.08 + w2 * 0.04, 1.0, cos(p.x * 0.02 - t * 0.5) * 0.06 + w2 * 0.03));
	NORMAL = (VIEW_MATRIX * vec4(n, 0.0)).xyz;
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 col = mix(deep.rgb, shallow.rgb, 0.35 + 0.25 * w1);
	col = mix(col, foam.rgb * 0.9, fres * 0.35);
	ALBEDO = col;
	ALPHA = 0.86;
	ROUGHNESS = 0.18;
	SPECULAR = 0.55;
}
