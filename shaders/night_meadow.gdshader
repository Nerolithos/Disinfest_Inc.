shader_type spatial;
render_mode cull_disabled, diffuse_lambert, specular_disabled;
global uniform vec3 iso_player_pos;

void vertex() {
	// The stem base is always pinned. In the same field the taller tips
	// follow a slower gust, opening locally when the player walks through.
	vec3 root = MODEL_MATRIX[3].xyz;
	float tip = smoothstep(0.0, 0.43, VERTEX.y);
	float breeze = sin(dot(root.xz, vec2(1.26, 0.78)) + TIME * 1.19)
		+ 0.39 * sin(dot(root.xz, vec2(2.91, -1.25)) + TIME * 2.44);
	vec2 gap = root.xz - iso_player_pos.xz;
	float part = (1.0 - smoothstep(0.16, 0.72, length(gap))) *
		(1.0 - smoothstep(0.4, 1.5, abs(root.y - iso_player_pos.y)));
	vec2 lean = vec2(0.043, -0.013) * breeze + gap / max(length(gap), 0.13) * part * 0.18;
	VERTEX += (transpose(mat3(MODEL_MATRIX)) * vec3(lean.x, 0.0, lean.y)) * (tip / max(0.09, dot(MODEL_MATRIX[0].xyz,MODEL_MATRIX[0].xyz)));
	VERTEX.y *= 1.0 - part * 0.66;
	NORMAL = normalize(mix(NORMAL, vec3(0.0, 1.0, 0.0), 0.68));
}

void fragment() {
	ALBEDO = COLOR.rgb;
	ROUGHNESS = 0.94;
	EMISSION = COLOR.rgb * 0.13;
}
