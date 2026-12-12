shader_type spatial;
render_mode unshaded, depth_draw_never, shadows_disabled, fog_disabled;
uniform vec3 left_sole;
uniform vec3 right_sole;
uniform vec2 forward_xz;
varying vec2 planar;
void vertex() {
	planar = VERTEX.xz;
}
float imprint(vec3 contact) {
	vec2 d = planar - contact.xy;
	vec2 q = vec2(dot(d,vec2(forward_xz.y,-forward_xz.x)),dot(d,forward_xz));
	vec2 inner = q / vec2(0.105,0.195);
	return contact.z * exp2(-1.6 * dot(inner,inner));
}
void fragment() {
	float foot = max(imprint(left_sole),imprint(right_sole));
	float body = exp2(-11.0 * dot(planar,planar));
	ALBEDO = vec3(0.0);
	ALPHA = (0.56*foot + 0.24*body) * (1.0-smoothstep(0.71,0.89,length(planar)));
}
