shader_type spatial;
render_mode cull_disabled, specular_disabled;
uniform vec4 pigment : source_color = vec4(0.32,0.31,0.30,1.0);
uniform vec4 seam : source_color = vec4(0.18,0.20,0.21,1.0);
uniform float weave : hint_range(0.0,1.0) = 0.4;
uniform float pulse : hint_range(0.0,1.0) = 0.0;
uniform float flare : hint_range(0.0,1.0) = 0.0;
uniform float shield : hint_range(0.0,1.0) = 0.0;
uniform float shift : hint_range(0.0,1.0) = 0.0;
varying vec3 v_local;
float grain(vec2 p) { return fract(sin(dot(p,vec2(49.579,138.91))) * 9231.583); }
void vertex(){ v_local=VERTEX; }
void fragment(){
	float dry = grain(floor(UV*vec2(108.0,180.0)))*0.14;
	float paper = smoothstep(0.40,0.60,sin(UV.y*113.0+sin(UV.x*35.0))*0.5+0.5);
	float aging = smoothstep(0.24,0.78,0.5+0.5*sin(v_local.y*6.0+sin(v_local.x*9.0)*0.45));
	vec3 dusk=mix(pigment.rgb,seam.rgb,clamp(0.11+weave*(dry+paper*0.085+aging*0.18),0.0,1.0));
	ALBEDO = mix(dusk,dusk*0.60+vec3(0.035,0.052,0.052),shift*0.75);
	float edge=pow(1.0-max(0.0,abs(dot(normalize(NORMAL),normalize(VIEW)))),4.0);
	EMISSION=ALBEDO*0.085+vec3(0.34,0.24,0.21)*(flare*0.55 + pulse*0.15) + vec3(0.40,0.45,0.43)*shield*(0.12+0.43*edge)*(0.77+0.23*sin(TIME*6.0+v_local.y*7.0));
	ROUGHNESS=0.86;
}
void light(){
	float n=dot(NORMAL,LIGHT);
	float ink = 0.16 + smoothstep(-0.07,0.09,n)*0.41 + smoothstep(0.48,0.58,n)*0.34;
	DIFFUSE_LIGHT += ALBEDO*LIGHT_COLOR*ATTENUATION*ink/3.14159265;
}
