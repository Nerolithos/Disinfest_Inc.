shader_type spatial;
render_mode unshaded, fog_disabled, cull_disabled, depth_draw_never, depth_test_disabled, shadows_disabled;

// Compatibility / WebGL 2. A cross-shaped scene wash and a five-point
// depth stencil. No normal/roughness buffer, mip chain or history texture.
uniform sampler2D scene : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D z_tex : hint_depth_texture, repeat_disable, filter_nearest;
const vec3 LUMA = vec3(.2126, .7152, .0722);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

float paper_hash(vec2 p) {
	vec3 h = fract(p.xyx * vec3(.1031,.1030,.0973));
	h += dot(h,h.yzx+33.33);
	return fract((h.x+h.y)*h.z);
}

float grain(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(paper_hash(i), paper_hash(i+vec2(1,0)),f.x),
			mix(paper_hash(i+vec2(0,1)), paper_hash(i+vec2(1)),f.x),f.y)-.5;
}

void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 px = 1.0 / VIEWPORT_SIZE;
	vec3 raw = textureLod(scene,uv,0.).rgb;
	float z = textureLod(z_tex,uv,0.).r;
	float l = textureLod(z_tex,uv-vec2(px.x,0.),0.).r;
	float r = textureLod(z_tex,uv+vec2(px.x,0.),0.).r;
	float t = textureLod(z_tex,uv-vec2(0.,px.y),0.).r;
	float b = textureLod(z_tex,uv+vec2(0.,px.y),0.).r;
	// Second differences cancel slopes on oblique floors. A stroke hugs the
	// near side of a depth break and never bridges a gap in a dark room.
	vec2 curve = vec2(2.*z-l-r, 2.*z-t-b);
	float jump = max(curve.x,curve.y) / max(z,.00045);
	float edge = smoothstep(.008,.054,jump);
	// Soften isolated fabric speckles before painting tone steps. Never
	// wash across a silhouette, a light source or a high contrast trim.
	vec2 g = px*.66;
	vec3 c = textureLod(scene,uv+g,0.).rgb + textureLod(scene,uv-g,0.).rgb;
	c += textureLod(scene,uv+vec2(g.x,-g.y),0.).rgb + textureLod(scene,uv+vec2(-g.x,g.y),0.).rgb;
	c *= .25;
	float dz = max(abs(curve.x),abs(curve.y)) / max(z,.00045);
	float soften = (1.-smoothstep(.01,.04,dz))*(1.-smoothstep(.07,.18,abs(dot(raw-c,LUMA))));
	vec3 color = mix(raw,c,.89*soften);
	vec3 base = OUTPUT_IS_SRGB ? max(color,vec3(0.)) : sqrt(max(color,vec3(0.)));
	float y = dot(base,LUMA);
	float detail = smoothstep(.058,.155,length(vec2(dFdx(y),dFdy(y))));
	// Reconstruct the position only once, with OpenGL's [-1,1] clip range.
	// Project it on a slanted plane for quiet, stable brush fibres.
	vec3 ndc = vec3(uv*2.-1.,OUTPUT_IS_SRGB ? z*2.-1. : z);
	vec4 view = INV_PROJECTION_MATRIX*vec4(ndc,1.);
	vec3 p = (INV_VIEW_MATRIX*vec4(view.xyz/max(view.w,.00001),1.)).xyz;
	vec2 strokes = vec2(p.x+.63*p.y-.47*p.z,p.y-.27*p.x+.91*p.z);
	float footprint = max(length(dFdx(strokes)),length(dFdy(strokes)));
	float wash = grain(strokes*vec2(5.5,18.))*(1.-smoothstep(.026,.12,footprint));
	float exposed = smoothstep(.025,.105,y)*(1.-smoothstep(.86,1.05,y));
	float steps = (y+.028+.011*wash)*8.0;
	float level = (floor(steps)+smoothstep(.28,.72,fract(steps)))/8.0-.028;
	float ink_value = mix(y,level,.83*exposed);
	vec3 tint = mix(vec3(.79,.94,1.105),vec3(1.095,1.02,.86),smoothstep(.145,.56,y));
	vec3 paint = max(mix(vec3(y),base,1.13),vec3(0.));
	paint *= mix(vec3(1.),tint,.80*exposed);
	paint *= (1.+(ink_value-y)/max(y,.13))*(1.+.033*wash*exposed);
	paint *= mix(vec3(1.),vec3(.24,.31,.44),max(edge,.38*detail)*smoothstep(.04,.22,y));
	float valid = smoothstep(.000015,.00009,z);
	vec3 result = mix(base,paint,valid);
	ALBEDO = OUTPUT_IS_SRGB ? result : result*result;
	ALPHA = 1.;
}
