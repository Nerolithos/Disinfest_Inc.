shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

// Opaque materials: a safety pane is wired and frosted, not a view through
// the lock. Local coordinates make its grain move with the leaf.
global uniform float iso_cutaway_enabled;
global uniform vec3 iso_player_pos;
global uniform vec3 iso_camera_pos;
instance uniform float granted = 0.;
varying vec3 part;
varying vec3 world_pos;

void vertex() {
	part = VERTEX;
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.)).xyz;
}

float grit(vec2 xy) {
	vec3 key = fract(xy.xyx * vec3(.1031, .1030, .0973));
	key += dot(key, key.yzx + 33.33);
	return fract((key.x + key.y) * key.z);
}

float grain(vec2 p) {
	vec2 cell = floor(p);
	vec2 k = smoothstep(vec2(0.), vec2(1.), fract(p));
	return mix(mix(grit(cell), grit(cell + vec2(1., 0.)), k.x),
		mix(grit(cell + vec2(0., 1.)), grit(cell + 1.), k.x), k.y);
}

void fragment() {
	if (iso_cutaway_enabled > .5 && world_pos.y > iso_player_pos.y + 2.05) {
		vec2 ray = iso_player_pos.xz - iso_camera_pos.xz;
		vec2 point = world_pos.xz - iso_camera_pos.xz;
		float t = dot(point, ray) / max(dot(ray, ray), .001);
		if (t > .15 && t < 1.12 && length(point - ray * min(1., t)) < 4.4) discard;
	}
	vec3 coat = COLOR.rgb;
	vec2 p = part.xy + vec2(.24, .37) * part.z;
	float kind = UV.x;
	float rough = .61;
	float metal = .08;
	if (kind < .5) {
		// Baked enamel: soft roller variation, floor grime, dings at the foot.
		float mottling = grain(p * vec2(8., 4.));
		float dirt = 1. - smoothstep(.0, .57, part.y);
		float rub = smoothstep(.72, .89, grain(p * vec2(34., 190.))) * dirt;
		coat *= (.91 + .13 * mottling) * (1. - dirt * .27);
		coat = mix(coat, vec3(.29, .26, .21), rub * .7);
		rough = .41 + .22 * mottling;
	} else if (kind < 1.5) {
		// Stainless kick plate, push pads and closer casings.
		float brush = grain(p * vec2(6., 270.));
		float scuff = grain(p * vec2(34., 2.));
		coat *= .83 + .21 * brush + .12 * scuff;
		rough = .29 + .16 * brush;
		metal = .53;
	} else if (kind < 2.5) {
		vec2 lattice = vec2(p.x + p.y, p.x - p.y) * 21.;
		vec2 width = max(fwidth(lattice), vec2(.01));
		vec2 lines = 1. - smoothstep(vec2(0.), width * .7 + .028, abs(fract(lattice) - .5));
		float wire = max(lines.x, lines.y) * (1. - smoothstep(.34, .93, max(width.x, width.y)));
		coat *= (.64 + grain(p * vec2(4.5, 5.)) * .43) * (1. - .5 * wire);
		rough = .25;
	} else {
		if (kind > 3.5) coat = mix(vec3(.98, .16, .045), vec3(.19, .86, .34), granted);
		rough = .45;
		metal = 0.;
	}
	ALBEDO = coat;
	ROUGHNESS = rough;
	METALLIC = metal;
	EMISSION = coat * UV.y;
}
