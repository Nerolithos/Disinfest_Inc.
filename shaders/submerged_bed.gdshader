shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_back, shadows_disabled;
#include "res://shaders/water_film.gdshaderinc"
varying vec2 bed_world;

void vertex() {
	bed_world=(MODEL_MATRIX*vec4(VERTEX,1.)).xz;
}

void fragment() {
	float t=TIME*.77;
	vec2 p=bed_world+film_waves(bed_world*.43,t*.71).xy*.083;
	float cat=film_caustic(p*1.75,t);
	float patch=smoothstep(.05,.82,sin(p.x*.48-sin(p.y*.63+t*.30)+t*.22));
	ALBEDO=vec3(.32,.57,.53);
	// Sparse ceiling spill focused onto the submerged floor, subdued in corridors.
	ALPHA=cat*(.033+patch*.066);
}
