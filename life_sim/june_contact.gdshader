shader_type spatial;
render_mode unshaded, depth_draw_never;

// Each footprint holds its center and soft radii in floor meters.
uniform vec4 first;
uniform vec4 second;
uniform vec2 floor_size;

float contact(vec2 floor_pos, vec4 foot) {
	vec2 d = (floor_pos - foot.xy) / foot.zw;
	return exp(-2.4 * dot(d, d));
}

void fragment() {
	vec2 p = (UV - 0.5) * floor_size;
	ALBEDO = vec3(0.0);
	ALPHA = 0.68 * max(contact(p, first), contact(p, second));
}
