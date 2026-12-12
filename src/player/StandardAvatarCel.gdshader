shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_toon, specular_toon;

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

uniform float alpha_cutoff : hint_range(0.0, 1.0) = 0.5;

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
	if (tex.a * albedo_color.a < alpha_cutoff) { discard; }
	vec3 base = tex.rgb * albedo_color.rgb;
	// Subtle hand-painted grain (reduces flat plastic look)
	float g = (hash21(floor(FRAGCOORD.xy * 0.5)) - 0.5) * paper_grain;
	base = clamp(base + vec3(g), vec3(0.0), vec3(1.0));
	if (is_face_material) {
		// Roll off pale cheek highlights, not dark eye/lash or mouth details.
		// Keep a small warm/cool contrast so the face has form under white LEDs.
		float value = dot(base, vec3(0.2126, 0.7152, 0.0722));
		float highlight = smoothstep(0.30, 0.84, value);
		base *= mix(vec3(0.97), vec3(0.78, 0.71, 0.67), highlight);
	}
	ALBEDO = mix(base, vec3(0.90, 0.69, 0.59), hit_flash * 0.81);
	ROUGHNESS = 0.78;
	METALLIC = 0.0;
	EMISSION = base * (is_face_material ? 0.018 : 0.055) + emission_color.rgb * emission_energy + vec3(0.85, 0.35, 0.28) * hit_flash * 0.45;
}

void light() {
	float ndl = dot(NORMAL, LIGHT);
	// Soften face shading so anime nose/cheek shadows stay clean and readable
	float cut = is_face_material ? (shadow_cut - 0.045) : shadow_cut;
	float soft = is_face_material ? clamp(shadow_softness + 0.014, 0.045, 0.075) : shadow_softness;

	// Let clustered lamps extinguish at their radius; otherwise even a fully
	// occluded light left a rim and a diffuse floor on the whole avatar.
	float atten = max(ATTENUATION, 0.0);
	float lit_val = ndl * atten;

	float band1 = smoothstep(cut - soft, cut + soft, lit_val);
	float band2 = smoothstep(mid_cut - soft * 1.4, mid_cut + soft * 1.4, lit_val);

	vec3 toon_tint = mix(shadow_tint.rgb, midtone_tint.rgb, band1);
	toon_tint = mix(toon_tint, vec3(1.0), band2);

	vec3 light_tint = LIGHT_COLOR;
	// Shoulder roll-off preserves the drawn folds in white cloth outdoors.
	float diffuse_gain = 0.49;
	if (LIGHT_IS_DIRECTIONAL) {
		// Keep highlights legible on the white blouse in direct exterior sun.
		// Only the brightest albedo samples change; dark hair retains detail.
		diffuse_gain *= 1.0 - 0.36 * smoothstep(0.46,0.82,dot(ALBEDO,vec3(0.2126,0.7152,0.0722)));
	}
	light_tint /= 1.0 + 0.075 * light_tint;
	if (is_face_material) {
		light_tint = light_tint / (vec3(1.0) + 0.20 * light_tint);
		diffuse_gain = 0.43;
	}
	DIFFUSE_LIGHT += ALBEDO * toon_tint * light_tint * (0.32 + 0.60 * band1) * atten * diffuse_gain;

	// Crisp stylized specular (hair sheen / leather shoes / glasses) — controlled peak so never clips
	if (specular_strength > 0.001) {
		vec3 h = normalize(LIGHT + VIEW);
		float ndh = max(dot(NORMAL, h), 0.0);
		float spec = smoothstep(1.0 - specular_size, 1.0 - specular_size * 0.50, ndh);
		SPECULAR_LIGHT += light_tint * spec * specular_strength * (is_face_material ? 0.11 : 0.27) * band1 * atten;
	}

	// Painterly rim accent on lit silhouette edge
	if (rim_strength > 0.001) {
		float fresnel = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
		float rim = smoothstep(rim_threshold, rim_threshold + 0.12, fresnel) * band1;
		DIFFUSE_LIGHT += rim_color.rgb * rim * rim_strength * light_tint * atten * (is_face_material ? 0.12 : 0.40);
	}
}
