shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
// Small, bounded footprint of the casement on the interior floor only.
// The beam is transparent, never the wall. Existing opaque props occlude it.
uniform float panes = 4.0;
uniform float slant = .08;
uniform float dusk = .0;
uniform float louvers = .19;

void fragment(){
	float x = UV.x + (UV.y-.5)*slant;
	float y = UV.y;
	float width = .428;
	float aa = .011+.034*y;
	float glass = 1.-smoothstep(width-aa,width+aa,abs(x-.5));
	glass *= smoothstep(.071,.17,y)*(1.-smoothstep(.78,.98,y));
	float sash = abs(fract((x-.5)/(2.*width)*panes+.5*panes)-.5);
	glass *= mix(.34,1.,1.-smoothstep(.39,.50,sash));
	glass *= mix(.24,1.,smoothstep(.009,.049,abs(y-.56)));
	float slots = smoothstep(.25,.6,.5+.5*sin(118.*y));
	glass *= 1.-.51*slots*smoothstep(.86-louvers,.86-louvers+.07,y);
	ALBEDO = mix(vec3(.079,.162,.206),vec3(.23,.153,.065),dusk);
	ALPHA = glass*.37;
}

