shader_type spatial;
render_mode cull_disabled, depth_prepass_alpha, specular_disabled;

uniform sampler2D drawing : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D relief : hint_normal, filter_linear_mipmap, repeat_disable;
uniform bool use_relief = false;

void fragment() {
	vec4 art = texture(drawing, UV);
	ALBEDO = art.rgb;
	ALPHA = art.a;
	if (use_relief) {
		// Sprite3D turns around Y. Map red points right and green points up.
		vec3 n = texture(relief, UV).xyz * 2.0 - 1.0;
		NORMAL = normalize(mat3(VIEW_MATRIX * MODEL_MATRIX) * n);
	}
}

void light() {
	// Wrap some light around the painted edges, especially with the bulb behind June.
	float facing = max(0.0, dot(NORMAL, LIGHT));
	float diffuse = use_relief ? 0.14 + 0.86 * facing : 0.36;
	DIFFUSE_LIGHT += LIGHT_COLOR * (ATTENUATION * diffuse / PI);
}
