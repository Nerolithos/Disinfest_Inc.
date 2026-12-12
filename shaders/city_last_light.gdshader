shader_type spatial;
render_mode specular_disabled;

// A continuous city floor behind the physical street slab. The arterial
// crosses the view, its cross streets and pavement continuing into the haze.
varying vec2 city_position;

uniform vec4 paving : source_color = vec4(0.36,0.39,0.41,1.0);
uniform vec4 road : source_color = vec4(0.235,0.260,0.277,1.0);
uniform vec4 curb : source_color = vec4(0.49,0.506,0.501,1.0);
uniform vec4 paint : source_color = vec4(0.64,0.626,0.57,1.0);

float grit(vec2 p) {
	return fract(52.9829189 * fract(dot(p, vec2(0.06711056,0.00583715))));
}

void vertex() {
	city_position = (MODEL_MATRIX * vec4(VERTEX,1.0)).xz;
}

void fragment() {
	vec2 p = city_position;
	float avenue = abs(p.y - 29.0);
	float sq = min(abs(p.x - 31.0), abs(p.x + 31.0));
	float side_grid = abs(mod(abs(p.x) + 20.0, 82.0) - 41.0);
	float side_mask = smoothstep(51.0,54.0,abs(p.x));
	float cross_lane = mix(sq, side_grid, side_mask);
	float cross_lane_limit = 1.0 - smoothstep(17.0,20.0,p.y);
	float street = max(1.0 - smoothstep(7.0,7.22,avenue), (1.0 - smoothstep(3.68,3.88,cross_lane)) * cross_lane_limit);

	vec3 rgb = mix(paving.rgb, road.rgb, street);
	float margin = 1.0 - smoothstep(0.03,0.21,abs(avenue-7.25));
	float pavement_side = (1.0 - smoothstep(0.035,0.15,abs(cross_lane-4.05))) * cross_lane_limit;
	rgb = mix(rgb,curb.rgb,max(margin,pavement_side)*0.69);
	float row = abs(fract(p.y*0.42)-0.5);
	float col = abs(fract(p.x*0.42 + floor(p.y*0.42)*0.5)-0.5);
	float joints = (1.0-smoothstep(0.014,0.031,min(row,col)))*(1.0-street);
	rgb *= 1.0-joints*0.079;

	float skip_intersection = smoothstep(4.7,6.4,cross_lane);
	float traffic_line = (1.0-smoothstep(0.039,0.085,abs(avenue-0.74))) * (1.0-smoothstep(0.33,0.41,abs(fract(p.x/7.5)-0.5)));
	float road_edge = (1.0-smoothstep(0.026,0.087,abs(avenue-6.30)));
	float north_line = (1.0-smoothstep(0.035,0.084,cross_lane))*(1.0 - smoothstep(-24.0,-21.0,p.y));
	rgb = mix(rgb,paint.rgb,0.47 * max((traffic_line+road_edge*0.44)*skip_intersection,north_line));
	float grain = grit(floor(p * vec2(47.0,42.0))) - 0.5;
	float swash = sin(p.x*0.21 + sin(p.y*0.15) * 1.6) * 0.014;
	rgb *= 1.0 + grain * 0.082 + swash;
	ALBEDO = clamp(rgb, vec3(0.0), vec3(1.0));
	ROUGHNESS = 0.88;
}
