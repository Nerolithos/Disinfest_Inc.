shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, depth_draw_opaque;

global uniform float iso_cutaway_enabled;
global uniform vec3 iso_player_pos;
global uniform vec3 iso_camera_pos;

uniform sampler2D broadcast : source_color, repeat_enable, filter_linear_mipmap;
uniform float cell_width = 2.32;
uniform float ceiling_height = 4.25;
uniform float phase = 0.0;
uniform bool sky_ceiling = false;
// Test/replay can freeze the broadcast without changing the simulated floor.
uniform float clock_override = -1.0;

varying vec3 world_point;
varying vec3 world_normal;
varying vec3 camera_ray;

float hash21(vec2 p) {
	p = fract(p * vec2(234.34, 435.345));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

void vertex() {
	world_point = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	world_normal = normalize(MODEL_NORMAL_MATRIX * NORMAL);
	camera_ray = world_point - CAMERA_POSITION_WORLD;
}

void fragment() {
	// Preserve the regular architectural cutaway and the fog-of-war material.
	if (iso_cutaway_enabled > .5) {
		if (sky_ceiling) { discard; }
		if (world_point.y > iso_player_pos.y + 2.05) {
			vec2 camera_to_player = iso_player_pos.xz - iso_camera_pos.xz;
			vec2 camera_to_wall = world_point.xz - iso_camera_pos.xz;
			float along = dot(camera_to_wall, camera_to_player) / max(dot(camera_to_player, camera_to_player), .001);
			if (along > .15 && along < 1.12) {
				vec2 closest = iso_camera_pos.xz + camera_to_player * clamp(along, 0.0, 1.0);
				if (length(world_point.xz - closest) < 4.4) { discard; }
			}
		}
	}

	// All screens project a single view direction, so the horizon remains a
	// continuous line at wall corners and clouds extend upward onto the ceiling.
	vec3 ray = normalize(camera_ray);
	float longitude = atan(ray.z, ray.x) / TAU;
	float latitude = asin(clamp(ray.y, -.99995, .99995)) / PI;
	vec2 pano = vec2(.5 - longitude + .113, .514 - latitude);
	// Wrap the equatorial derivative at the equirectangular seam for mipmapping.
	vec2 dx = dFdx(pano);
	vec2 dy = dFdy(pano);
	dx.x -= round(dx.x);
	dy.x -= round(dy.x);

	// Panels are named by their physical tile and outward face. An individual
	// tiled screen goes quiet briefly; the neighbouring picture never goes out.
	vec3 face = normalize(world_normal);
	vec2 tile = floor((world_point.xz - face.xz * .021) / cell_width);
	float face_id = abs(face.x) > .5 ? (face.x > 0.0 ? 1.0 : 2.0) : (face.z > 0.0 ? 3.0 : 4.0);
	if (sky_ceiling) { face_id = 5.0; }
	float seed = hash21(tile + vec2(face_id * 29.9 + phase * .071, face_id * 17.3));
	float tm = clock_override >= 0.0 ? clock_override : TIME;
	float period = mix(12.5, 25.0, seed);
	float age = mod(tm + hash21(tile.yx + vec2(face_id * 8.5, phase * .037)) * period, period);
	float disturbed = smoothstep(.0,.10,age) * (1.0 - smoothstep(.70,.96,age));
	float row = floor(FRAGCOORD.y * .19);
	float tear = step(.82,hash21(vec2(row, floor(tm * 7.0) + seed * 71.0)));
	pano.x += (tear - .18) * disturbed * .025;
	pano.y = clamp(pano.y, .004, .998);

	vec3 photo = textureGrad(broadcast, pano, dx, dy).rgb;
	float luma = dot(photo, vec3(.2126, .7152, .0722));
	// Soft morning bloom without throwing the whole room white.
	vec3 picture = mix(vec3(luma), photo, .72) * vec3(.935,1.00,.979);
	picture = picture * .81 + vec3(.035,.050,.045);
	float edge_u = fract((abs(face.x) > .5 ? world_point.z : world_point.x) / cell_width);
	float edge_v = world_point.y / ceiling_height;
	if (sky_ceiling) {
		edge_u = fract(world_point.x/cell_width);
		edge_v = fract(world_point.z/cell_width);
	}
	vec2 margin = min(vec2(edge_u,edge_v), 1.0-vec2(edge_u,edge_v));
	float seam = 1.0 - smoothstep(.001,.011,min(margin.x,margin.y));
	float scanline = .988 + .012*cos(FRAGCOORD.y*1.62);
	// Soft low-contrast phosphor snow, not white-black strobing.
	float snow = hash21(floor(FRAGCOORD.xy*.47) + vec2(seed*39.0,floor(tm*9.0)*127.0));
	vec3 dead = (.16 + snow*.36) * vec3(.76,.90,.84);
	picture = mix(picture * scanline, dead, disturbed * .82);
	picture *= 1.0 - seam * (.22 + disturbed * .14);
	if (iso_cutaway_enabled > .5) {
		picture = mix(picture, vec3(.11,.16,.13), .53);
	}
	ALBEDO = picture;
}
