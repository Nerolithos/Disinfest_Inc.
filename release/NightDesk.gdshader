shader_type canvas_item;
render_mode unshaded;
uniform float drift = 0.;
uniform float page = 0.;

// Same night office and playable character as the first floor, seen from a fixed lens.
float rain(vec2 uv, float scale, float time){
	vec2 p = vec2(uv.x + .024*uv.y, uv.y);
	p *= vec2(119., 6.) * scale;
	float a = fract(78.233 * fract(floor(p.x) * .618033));
	p.y -= time * (.63 + a*.98) + a*71.;
	float seed = fract(23.61 * fract(floor(p.y) * .896 + a));
	vec2 d = fract(p) - vec2(.19+.62*seed, .5);
	return (1.-smoothstep(0.,.095,abs(d.x))) * (1.-smoothstep(0.,.09,abs(d.y))) * smoothstep(.22,.91,seed);
}

void fragment(){
	float ratio = SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x / 1.6;
	vec2 wh = min(vec2(1.),vec2(ratio,1./ratio));
	vec2 uv = UV * wh + (1.-wh)*vec2(.695,.46);
	vec3 base = texture(TEXTURE, uv).rgb;
	float aperture = smoothstep(.34,.60,base.g) * (1.-smoothstep(.799,.813,uv.y+.19*uv.x));
	aperture *= 1.- smoothstep(.623,.645,uv.x)*(1.-smoothstep(.842,.850,uv.x))*smoothstep(.27,.31,uv.y);
	float streak = rain(uv,1.,drift) + rain(uv,1.42,drift*.81)*.53;
	float lamp = smoothstep(.042,.14,base.r-base.b)*smoothstep(.61,.88,base.r);
	vec3 color = pow(base,vec3(1.17,1.11,1.08)) * vec3(.91,.984,1.);
	color = mix(color,base*vec3(1.06,1.,.91),lamp);
	color += (streak*.15 + .014*sin(.86*drift+.45))*aperture;
	float shadow = 1. - smoothstep(.055+page*.18,.657+page*.07,UV.x);
	color *= 1.0 - .45*dot(UV-.57,UV-.57);
	color = mix(color,vec3(.029,.069,.089),.89*shadow);
	COLOR = vec4(color,1.);
}
