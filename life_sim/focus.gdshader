shader_type canvas_item;
render_mode unshaded;

void fragment() {
	// Expand the union of the model's silhouettes, leaving internal seams clear.
	float inside = texture(TEXTURE, UV).a;
	float edge = 0.0;
	for (int i = 0; i < 12; ++i) {
		float a = float(i) * TAU / 12.0;
		vec2 step_uv = vec2(cos(a), sin(a)) * TEXTURE_PIXEL_SIZE;
		edge = max(edge, texture(TEXTURE, UV + step_uv * 2.3).a);
		edge = max(edge, texture(TEXTURE, UV + step_uv * 4.4).a * 0.42);
	}
	COLOR = vec4(1.0, 1.0, 1.0, edge * (1.0 - inside));
}
