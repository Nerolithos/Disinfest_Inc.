shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;
// One opaque cutout batch per room, no depth-sorted translucent stickers.
// UV2.x is the history of this surface, UV2.y the local generation phase.
global uniform float iso_cutaway_enabled;
global uniform vec3 iso_player_pos;
global uniform vec3 iso_camera_pos;
varying vec3 wp;
void vertex(){ wp = (MODEL_MATRIX*vec4(VERTEX,1.)).xyz; }

float hash2(vec2 p) {
	vec3 h = fract(p.xyx*vec3(.1238,.1232,.1333));
	h += dot(h,h.yzx+29.51);
	return fract((h.x+h.z)*h.y);
}
float wash(vec2 p) {
	vec2 c = floor(p);
	vec2 f = fract(p);
	f = f*f*(3.-2.*f);
	return mix(mix(hash2(c),hash2(c+vec2(1.,0.)),f.x),
		mix(hash2(c+vec2(0.,1.)),hash2(c+vec2(1.)),f.x),f.y);
}
float octaves(vec2 p) {
	return .53*wash(p)+.26*wash(p*2.37)+.14*wash(p*5.61)+.07*wash(p*13.);
}
float strip(vec2 v, vec2 axis, float radius) {
	float t = clamp(dot(v,axis)/dot(axis,axis),0.,1.);
	return 1.-smoothstep(.31*radius,radius,length(v-t*axis));
}

