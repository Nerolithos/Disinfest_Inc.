shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 alloy_color : source_color = vec4(.48,.48,.45,1.0);
uniform float alloy_metallic = 0.63;
uniform float alloy_roughness = 0.37;
uniform float satin_axis = 0.0;
varying vec3 local_pos;
void vertex() {
	local_pos = VERTEX;
}
float hash(vec2 p) {
	return fract(sin(dot(p,vec2(127.1,311.7)))*43758.5453);
}
void fragment() {
	vec2 uv = mix(local_pos.xy, local_pos.zy, satin_axis);
	float band = sin(uv.x * 61.0 + sin(uv.y * 0.8) * 0.32);
	float streaks = hash(vec2(floor(uv.x * 640.0), floor(uv.y * 7.0)));
	float tiny = hash(floor(uv * vec2(813.0, 490.0)));
	float wash = sin(uv.y * 5.0 + sin(uv.x * 3.7) * 0.6) * 0.025;
	ALBEDO = alloy_color.rgb * (0.94 + band * 0.041 + streaks * 0.067 + tiny * 0.036 + wash);
	METALLIC = alloy_metallic;
	ROUGHNESS = clamp(alloy_roughness + band * 0.048 + streaks * 0.06, 0.16, 0.85);
}

