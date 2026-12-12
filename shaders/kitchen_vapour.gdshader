shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;

// A single small wispy plume over the uncovered stockpot. A vertical
// billboard lets the stove and rim depth-test through the transparent edges.
void vertex() {
	vec3 forward = normalize(vec3(INV_VIEW_MATRIX[2].x, 0.00001, INV_VIEW_MATRIX[2].z));
	vec3 side = normalize(cross(vec3(0.,1.,0.), forward) + vec3(0.00001,0.,0.));
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.), vec4(0.,1.,0.,0.), vec4(forward,0.), MODEL_MATRIX[3]);
}

void fragment() {
	float x = UV.x * 2.0 - 1.0;
	float y = 1.0 - UV.y;
	float t = TIME * 1.54;
	float curl = sin(8.0 * y - t) * 0.14 + sin(6.0 * y - 0.67 * t) * 0.18;
	float drift = sin(11.0 * y - t * 1.3 + x * 2.5) * 0.088;
	float threads = 0.0;
	for (int i=0; i<3; i++) {
		float f = float(i) - 1.0;
		float u = (x - f * 0.235 - curl * y - drift * (y + 0.3)) / (0.087 + 0.205 * y);
		threads += exp(-u*u) * (0.63 + 0.37 * sin(8.0*y - t + f * 5.21));
	}
	float fade = smoothstep(0.0,0.095,y) * (1.0 - smoothstep(0.28,0.98,y));
	ALBEDO = vec3(0.84, 0.78, 0.68);
	ALPHA = min(threads * fade * 0.112, 0.143);
}
