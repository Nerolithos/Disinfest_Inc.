shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_toon, specular_toon;

// Weighty hand-painted architectural cel shader with PBR texture support
// AND dynamic roof/wall cutaway for Tactical Isometric camera mode.

global uniform float iso_cutaway_enabled;
global uniform vec3 iso_player_pos;
global uniform vec3 iso_camera_pos;
global uniform float awareness_flicker;

uniform vec4 albedo_color : source_color = vec4(0.84, 0.83, 0.80, 1.0);
uniform sampler2D albedo_texture : source_color, hint_default_white;
uniform sampler2D normal_texture : hint_normal;
uniform sampler2D roughness_texture : hint_default_white;
uniform float normal_strength : hint_range(0.0, 2.0) = 0.65;
uniform vec2 uv_scale = vec2(1.0, 1.0);
uniform bool use_triplanar = false;

uniform vec4 shadow_tint : source_color = vec4(0.32, 0.34, 0.40, 1.0);
uniform vec4 midtone_tint : source_color = vec4(0.76, 0.77, 0.78, 1.0);
uniform float cel_bands : hint_range(2.0, 5.0) = 3.0;
uniform float band_softness : hint_range(0.01, 0.35) = 0.16;
uniform float polish : hint_range(0.0, 1.0) = 0.0;
uniform float carpet_nap : hint_range(0.0, 1.0) = 0.0;
uniform float brush_grain : hint_range(0.0, 0.15) = 0.012;
uniform float ao_floor_darkening : hint_range(0.0, 0.5) = 0.16;
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy : hint_range(0.0, 4.0) = 0.0;

// Isometric camera dynamic occlusion hiding
uniform bool is_cutaway_roof = false;
uniform bool is_cutaway_wall = false;
uniform float cutaway_height = 2.05;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

vec4 triplanar_sample(sampler2D tex, vec3 pos, vec3 norm, vec2 sc) {
	vec3 blend = abs(norm);
	blend = max(blend - 0.2, 0.0001);
	blend /= (blend.x + blend.y + blend.z);
	vec4 cx = texture(tex, pos.zy * sc);
	vec4 cy = texture(tex, pos.xz * sc);
	vec4 cz = texture(tex, pos.xy * sc);
	return cx * blend.x + cy * blend.y + cz * blend.z;
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	// Dynamic isometric cutaway: hide roofs completely and cut foreground upper walls
	// between camera and player while preserving floor-level sightlines & Fog-of-War.
	if (iso_cutaway_enabled > 0.5) {
		if (is_cutaway_roof) {
			discard;
		}
		if (is_cutaway_wall && v_world_pos.y > iso_player_pos.y + cutaway_height) {
			vec2 cam_to_p = iso_player_pos.xz - iso_camera_pos.xz;
			vec2 cam_to_w = v_world_pos.xz - iso_camera_pos.xz;
			float len_sq = max(dot(cam_to_p, cam_to_p), 0.001);
			float proj = dot(cam_to_w, cam_to_p) / len_sq;
			if (proj > 0.15 && proj < 1.12) {
				vec2 closest = iso_camera_pos.xz + cam_to_p * clamp(proj, 0.0, 1.0);
				float d = length(v_world_pos.xz - closest);
				if (d < 4.4) {
					discard;
				}
			}
		}
	}

	vec4 tex_albedo;
	float rough_val;
	if (use_triplanar) {
		tex_albedo = triplanar_sample(albedo_texture, v_world_pos, v_world_normal, uv_scale);
		rough_val = triplanar_sample(roughness_texture, v_world_pos, v_world_normal, uv_scale).r;
	} else {
		vec2 u = UV * uv_scale;
		tex_albedo = texture(albedo_texture, u);
		rough_val = texture(roughness_texture, u).r;
		NORMAL_MAP = texture(normal_texture, u).rgb;
		NORMAL_MAP_DEPTH = normal_strength;
	}

	// Hand-painted surface grain & subtle floor-contact ambient darkening
	float g = (hash21(floor(v_world_pos.xz * 22.0 + v_world_pos.y * 17.0)) - 0.5) * brush_grain;
	float floor_ao = mix(1.0 - ao_floor_darkening, 1.0, clamp(v_world_pos.y * 1.4, 0.0, 1.0));

	// Texture-authoring contrast is too harsh on wool in unlit rooms.
	// A little diffuse pile scatter leaves the feet visible against it.
	vec3 dye = tex_albedo.rgb * albedo_color.rgb;
	vec3 col = (dye + carpet_nap * (sqrt(max(dye, vec3(0.0))) * 0.26 + vec3(0.009,0.013,0.014))) * floor_ao;
	col += vec3(g) * (1.0 - 0.75 * carpet_nap);
	ALBEDO = clamp(col, vec3(0.0), vec3(1.0));
	float dry = clamp(rough_val * 0.85 + 0.15, 0.15, 0.98);
	ROUGHNESS = mix(dry, 0.13 + 0.21 * rough_val, polish);
	METALLIC = 0.05;

	float flicker_mod = 1.0 - awareness_flicker * 0.25 * step(0.5, fract(TIME * 11.0));
	EMISSION = emission_color.rgb * emission_energy * flicker_mod;
}

void light() {
	float ndl = max(dot(NORMAL, LIGHT), 0.0);
	float intensity = ndl * ATTENUATION;

	// Quantize into rich illustration bands with slight smooth edge
	float scaled = intensity * cel_bands;
	float band_idx = floor(scaled);
	float frac = smoothstep(0.5 - band_softness, 0.5 + band_softness, fract(scaled));
	float quantized = clamp((band_idx + frac) / cel_bands, 0.0, 1.0);

	// Broad wall washes retain an illustrated core without leaving a stamped
	// hard circle on otherwise matte plaster.
	float grazing = 1.0 - abs(v_world_normal.y);
	quantized = mix(quantized, intensity, 0.68 * grazing);
	vec3 tint = mix(shadow_tint.rgb, midtone_tint.rgb, smoothstep(0.0, 0.45, quantized));
	tint = mix(tint, vec3(1.0), smoothstep(0.45, 0.92, quantized));

	// Godot already multiplies DIFFUSE_LIGHT by ALBEDO. Doubling the
	// texture here crushed dark finishes and erased the practical light pools.
	DIFFUSE_LIGHT += tint * LIGHT_COLOR * (0.56 * intensity + 0.44 * quantized) * 0.63;

	// Subtle soft sheen only on genuinely glossy surfaces (marble/metal), never circular spots on matte walls
	vec3 h = normalize(LIGHT + VIEW);
	float ndh = max(dot(NORMAL, h), 0.0);
	float gloss = clamp(1.0 - ROUGHNESS, 0.0, 1.0);
	float spec_soft = pow(ndh, mix(14.0, 48.0, gloss)) * gloss * gloss * 0.14 * ATTENUATION;
	SPECULAR_LIGHT += LIGHT_COLOR * spec_soft;
}
