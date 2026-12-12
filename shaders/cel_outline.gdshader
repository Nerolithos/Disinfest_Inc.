shader_type spatial;
render_mode cull_front, unshaded, depth_draw_opaque;

// Inverted-hull hand-inked outline pass for unified cel-shaded silhouettes.
uniform vec4 outline_color : source_color = vec4(0.11, 0.09, 0.10, 1.0);
uniform float outline_width : hint_range(0.001, 0.04) = 0.0055;
uniform float distance_scale : hint_range(0.0, 1.0) = 0.35;

void vertex() {
	vec3 world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float dist = distance(CAMERA_POSITION_WORLD, world_pos);
	float w = outline_width * mix(1.0, clamp(dist * 0.22, 0.55, 2.2), distance_scale);
	VERTEX += NORMAL * w;
}

void fragment() {
	ALBEDO = outline_color.rgb;
}
