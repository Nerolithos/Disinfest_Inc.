shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

global uniform float iso_cutaway_enabled;
global uniform vec3 iso_player_pos;
global uniform vec3 iso_camera_pos;
varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
}

// Vertex RGB is explicitly linear. Alpha stores local face luminance, not opacity.
// In particular the opaque privacy panels never sample a room behind a wall.
void fragment() {
	// Keep upper blinds and clerestory strips from floating in the
	// tactical view where the supporting architecture is cut away.
	if (iso_cutaway_enabled > 0.5 && world_pos.y > iso_player_pos.y + 2.05) {
		vec2 sight = iso_player_pos.xz - iso_camera_pos.xz;
		vec2 to_part = world_pos.xz - iso_camera_pos.xz;
		float t = dot(to_part, sight) / max(dot(sight, sight), 0.001);
		if (t > 0.15 && t < 1.12 && length(to_part - sight * min(1.0,t)) < 4.4) {
			discard;
		}
	}
	vec3 coat = COLOR.rgb;
	float enamel = smoothstep(0.2, 0.9, COLOR.a);
	ALBEDO = coat;
	ROUGHNESS = mix(0.77, 0.33, enamel);
	SPECULAR = mix(0.30, 0.49, enamel);
	EMISSION = coat * COLOR.a;
}
