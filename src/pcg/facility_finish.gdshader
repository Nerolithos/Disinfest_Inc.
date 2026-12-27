shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
uniform vec4 finish : source_color = vec4(.4,.49,.47,1.);
uniform float metalness = .25;
uniform float roughness = .6;
uniform float wear_scale = 1.0;
uniform float active_glow = 0.0;
varying vec3 part_pos;
float hash3(vec3 p) {
	p = fract(p * .1031);
	p += dot(p, p.yzx + 33.33);
	return fract((p.x + p.y) * p.z);
}
float ink_noise(vec3 p) {
	vec3 i = floor(p), f = fract(p);
	f = f*f*(3.0-2.0*f);
	float a = mix(hash3(i),hash3(i+vec3(1,0,0)),f.x);
	float b = mix(hash3(i+vec3(0,1,0)),hash3(i+vec3(1,1,0)),f.x);
	float c = mix(hash3(i+vec3(0,0,1)),hash3(i+vec3(1,0,1)),f.x);
	float d = mix(hash3(i+vec3(0,1,1)),hash3(i+vec3(1,1,1)),f.x);
	return mix(mix(a,b,f.y),mix(c,d,f.y),f.z);
}
void vertex() {
	part_pos = VERTEX;
}
void fragment() {
	float mottled = ink_noise(part_pos * 9.0);
	float speckle = ink_noise(part_pos * 128.0);
	float stain = smoothstep(.62,.84,ink_noise(part_pos*vec3(16.,1.75,14.)));
	float brushed = ink_noise(part_pos*vec3(97.,2.4,71.));
	float grain = (mottled-.5)*.22+(speckle-.5)*.12 + (brushed-.5)*.095 - stain*.17;
	ALBEDO = finish.rgb * (1.0+grain*wear_scale);
	ROUGHNESS = clamp(roughness +(speckle-.44)*.16*wear_scale,.25,.95);
	METALLIC = metalness;
	EMISSION = finish.rgb * active_glow * (0.946 + 0.054*sin(TIME*2.2 + part_pos.y*7.0));
}
