shader_type canvas_item;
render_mode unshaded;

uniform float lens_radius = 0.425;

void fragment() {
	// Use viewport pixels so the lens stays circular at any display ratio.
	vec2 p = (SCREEN_UV - vec2(0.5)) / SCREEN_PIXEL_SIZE;
	float half_short_axis = min(1.0 / SCREEN_PIXEL_SIZE.x, 1.0 / SCREEN_PIXEL_SIZE.y);
	float t = length(p) / max(1.0, lens_radius * half_short_axis);
	float shadow = smoothstep(0.75, 1.02, t) * 0.33;
	float casing = smoothstep(0.987, 1.01, t);
	COLOR = vec4(0.033, 0.043, 0.045, mix(shadow, 0.975, casing));
}
