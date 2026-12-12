// Shared half-plane water vocabulary. Everything is sampled in world-space
// metres, including across adjacent MultiMesh tiles. The optional reflection ray uses opaque scene depth.
global uniform float iso_cutaway_enabled;

vec3 film_waves(vec2 metres, float t) {
	vec2 k1=vec2(1.64,.52);
	vec2 k2=vec2(-.82,2.22);
	vec2 k3=vec2(2.41,-1.93);
	vec3 q=vec3(dot(metres,k1)-t*1.72,dot(metres,k2)+t*1.15,dot(metres,k3)-t*1.39);
	vec3 a=vec3(.53,.29,.18);
	vec3 sine=sin(q);
	vec3 derivative=cos(q)*a;
	return vec3(k1*derivative.x+k2*derivative.y+k3*derivative.z,dot(sine,a));
}

float film_antialiased_stripe(float x, float center, float width, float pixel) {
	return 1.0-smoothstep(width*.35,width+pixel,abs(x-center));
}

float film_caustic(vec2 p, float t) {
	// The second field bends both ridges, so junctions break and re-form
	// instead of reading as evenly-spaced parallel stripes.
	vec2 knots=vec2(sin(p.y*1.21+t*.64)+.32*sin(p.x*2.33-t*.71),
		sin(p.x*1.47-t*.52)+.29*cos(p.y*2.44+t*.62));
	vec2 bend=p+knots*.29+knots.yx*.12;
	float t1=abs(sin(dot(bend,vec2(1.96,.69))+sin(bend.y*.83+t*.48)*.79-t*.76));
	float t2=abs(sin(dot(bend,vec2(-.46,2.24))+sin(bend.x*.72-t*.55)*.71+t*.65));
	float a=1.-smoothstep(.025,.20+clamp(fwidth(t1),0.,.14),t1);
	float b=1.-smoothstep(.020,.17+clamp(fwidth(t2),0.,.14),t2);
	float long_band=.65+.35*sin(p.x*.43+p.y*.57+t*.41);
	return clamp((max(a,b)*.56+a*b*.39)*long_band,0.,1.);
}

vec3 film_view_position(vec2 uv, float raw_depth, mat4 inverse_projection) {
#if CURRENT_RENDERER == RENDERER_COMPATIBILITY
	vec3 ndc=vec3(uv,raw_depth)*2.-1.;
#else
	vec3 ndc=vec3(uv*2.-1.,raw_depth);
#endif
	vec4 v=inverse_projection*vec4(ndc,1.);
	return v.xyz/max(abs(v.w),.00001);
}

vec2 film_rings(vec2 p, vec4 source, float rate) {
	float age=source.w;
	if (age<=0. || age>=2.4) {
		return vec2(0.);
	}
	float r=length(p-source.xz);
	float w=clamp(fwidth(r)*.72,.003,.048);
	float front=age*rate;
	float scatter=smoothstep(.00,.11,age)*(1.-smoothstep(.42,2.4,age));
	float lip=film_antialiased_stripe(r,front,.020+age*.011,w);
	float tail=film_antialiased_stripe(r,max(0.,front-.12-age*.12),.013+age*.012,w);
	vec2 d=p-source.xz;
	float broken=.67+.28*sin(dot(d,vec2(5.2,3.7))+age*.71)*sin(dot(d,vec2(-3.1,5.6))-age*.85);
	return vec2(lip*.77+tail*.30, lip-tail*.50)*scatter*source.y*broken;
}

float film_strip_glint(vec2 p, vec3 bounced, float wave) {
	// One virtual fluorescent bulkhead lobe per direction; intentionally not
	// mirror reflection. The reflected direction breaks the strip landmarks.
	vec2 origin=p+bounced.xz*(1.45+1.10*abs(bounced.y));
	float cross_lobe=abs(sin(origin.x*.74+wave*.63));
	float long_lobe=abs(sin(origin.y*.23-wave*.25));
	float strip=(1.-smoothstep(.023,.17,cross_lobe))*(1.-smoothstep(.37,.77,long_lobe));
	return strip*(.43+.57*abs(bounced.y));
}

// Transparent water is outside the renderer's opaque SSR pass. Trace a short
// ray through the existing depth buffer, returning confidence separately from
// colour. A miss is transparent, leaving the original painted glints intact.
vec4 film_reflection(vec3 origin, vec3 direction, mat4 proj, mat4 inv_proj,
		sampler2D depths, sampler2D scene) {
#if CURRENT_RENDERER == RENDERER_FORWARD_PLUS
	if (direction.z >= -0.08) {
		return vec4(0.);
	}
	float last_t = 0.0;
	float next_t = 0.12;
	for (int i = 0; i < 12; i++) {
		vec3 probe = origin + direction * next_t;
		vec4 clip = proj * vec4(probe, 1.);
		vec2 uv = clip.xy / max(clip.w, 0.0001) * 0.5 + 0.5;
		vec2 edge = min(uv, 1.0-uv);
		if (min(edge.x,edge.y) <= 0.005) {
			break;
		}
		float depth = textureLod(depths, uv, 0.).r;
		float delta = film_view_position(uv, depth, inv_proj).z - probe.z;
		if (delta >= 0.0) {
			// A large discontinuity is a foreground silhouette, not a hit.
			if (delta > next_t - last_t + 0.08) {
				break;
			}
			for (int j = 0; j < 3; j++) {
				float t = (last_t + next_t) * 0.5;
				vec3 point = origin + direction * t;
				vec4 screen = proj * vec4(point, 1.);
				vec2 q = screen.xy / max(screen.w, 0.0001) * 0.5 + 0.5;
				float z = film_view_position(q,textureLod(depths,q,0.).r,inv_proj).z;
				if (z > point.z) {
					next_t = t;
					uv = q;
					delta = z - point.z;
				} else {
					last_t = t;
				}
			}
			float valid = (1.-smoothstep(.08,.23,delta)) * smoothstep(.015,.12,min(edge.x,edge.y));
			valid *= smoothstep(.12,.54,next_t) * (1.-smoothstep(5.,8.,next_t));
			return vec4(min(textureLod(scene,uv,0.).rgb,vec3(1.8)),valid);
		}
		last_t = next_t;
		next_t += 0.14 + 0.10 * float(i);
	}
#endif
	return vec4(0.);
}
