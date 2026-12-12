shader_type spatial;
render_mode cull_back, diffuse_toon, specular_disabled;
uniform sampler2D soil : source_color, repeat_enable, filter_linear_mipmap;
uniform sampler2D turf : source_color, repeat_enable, filter_linear_mipmap;
uniform float cell_size;
uniform bool grassy;
varying vec2 ground;
varying float local_z;

void vertex() {
	ground = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
	local_z = VERTEX.z;
}

void fragment() {
	// Conservatory beds have exposed soil on either side of a narrow turf
	// strip. Feather only the inward verge; the centre still matches its
	// actual footstep material and a shoe crossing onto soil hits bare earth.
	vec3 sand = texture(soil,ground * 0.57).rgb;
	vec3 leaf = texture(turf,ground * 0.57).rgb;
	float clumps = texture(turf,ground * 0.19).g;
	float distance_in = cell_size * 0.5 - abs(local_z);
	float edge = clamp(0.23 + 0.104*sin(ground.x*3.18+ground.y*1.79)
		+ 0.06*sin(ground.x*9.83) + 1.09*(clumps-0.22)+0.81*(sand.g-0.14),0.16,0.62);
	float roots = grassy ? smoothstep(0.0,0.24,distance_in) * smoothstep(edge-0.14,edge+0.16,distance_in) : 0.0;
	vec3 dry = sand * vec3(0.76,0.81,0.71);
	vec3 moss = mix(leaf, sand, 0.20) * vec3(0.87,0.79,0.75);
	ALBEDO = mix(dry,moss,roots);
	ROUGHNESS = 0.96;
}
