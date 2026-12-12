shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_back, shadows_disabled;

// The flooded floor has a separate deeper treatment; this is only thin water
// in indoor pools. Trace only glancing rays on the upper side.
#include "res://shaders/water_film.gdshaderinc"
uniform vec4 shallow_color : source_color = vec4(.32,.53,.48,1.);
uniform vec4 deep_color : source_color = vec4(.10,.29,.31,1.);
uniform vec4 brim : source_color = vec4(.72,.87,.79,1.);
uniform vec4 ceiling_light : source_color = vec4(.74,.84,.78,1.);
uniform float cell_pitch=2.3;
uniform sampler2D room_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;
// xz = ripple world location, y = strength, w = age. Visual cue for invisible enemies.
uniform vec4 ripples[8];
varying vec3 world_pos;
varying vec4 exterior_edges;
varying vec2 local_m;

void vertex() {
	world_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	exterior_edges=INSTANCE_CUSTOM;
	local_m=VERTEX.xz+vec2(cell_pitch*.5);
	VERTEX.y+=film_waves(world_pos.xz,TIME*.63).z*.006;
}

void fragment() {
	vec2 p=world_pos.xz;
	float t=TIME*.63;
	vec3 swell=film_waves(p,t);
	vec3 back=film_view_position(SCREEN_UV,texture(opaque_depth,SCREEN_UV).r,INV_PROJECTION_MATRIX);
	vec3 behind=(INV_VIEW_MATRIX*vec4(back,1.)).xyz;
	float through=clamp(VERTEX.z-back.z,0.,2.6);
	float basin_depth=clamp(world_pos.y-behind.y,0.,1.22);
	float shore=smoothstep(.014,.115,through);
	vec2 ring=vec2(0.);
	for (int i=0;i<8;i++) {
		ring=max(ring,film_rings(p,ripples[i],1.55));
	}
	vec2 slope=swell.xy*.073+ring.y*vec2(.018,.012);
	vec3 n=normalize((VIEW_MATRIX*vec4(normalize(vec3(-slope.x,1.,-slope.y)),0.)).xyz);
	float fresnel=pow(1.-clamp(dot(n,VIEW),0.,1.),4.);
	vec3 bounced=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.)).xyz;
	float glints=film_strip_glint(p,bounced,swell.z);
	// Keep displacement tiny near blockers and fall back to the undistorted
	// pixel when the offset would read a foreground object.
	vec2 offset=slope*vec2(.019,.023)*shore*(.36+.64*clamp(basin_depth*3.,0.,1.));
	vec2 warped=clamp(SCREEN_UV+offset,vec2(.0005),vec2(.9995));
	float warped_z=film_view_position(warped,texture(opaque_depth,warped).r,INV_PROJECTION_MATRIX).z;
	vec3 bed=texture(room_color,warped_z<VERTEX.z-.018?warped:SCREEN_UV).rgb;
	float mineral=1.-exp(-basin_depth*2.8-through*.11);
	vec3 tint=mix(shallow_color.rgb,deep_color.rgb,mineral);
	vec3 transmission=exp(-basin_depth*vec3(1.92,.84,.65));
	vec3 body=bed*transmission*.89+tint*(.11+mineral*.44);
	float light_traces=film_caustic(behind.xz,t*1.16)*shore*exp(-basin_depth*1.55);
	float contact=(1.-smoothstep(.018,.068,through))*smoothstep(.001,.018,through);
	vec4 edge_distance=vec4(local_m.x,cell_pitch-local_m.x,local_m.y,cell_pitch-local_m.y);
	vec4 ext=mix(vec4(8.),edge_distance,exterior_edges);
	float limit=min(min(ext.x,ext.y),min(ext.z,ext.w));
	float meander=.051*sin(p.x*4.31+p.y*5.21+swell.z*.37)+.039*sin(p.x*7.1-p.y*6.1);
	float fringe=1.-smoothstep(.075,.24,limit+meander);
	float shoreline=smoothstep(.013,.205,limit+meander);
	float reflected=clamp(fresnel*(.19+glints*.41)+glints*.06,0.,.55);
	body=mix(body,ceiling_light.rgb,reflected);
	body+=brim.rgb*(light_traces*.115+contact*.106+fringe*.055+ring.x*.31);
	if (fresnel > .006 && shore > .12 && iso_cutaway_enabled < .5) {
		vec4 reflection = film_reflection(VERTEX+n*.022, reflect(-VIEW,n),
			PROJECTION_MATRIX, INV_PROJECTION_MATRIX, opaque_depth, room_color);
		body = mix(body,reflection.rgb,reflection.a*shore*(.024+.55*fresnel));
	}
	ALBEDO=body;
	ALPHA=clamp(.63+mineral*.16+fresnel*.16+ring.x*.15,.58,.96)*shoreline;
}
