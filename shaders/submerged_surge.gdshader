shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform float advance = 0.0;
varying vec2 foam_uv;

void vertex() {
	foam_uv=UV;
	float travel=advance*2.8+TIME*.67;
	float surge=sin(UV.x*12.5+travel)+.45*sin(UV.x*26.0-travel*1.43);
	VERTEX.y+=surge*(.035+.13*pow(UV.y,3.))*(1.-advance*.7);
	VERTEX.z+=.11*sin(UV.x*8.0-travel)*pow(UV.y,2.);
}

void fragment() {
	vec2 uv=foam_uv;
	float wind=sin(uv.x*18.0+uv.y*9.0+TIME*6.0);
	float chop=sin(uv.x*47.0-uv.y*22.0+TIME*4.1)*.028+wind*.06;
	float lip=1.-smoothstep(.035,.134,abs(uv.y-.82+chop));
	float tendril=.1*(1.-smoothstep(.08,.21,abs(sin(uv.x*28.0+uv.y*15.0-TIME*7.0))));
	float side=smoothstep(0.,.07,uv.x)*(1.-smoothstep(.93,1.,uv.x));
	float body=smoothstep(.03,.45,uv.y)*(1.-smoothstep(.81,1.,uv.y+chop));
	ALBEDO=mix(vec3(.18,.46,.50),vec3(.77,.93,.87),clamp(lip*.83+tendril*.98,0.,1.));
	ALPHA=side*(body*.50+lip*.39+tendril*.37)*(1.-smoothstep(.71,1.,advance));
}
