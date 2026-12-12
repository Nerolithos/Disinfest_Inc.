shader_type spatial;
render_mode unshaded, cull_disabled, blend_mix, depth_draw_never, fog_disabled;

// Authored cartoon sprites in world space. KIND 0 = warm petal,
// KIND 1 = delayed ink-smoke curl. No physics or persistent world change.
uniform int kind = 0;
varying vec3 data;

float h(vec2 p) {
	p=fract(p*vec2(.1031,.1030));
	p+=dot(p,p.yx+33.33);
	return fract((p.x+p.y)*p.x);
}
float n(vec2 p) {
	vec2 i=floor(p), f=fract(p);
	f=f*f*(3.-2.*f);
	return mix(mix(h(i),h(i+vec2(1,0)),f.x),mix(h(i+vec2(0,1)),h(i+vec2(1,1)),f.x),f.y);
}
void vertex() {
	data=INSTANCE_CUSTOM.rgb; // one age, variation and opacity per sprite
	vec3 size=vec3(length(MODEL_MATRIX[0].xyz),length(MODEL_MATRIX[1].xyz),length(MODEL_MATRIX[2].xyz));
	MODELVIEW_MATRIX=VIEW_MATRIX*mat4(INV_VIEW_MATRIX[0]*size.x,INV_VIEW_MATRIX[1]*size.y,
		INV_VIEW_MATRIX[2]*size.z,MODEL_MATRIX[3]);
}
void fragment(){
	float age=data.r, seed=data.g, strength=data.b;
	vec2 local=UV*2.-1.;
	float direction=seed*6.283185 + age*(kind==0 ? 1.8 : 1.24);
	vec2 p=mat2(vec2(cos(direction),sin(direction)),vec2(-sin(direction),cos(direction)))*local;
	vec2 flow=vec2(n(p*3.+seed*37.+age*.98),n(p*3.+seed*17.-age*.91));
	float grain=.60*n(p*4.9+flow*1.54+seed*19.3)+.28*n(p*9.1+flow*.63-age*.86)+.12*n(p*15.2);
	float curl=(grain-.49)*.52;
	float d=length(p*vec2(.96,1.0))+curl;
	float edge_fade=1.-smoothstep(.85,1.0,max(abs(local.x),abs(local.y)));
	float outer=(1.-smoothstep(.48,.91,d))*edge_fade;
	float pockets=smoothstep(.14,.77,grain);
	if (kind==0) {
		float bite=1.-smoothstep(.18,.55,d);
		vec3 red=vec3(.63,.035,.012);
		vec3 orange=vec3(1.0,.25,.036);
		vec3 honey=vec3(1.0,.70,.27);
		vec3 warm=mix(red,orange,smoothstep(.18,.68,pockets)*(.95-age*.43));
		warm=mix(warm,honey,max(0.,bite*(1.-age*1.42)));
		ALBEDO=warm;
		EMISSION=warm*max(0.,.78-age*.55);
		ALPHA=outer*(.52+pockets*.48)*strength;
	} else {
		float hollow=1.-smoothstep(.18,.89,d);
		vec3 edge=vec3(.151,.137,.128);
		vec3 inside=vec3(.065,.055,.051);
		vec3 vapor=mix(edge,inside,hollow*.60+.25*pockets);
		vapor=mix(vapor,vec3(.232,.142,.096),(1.-smoothstep(.00,.21,age))*.42);
		ALBEDO=vapor;
		ALPHA=outer*mix(.65,1.,pockets)*strength;
	}
}
