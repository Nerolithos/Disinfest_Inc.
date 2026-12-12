shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

#include "res://shaders/water_film.gdshaderinc"
uniform vec4 body_color : source_color = vec4(.21,.45,.48,1.);
uniform vec4 crest_color : source_color = vec4(.67,.85,.81,1.);
uniform sampler2D room_color : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D opaque_depth : hint_depth_texture, repeat_disable, filter_nearest;
uniform vec4 ripples[8];
varying vec3 map_pos;

void vertex() {
	map_pos=(MODEL_MATRIX*vec4(VERTEX,1.)).xyz;
	VERTEX.y+=film_waves(map_pos.xz,TIME*.77).z*.017;
}

void fragment() {
	vec2 p=map_pos.xz;
	float t=TIME*.77;
	vec3 swell=film_waves(p,t);
	vec3 back=film_view_position(SCREEN_UV,texture(opaque_depth,SCREEN_UV).r,INV_PROJECTION_MATRIX);
	float through=clamp(VERTEX.z-back.z,0.,4.0);
	float wet_edge=smoothstep(.020,.16,through);
	float face=FRONT_FACING?1.:-1.;
	vec2 ring=vec2(0.);
	for (int i=0;i<8;i++) {
		ring=max(ring,film_rings(p,ripples[i],1.26));
	}
	vec2 offset_plane=swell.xy*.108+ring.y*vec2(.043,.027);
	vec3 n=normalize((VIEW_MATRIX*vec4(normalize(vec3(-offset_plane.x,1.,-offset_plane.y))*face,0.)).xyz);
	float view_angle=clamp(dot(n,VIEW),0.,1.);
	float fresnel=pow(1.-view_angle,3.);
	vec3 bounced=(INV_VIEW_MATRIX*vec4(reflect(-VIEW,n),0.)).xyz;
	vec2 uv=clamp(SCREEN_UV+offset_plane*wet_edge*(.012+.014*fresnel),vec2(.001),vec2(.999));
	// Depth-tested offset keeps submerged furniture/air-pocket lip from smearing.
	float safe_z=film_view_position(uv,texture(opaque_depth,uv).r,INV_PROJECTION_MATRIX).z;
	vec3 seen=texture(room_color,safe_z<VERTEX.z-.024?uv:SCREEN_UV).rgb;
	float reflections=film_strip_glint(p,bounced,swell.z);
	float mottling=film_caustic(p*.89,t*.51)*(.34+.66*fresnel);
	float hem=(1.-smoothstep(.030,.11,through))*smoothstep(.006,.034,through);
	float top_blend=FRONT_FACING?.28:.15;
	float mirror_strength=FRONT_FACING?.63:.38;
	float light=hem*.25+ring.x*.50+reflections*mirror_strength*(.35+fresnel*.58)+mottling*.10;
	vec3 layer=mix(seen*vec3(.59,.83,.87),body_color.rgb,top_blend+fresnel*.20);
	layer=mix(layer,crest_color.rgb,clamp(light,0.,.81));
	if (FRONT_FACING && fresnel > .008 && wet_edge > .12 && iso_cutaway_enabled < .5) {
		vec4 reflection = film_reflection(VERTEX+n*.032, reflect(-VIEW,n),
			PROJECTION_MATRIX, INV_PROJECTION_MATRIX, opaque_depth, room_color);
		layer = mix(layer,reflection.rgb,reflection.a*wet_edge*(.036+.59*fresnel));
	}
	ALBEDO=layer;
	ALPHA=clamp(top_blend+wet_edge*.09+fresnel*.21+hem*.23+ring.x*.23,.13,.90);
}
