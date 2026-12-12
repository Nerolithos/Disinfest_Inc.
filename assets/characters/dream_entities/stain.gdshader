shader_type spatial;
render_mode unshaded,cull_disabled,depth_draw_never,shadows_disabled;
uniform float progress : hint_range(0.0,1.0) = 0.0;
uniform float pattern = 0.0;
uniform float linger = 0.0;
void fragment(){
	vec2 p=(UV-0.5)*2.0;
	float d=length(p);
	float a=atan(p.x,-p.y);
	float fogged=0.065+0.052*sin(TIME*4.1);
	float inside=(1.0-smoothstep(0.975,1.0,d));
	float outside=smoothstep(0.87,0.935,d);
	float ink=(0.56*inside*outside+inside*fogged);
	if (pattern>0.5 && pattern<1.5) {
		float cut=(1.0-smoothstep(0.84,0.87,abs(a)));
		float lip=(1.0-smoothstep(0.045,0.066,abs(abs(a)-0.82)))*0.27;
		ink=(ink*cut+inside*lip)*smoothstep(0.11,0.19,d);
	}
	if (pattern>1.5) {
		float q = mix(progress,linger,step(0.001,linger));
		float marking=(1.0-smoothstep(0.963,0.990,d))*max(0.0,sin(a*20.0+0.7))*smoothstep(0.78,0.91,d);
		ink=(0.38*inside*outside+0.32*marking+0.52*(1.0-smoothstep(0.018,0.055,abs(d-q)))*inside)*max(0.15,1.0-linger*0.67);
	}
	ALBEDO=mix(vec3(0.66,0.48,0.43),vec3(0.81,0.67,0.54),progress*0.77);
	ALPHA=clamp(ink,0.0,0.66);
}
