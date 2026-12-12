shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx;

global uniform float iso_cutaway_enabled;
global uniform vec3 iso_player_pos;
global uniform vec3 iso_camera_pos;

uniform float theme_code = 0.0;
uniform float tile_width = 2.14;
uniform float ceiling_height = 3.02;
uniform bool ceiling_panel = false;
varying vec3 world_point;
varying vec3 world_normal;

float h21(vec2 p) {
	p = fract(p * vec2(.1031,.11369));
	p += dot(p, p.yx + 19.19);
	return fract((p.x + p.y) * p.x);
}

float stroke(float p, float edge, float size) {
	float w = clamp(fwidth(p)*.65,.001,.026);
	return 1.0-smoothstep(size,size+w,abs(p-edge));
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX,1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
}

void fragment() {
	if (iso_cutaway_enabled > .5) {
		if (ceiling_panel) { discard; }
		if (world_point.y > iso_player_pos.y + 2.05) {
			vec2 line = iso_player_pos.xz - iso_camera_pos.xz;
			vec2 point = world_point.xz - iso_camera_pos.xz;
			float t = dot(point,line)/max(.001,dot(line,line));
			if (t>.15 && t<1.12 && length(point-line*clamp(t,0.0,1.0))<4.4) { discard; }
		}
	}
	vec3 n = normalize(world_normal);
	float axis = abs(n.x) > .5 ? world_point.z : world_point.x;
	float tile = axis / tile_width;
	float y = world_point.y / ceiling_height;
	if (ceiling_panel) {
		tile = world_point.x/tile_width;
		y = world_point.z/tile_width;
	}
	vec2 panel_id = floor(vec2(tile,y));
	vec2 panel = fract(vec2(tile,y));
	float side = min(panel.x,1.0-panel.x);
	float seam = 1.0-smoothstep(.005,.023,side);
	float grain = h21(floor(vec2(axis,world_point.y)*146.0));
	vec3 base, emitted;
	float sampled_time = TIME;
	if (theme_code < 1.5) {
		bool industrial = theme_code > .5;
		// Repeating inspection panels with teal log slips vs oxidized duct
		// grilles. Slow dispatch lights trace the panel slots, never strobing.
		vec3 metal = industrial ? vec3(.115,.121,.116) : vec3(.116,.145,.137);
		vec3 inset = industrial ? vec3(.085,.087,.081) : vec3(.064,.089,.077);
		float lip = smoothstep(.070,.089,side)*(1.0-seam);
		float zone = smoothstep(.23,.30,panel.y)*(1.0-smoothstep(.85,.89,panel.y));
		float dark = lip*zone;
		float rib = stroke(fract(panel.y*(industrial?19.0:7.0)),.31,.065);
		float bound = stroke(panel.y,.28,.002)+stroke(panel.y,.86,.002);
		base = mix(metal,inset,dark*.64+seam*.24);
		base -= dark*rib*.026;
		base += (bound*lip+grain*.29)*.018;
		float slip = step(.78,panel.x)*step(panel.x,.88)*smoothstep(.37,.39,panel.y)*(1.0-smoothstep(.59,.61,panel.y));
		float marks = step(.62,h21(vec2(floor(panel.y*92.0),panel_id.x+3.1)));
		base += slip*(.36+marks*.30)*(industrial?vec3(.19,.14,.10):vec3(.16,.18,.14));
		float trace = .28 + .72*pow(.5+.5*cos(sampled_time*.86 - panel_id.x*1.40),3.0);
		float pair = step(.18,panel.x)*step(panel.x,.23) + step(.28,panel.x)*step(panel.x,.305);
		emitted=(industrial?vec3(.38,.237,.118):vec3(.144,.31,.222))*(trace*pair*stroke(panel.y,.80,.007));
		if (ceiling_panel) {
			float crossbars=stroke(panel.x,.09,.011)+stroke(panel.x,.9,.011);
			base = mix(metal,inset,.42+crossbars*.26+seam*.23);
			emitted *= .55;
		}
	} else {
		// One geometric contradiction: as you near the opaque wall, it still
		// appears to extend through mirrored frames into a pale empty corridor.
		vec2 plane = (panel-vec2(.5,.52))*vec2(1.0,.78);
		vec3 ray=normalize(world_point-CAMERA_POSITION_WORLD);
		float shear=abs(n.x)>.5 ? ray.z : ray.x;
		plane.x += clamp(shear*.19,-.15,.15);
		float decay = max(abs(plane.x),abs(plane.y)*1.13);
		float vignette = 1.0 - smoothstep(.12,.52,decay);
		float nested = 0.0;
		for (int i=0; i<6; i++) {
			float k=float(i);
			float size=.42-pow(k/6.0,.68)*.34;
			nested += stroke(decay,size,.0035)*(.74-.073*k);
		}
		float glint=.65+.35*sin(sampled_time*.66+panel_id.x*.61);
		base=mix(vec3(.166,.166,.194),vec3(.077,.071,.101),vignette);
		base=mix(base,vec3(.062,.065,.082),seam*.62);
		base += grain*.018;
		emitted=vec3(.186,.196,.256)*nested*glint+vec3(.123,.137,.197)*pow(vignette,5.0);
		if(!ceiling_panel) {
			float sill=stroke(panel.y,.31,.005)+stroke(panel.y,.70,.004);
			emitted+=sill*vec3(.119,.126,.165)*.27;
		}
	}
	ALBEDO=base;
	EMISSION=emitted;
	ROUGHNESS=.83;
	METALLIC=.14;
}
