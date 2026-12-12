shader_type spatial;
render_mode cull_back, depth_draw_opaque, diffuse_lambert, specular_schlick_ggx;

global uniform float iso_cutaway_enabled;
global uniform vec3 iso_player_pos;
global uniform vec3 iso_camera_pos;
uniform sampler2D concrete : source_color, repeat_enable, filter_linear_mipmap;
uniform int surface_kind = 0; // 0 concrete walls; 1 damaged ceiling; 2 ceramic
varying vec3 wp;
varying vec3 wn;

float hash21(vec2 p){
	p=fract(p*vec2(.1031,.11369));
	p+=dot(p,p.yx+19.19);
	return fract((p.x+p.y)*p.x);
}
float noise2(vec2 p){
	vec2 i=floor(p),f=fract(p);
	f=f*f*(3.0-2.0*f);
	return mix(mix(hash21(i),hash21(i+vec2(1,0)),f.x),mix(hash21(i+vec2(0,1)),hash21(i+vec2(1,1)),f.x),f.y);
}
void vertex(){
	wp=(MODEL_MATRIX*vec4(VERTEX,1.0)).xyz;
	wn=normalize(MODEL_NORMAL_MATRIX*NORMAL);
}
void fragment(){
	if(iso_cutaway_enabled>.5){
		if(surface_kind==1){discard;}
		vec2 v=iso_player_pos.xz-iso_camera_pos.xz;
		vec2 p=wp.xz-iso_camera_pos.xz;
		float t=dot(p,v)/max(.001,dot(v,v));
		if(surface_kind==0 && wp.y>iso_player_pos.y+2.05 && t>.15 && t<1.12 && length(p-v*clamp(t,0.0,1.0))<4.4){discard;}
	}
	vec2 p=surface_kind==0 ? vec2(abs(wn.x)>.5?wp.z:wp.x,wp.y) : wp.xz;
	float stains=noise2(p*.83);
	if(surface_kind==2){
		vec2 uv=p*2.05;
		vec2 id=floor(uv),d=abs(fract(uv)-.5);
		float grout=smoothstep(.458,.488,max(d.x,d.y));
		float dirt=smoothstep(.60,.85,noise2(p*1.2)+.25*noise2(p*11.0));
		float crack=step(.89,hash21(id+9.1))*(1.-smoothstep(.013,.028,abs(fract(uv.x+uv.y*.61+hash21(id)*.3)-.5)));
		float glaze=.80+.30*hash21(id);
		ALBEDO=mix(vec3(.30,.285,.237)*glaze*(1.-dirt*.51-crack*.40),vec3(.053,.049,.042),grout);
		ROUGHNESS=mix(.40,.93,max(grout,dirt));
	}else{
		vec3 painted=texture(concrete,p*.37).rgb;
		float flecks=smoothstep(.62,.88,noise2(p*39.0))*stains;
		float damp=smoothstep(.58,.83,noise2(p*vec2(3.7,.39))*.77+stains*.33);
		float cut=1.-smoothstep(.014,.034,abs(noise2(p*1.4+noise2(p*6.0)*.24)-.50));
		float grime=surface_kind==0 ? .74+.26*smoothstep(.02,1.54,wp.y) : .84;
		ALBEDO=mix(painted*.51,vec3(.34,.326,.28),.27)*grime*(1.-.31*damp-.22*flecks-.22*cut*stains);
		ROUGHNESS=.96;
	}
}