void fragment(){
	if (iso_cutaway_enabled>.5 && wp.y>iso_player_pos.y+2.05){
		vec2 dir=iso_player_pos.xz-iso_camera_pos.xz;
		vec2 v=wp.xz-iso_camera_pos.xz;
		float t=dot(v,dir)/max(.001,dot(dir,dir));
		if(t>.15 && t<1.12 && length(v-dir*min(1.,t))<4.4) discard;
	}
	vec2 p = UV-.5;
	float phase = UV2.y;
	float kind = UV2.x;
	float tooth = hash2(floor(UV*vec2(216.,254.)+phase));
	float mask = 0.;
	vec3 paint = vec3(0.);
	float rough = .91;
	if (kind<.5) {
		// Distressed paint near a cold joint. Broad water shadows, broken
		// cream primer, a dark lip and grey aggregate in the deepest areas.
		float freckle = octaves(p*vec2(5.,6.)+phase);
		float lift = .92-length(p*vec2(1.7,1.9))+(.42-freckle)*1.06+.053*(tooth-.5);
		mask = smoothstep(.374,.417,lift);
		vec3 dry = mix(vec3(.185,.154,.102),vec3(.31,.285,.216),freckle);
		paint=mix(dry,vec3(.485,.439,.325),smoothstep(.54,.568,lift));
		paint=mix(paint,vec3(.083,.064,.049),smoothstep(.625,.644,lift));
		paint=mix(paint,vec3(.155,.145,.125)*(.48+freckle),smoothstep(.66,.70,lift));
		paint*=.72+.44*tooth;
	} else if (kind<1.5) {
		// Rain ingress under a joint or a failed fan. Vertical mineral tails.
		float stain = octaves(p*vec2(12.,2.)+phase);
		float track = wash(vec2(79.*p.x,phase));
		float edge = .48-abs(p.x)+.24*(stain-.55);
		float tail = .16-UV.y+.48*stain+.33*track-.76*abs(p.x);
		mask = smoothstep(.05,.18,edge)*smoothstep(.005,.082,tail);
		mask*=smoothstep(.025,.10,UV.y)*(.57+.44*tooth);
		paint=mix(vec3(.082,.063,.036),vec3(.223,.192,.144),stain);
	} else if (kind<2.5) {
		// A rare sweep of old oxblood pigment with dragged cloth fibres.
		vec2 v=vec2(p.x,p.y-.25*p.x+.117+.045*sin(7.*p.x+phase));
		float fibre = wash(vec2(5.*v.x,118.*v.y)+phase);
		float ink = octaves(v*vec2(7.,19.)+phase);
		float swath = .61-length(v*vec2(1.28,3.82))+.33*(fibre-.5)+.36*(ink-.47);
		float i = floor(UV.x*38.);
		float bead = hash2(vec2(i,phase));
		float drip = 0.;
		if(bead>.64 && abs(v.x)<.27 && v.y>0.){
			float vdrop = (bead-.64)*.99;
			float u = (fract(UV.x*38.)-.5)*.0263+.002*sin(42.*v.y+i);
			drip = (1.-smoothstep(.001,.003,abs(u)))*step(v.y,vdrop);
			drip = max(drip,1.-smoothstep(.003,.006,length(vec2(u,v.y-vdrop))));
		}
		mask = max(drip,smoothstep(.16,.24,swath)*(.63+.47*tooth));
		paint=mix(vec3(.065,.011,.009),vec3(.244,.047,.025),ink);
		rough=.74;
	} else if (kind<3.5) {
		// Rubber castor tracks, interrupted by the grain of the paint.
		float mark = .0;
		for (int i=0;i<4;i++){
			float k=float(i);
			vec2 r = vec2(.078+.21*hash2(vec2(k,phase)),.30+.36*hash2(vec2(phase,k)));
			mark = max(mark,strip(UV-r,vec2(.26+.38*hash2(vec2(phase+2.,k)),.07*sin(phase+k)),.013+.029*tooth));
		}
		mask = mark*(.71+.37*tooth);
		paint=vec3(.067,.058,.049)*(.76+.57*tooth);
	} else if(kind < 4.5) {
		// Desktop: chipped leading edge, two or three old tool scars, and
		// an intermittent coffee tide-ring. Vacant space is intentional.
		float chip = wash(vec2(15.*UV.x,phase))*.75+wash(vec2(51.*UV.x,phase))*.25;
		float veneer = chip-.58-UV.y*6.0+(tooth-.5)*.157;
		float nick = smoothstep(-.035,.01,veneer);
		vec3 raw = mix(vec3(.086,.047,.018),vec3(.396,.246,.102),step(.068,veneer));
		vec2 q = p*vec2(1.95,1.);
		vec2 spot = q-vec2(mix(-.65,.64,step(.5,fract(phase))),mix(-.17,.16,fract(phase*.79)));
		float ring = (1.-smoothstep(.001,.005,abs(length(spot)-.062+.0019*tooth)));
		ring *= smoothstep(.25,.53,wash(q*40.+phase))*step(.3,fract(phase*.67));
		vec2 shift = vec2(.57-.21*fract(phase),.13-.34*fract(phase*1.31));
		float cut = strip(q+shift,vec2(.212,-.034),.0036);
		cut=max(cut,strip(q+shift-vec2(.012,.016),vec2(.104,-.031),.0028));
		mask=max(nick,max(ring,cut)*(.75+.34*tooth));
		paint=mix(vec3(.177,.110,.064),raw,nick);
		rough=.75;
	} else if (kind < 7.5) {
		// The wainscot is a continuous finish from skirting to rub rail. The
		// grain changes across panel joins, not the colour of the whole wall.
		float fiber=wash(vec2(UV.x*116.+phase,UV.y*2.));
		vec2 side=abs(fract(UV*vec2(2.,1.))-.5);
		float seam=max(side.x,side.y);
		float drag=wash(UV*vec2(14.,17.)+phase);
		float rind=smoothstep(.455,.49,seam);
		if(kind<5.5) {
			paint=vec3(.124,.151,.137)*(.93+.071*drag);
			paint*=1.-.35*smoothstep(.481,.499,seam);
		} else if(kind<6.5) {
			paint=vec3(.151,.097,.058)*(.71+.41*fiber);
			paint*=1.0-.34*rind-.23*step(.948,fract(UV.x*16.));
		} else {
			paint=vec3(.102,.148,.178)*(.83+.14*drag);
			paint*=1.-rind*.37+.19*smoothstep(.45,.48,seam);
		}
		float lichen = .38*drag+.29*fiber+UV.y*.37+tooth*.13;
		paint=mix(paint, vec3(.215,.168,.124),smoothstep(.907,.969,lichen));
		paint *= (.79+.22*smoothstep(.0,.15,.5-abs(p.y)))*(.94+.103*tooth);
		mask=1.;
	} else {
		// Receding ridges in a faded, registered two-ink print. A tangible
		// landmark for an otherwise blank run, not another direction sign.
		vec3 paper=vec3(.66,.54,.36);
		vec3 pigment=kind<8.5 ? vec3(.047,.143,.126) : vec3(.071,.118,.165);
		vec3 sun=kind<8.5 ? vec3(.60,.139,.052) : vec3(.88,.572,.199);
		float x=UV.x;
		float y=UV.y;
		float center= kind<8.5 ? .33 : .71;
		vec2 q=vec2((x-center)*1.65,y-.35);
		paint=mix(paper,paper*.85,smoothstep(.0,.45,y));
		if(length(q)<.217) paint=sun;
		for(int z=0;z<4;z++){
			float j=float(z);
			float edge=.39+.113*j+.074*sin(x*6.9+j*2.4+phase)+.073*wash(vec2(x*10.,phase+j));
			if(y>edge) paint=mix(pigment,paper,.49-.145*j);
		}
		if(kind>8.5) {
			// A byway to nowhere.
			float bed=abs(.642+.16*x-y);
			if(bed<.011 || (bed<.21 && y>.642+.16*x && fract(13.*x)<.078)) paint=pigment;
		}
		float border=max(abs(p.x)*1.89,abs(p.y)*2.);
		if(abs(p.x)>.471 || abs(p.y)>.451) paint=paper;
		if(border>.876 && border<.882) paint*=.80;
		paint*=(.85+.29*tooth)*(.946+.069*wash(UV*21.));
		mask=1.;
	}
	if (mask<.53) discard;
	ALBEDO=paint;
	ROUGHNESS=rough;
	SPECULAR=.21;
}

