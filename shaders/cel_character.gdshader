shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// Japanese painterly cel shader for characters, hair, clothing, and eldritch entities.
uniform vec4 albedo_color : source_color = vec4(1.0, 1.0, 1.0, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform vec4 shadow_tint : source_color = vec4(0.48, 0.40, 0.46, 1.0);
uniform vec4 midtone_tint : source_color = vec4(0.84, 0.78, 0.77, 1.0);
uniform vec4 rim_color : source_color = vec4(0.95, 0.89, 0.82, 1.0);
uniform float rim_strength : hint_range(0.0, 1.5) = 0.28;
uniform float rim_threshold : hint_range(0.1, 0.95) = 0.62;
uniform float shadow_cut : hint_range(-0.5, 0.6) = 0.08;
uniform float shadow_softness : hint_range(0.005, 0.25) = 0.045;
uniform float mid_cut : hint_range(0.1, 0.9) = 0.52;
uniform float specular_strength : hint_range(0.0, 1.0) = 0.18;
uniform float specular_size : hint_range(0.01, 0.6) = 0.14;
uniform float paper_grain : hint_range(0.0, 0.12) = 0.025;
uniform float hit_flash : hint_range(0.0, 1.0) = 0.0;
uniform bool is_face_material = false;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 3.0) = 0.0;

varying vec3 v_world_pos;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
	return fract(p.x * p.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec4 tex = texture(albedo_texture, UV);
	vec3 base = tex.rgb * albedo_color.rgb;
	// Subtle hand-painted grain (reduces flat plastic look)
	float g = (hash21(floor(FRAGCOORD.xy * 0.5)) - 0.5) * paper_grain;
	base = clamp(base + vec3(g), vec3(0.0), vec3(1.0));
	ALBEDO = mix(base, vec3(0.96, 0.84, 0.78), hit_flash);
	ROUGHNESS = 0.78;
	METALLIC = 0.0;
	EMISSION = emission_color.rgb * emission_energy + vec3(0.85, 0.35, 0.28) * hit_flash * 0.45;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Soften face shading so anime nose/cheek shadows stay clean and readable
	float cut = is_face_material ? (shadow_cut - 0.14) : shadow_cut;
	float soft = is_face_material ? max(shadow_softness, 0.09) : shadow_softness;

	float atten = ATTENUATION;
	float lit_val = ndl * atten;

	float band1 = smoothstep(cut - soft, cut + soft, lit_val);
	float band2 = smoothstep(mid_cut - soft * 1.4, mid_cut + soft * 1.4, lit_val);

	vec3 toon_tint = mix(shadow_tint.rgb, midtone_tint.rgb, band1);
	toon_tint = mix(toon_tint, vec3(1.0), band2);

	DIFFUSE_LIGHT += ALBEDO * toon_tint * LIGHT_COLOR * (0.36 + 0.56 * band1) * max(atten, 0.25) * 0.50;

	// Crisp stylized specular (hair sheen / leather shoes / glasses) — controlled peak so never clips
	if (specular_strength > 0.001) {
		vec3 h = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, h), 0.0);
		float spec = smoothstep(1.0 - specular_size, 1.0 - specular_size * 0.50, ndh);
		SPECULAR_LIGHT += LIGHT_COLOR * spec * specular_strength * 0.42 * band1 * atten;
	}

	// Painterly rim accent on lit silhouette edge
	if (rim_strength > 0.001) {
		float fresnel = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float rim = smoothstep(rim_threshold, rim_threshold + 0.12, fresnel) * band1;
		DIFFUSE_LIGHT += rim_color.rgb * rim * rim_strength * LIGHT_COLOR * 0.5;
	}
}
