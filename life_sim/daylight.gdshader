shader_type spatial;
render_mode blend_mix, depth_draw_never, unshaded;

// The thin pane picks up sky blue at grazing angles on either side.
void fragment() {
	float fresnel = pow(1.0 - abs(dot(normalize(NORMAL),VIEW)), 4.0);
	ALBEDO = vec3(0.46,0.81,1.0);
	ALPHA = 0.052 + 0.31*fresnel;
}
