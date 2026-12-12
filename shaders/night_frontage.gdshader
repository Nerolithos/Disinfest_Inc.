shader_type spatial;
render_mode unshaded, fog_disabled;
// Opaque glass. Intersect three distant planes with the *eye* ray, not the
// UV of the pane. The near tenements move relative to the far towers when
// the camera moves. No world geometry, enemies or fog cells are sampled.
uniform float district = 1.0;
uniform float dusk = 0.0;
uniform vec2 dimensions = vec2(4.,1.5);
varying vec3 local_point;
varying vec3 eye;

float dice(vec2 p) {
	vec3 t = fract(p.xyx * vec3(.1031,.1030,.0973));
	t += dot(t,t.yzx+33.33);
	return fract((t.x+t.y)*t.z);
}
float haze(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.0-2.0*f);
	return mix(mix(dice(c),dice(c+vec2(1,0)),f.x),
		mix(dice(c+vec2(0,1)),dice(c+vec2(1,1)),f.x),f.y);
}

void vertex(){
	local_point = VERTEX;
	eye = (inverse(MODEL_MATRIX)*vec4(CAMERA_POSITION_WORLD,1.)).xyz;
}

vec3 terrace(vec3 sky, vec3 air, vec2 p, float layer, float block, float opacity){
	// Roofline variation, sunken side faces, service penthouses and beacon masts.
	float key = floor(p.x/block);
	vec2 parcel = vec2(key+district,layer);
	float a = dice(parcel);
	float b = dice(parcel+31.);
	float height = block * (mix(-.47,.60,a) + step(.874,b)*.38 - layer*.095);
	float x = fract(p.x/block)-.5+(dice(parcel+5.)-.5)*.147;
	float half_width = mix(.18,.48,b);
	float side = mix(-.39,.35,dice(parcel+5.));
	float y = (p.y-height)/block;
	float aa = clamp(fwidth(x),.0007,.017);
	float body = 1.-smoothstep(-aa,aa,max(y,abs(x)-half_width));
	float crown = 1.-smoothstep(-aa,aa,max(y-.079*a,abs(x-side*.26)-.125));
	float aerial = 1.-smoothstep(-aa,aa,max(y-.22,abs(x-side*.48)-.004));
	float facade = max(body, max(crown, aerial * step(.52,a)));
	float shade = .67 + .27*step(x,side) + .08*b;
	vec3 concrete = mix(vec3(.034,.067,.079),vec3(.116,.149,.166),a)*shade;
	// Individual offices share floors and switch banks, not a white noise grid.
	vec2 loc = vec2((x+half_width)*block/mix(1.71,2.5,a),-y*block/3.1);
	vec2 room = floor(loc);
	vec2 ww = abs(fract(loc)-.5);
	float nw = dice(parcel*23.+room);
	float row = dice(vec2(room.y+layer,parcel.x));
	float strip = (1.-smoothstep(.175,.296,ww.y))*(1.-smoothstep(.23,.38,ww.x));
	if (b>.73) strip=mix(strip,(1.-smoothstep(.18,.28,ww.y)),.72);
	float lit = smoothstep(.61,.82,nw*.58+row*.39+b*.12);
	float window = strip * step(y,-.009) * step(abs(x),half_width-.017) * body;
	vec3 lamp = mix(vec3(.33,.59,.62),vec3(.97,.57,.25),step(.38,row));
	vec3 face = concrete * (1.0-.31*window) + lamp*window*lit*(.29+.51*nw);
	face *= (.79+.21*step(.075,fract(3.*loc.x)))*(.81+.19*step(.11,fract(loc.y)));
	float fog = opacity * smoothstep(-2.13,.10,y);
	float beacon = 1.-smoothstep(.001,.013+1.2*aa,length(vec2(x-side*.48,y-.220)));
	return mix(sky,mix(air,face,fog),facade)+vec3(.60,.097,.035)*beacon*step(.52,a);
}

void fragment(){
	vec3 view = local_point-eye;
	vec2 dir = view.xy/max(-view.z,.045);
	// Keep the vanishing point above the street even on a low floor.
	dir.y -= .014;
	vec3 horizon = mix(vec3(.295,.423,.482),vec3(.605,.423,.302),dusk);
	vec3 zenith = mix(vec3(.047,.115,.174),vec3(.106,.137,.189),dusk);
	vec3 mist = mix(horizon, zenith, smoothstep(-.02,.22,dir.y));
	vec2 wind = vec2(4.1,13.)*dir+vec2(district,0.);
	float cloud = .67*haze(wind)+.22*haze(wind*3.)+.11*haze(wind*8.);
	vec3 sky = mist*(.83+cloud*.29);
	vec2 here = local_point.xy+vec2(district*4.,0.);
	sky = terrace(sky,horizon,here+dir*441.,1.,40.,.45);
	sky = terrace(sky,horizon,here+dir*246.,2.,26.,.70);
	sky = terrace(sky,horizon,here+dir*136.,3.,18.,.94);
	// Fluted glass, light scatter and edge grime remain in glass space.
	vec2 gap = dimensions*(.5-abs(UV-.5));
	float edge = smoothstep(.0,.155, min(gap.x,gap.y));
	float streak = haze(local_point.xy*vec2(123.,2.7));
	float chalk = haze(local_point.xy*vec2(5.,16.));
	float grit = dice(floor(local_point.xy*490.));
	sky = mix(sky, horizon, .051+.046*streak+.04*chalk+.16*(1.-edge));
	sky *= (.82+.18*edge)*(.96+.08*grit);
	float glint = smoothstep(.993,.999,grit)*smoothstep(.63,.89,chalk);
	ALBEDO = sky*.87+glint*.14;
}

