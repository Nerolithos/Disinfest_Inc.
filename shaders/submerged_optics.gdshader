shader_type canvas_item;
render_mode unshaded;
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform float depth_amount : hint_range(0.,1.) = 0.0;
uniform float danger : hint_range(0.,1.) = 0.0;

// Keep one screen fetch. This is a weak lens and soft absorption, not chromatic
// offset across multiple samples (which hurts clarity and doubles bandwidth).
void fragment() {
	vec2 p=SCREEN_UV;
	float bands=sin(p.y*15.+TIME*1.24+.42*sin(p.x*8.-TIME*.62));
	float lateral=sin(p.x*15.+p.y*5.-TIME*.91);
	vec2 tremor=vec2(bands*lateral,sin(p.x*18.+p.y*10.-TIME*1.36))*.00175*depth_amount;
	vec3 base=texture(scene,clamp(p+tremor,vec2(.001),vec2(.999))).rgb;
	vec3 transmission=exp(-depth_amount*vec3(.57,.26,.18));
	vec3 suspended=vec3(.012,.044,.051)*depth_amount;
	float vignette=smoothstep(.24,.72,length((p-.5)*vec2(1.11,.80)));
	vec3 final=base*transmission+suspended;
	final*=1.-(.22*depth_amount+.35*danger*(.86+.14*sin(TIME*4.0)))*vignette;
	COLOR=vec4(final,1.);
}
