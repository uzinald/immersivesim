shader_type canvas_item;
// Frosted glass for UI panels: blurs whatever is drawn behind the rect, tints it, and draws a thin
// rounded rim. Put it on a ColorRect and keep rect_size equal to the rect's size (the menu does).

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform vec2 rect_size = vec2(400.0, 600.0);
uniform vec4 tint : source_color = vec4(0.098, 0.098, 0.137, 0.75); // rgba(25, 25, 35, 0.75)
uniform vec4 border_color : source_color = vec4(0.91, 0.78, 0.52, 0.85);
uniform float radius = 26.0;
uniform float border_width = 1.5;
uniform float edge_softness = 1.0;
uniform float blur_radius = 5.0; // spacing of the blur taps in screen pixels
uniform float blur_lod = 2.5;

void fragment() {
	vec2 half_size = rect_size * 0.5;
	vec2 p = UV * rect_size - half_size;
	vec2 q = abs(p) - (half_size - vec2(radius));
	float d = length(max(q, vec2(0.0))) + min(max(q.x, q.y), 0.0) - radius; // < 0 inside
	float shape = 1.0 - smoothstep(-edge_softness, edge_softness, d);

	vec2 step_px = SCREEN_PIXEL_SIZE * blur_radius;
	vec3 blurred = vec3(0.0);
	for (int x = -1; x <= 1; x++) {
		for (int y = -1; y <= 1; y++) {
			blurred += textureLod(screen_tex, SCREEN_UV + vec2(float(x), float(y)) * step_px, blur_lod).rgb;
		}
	}
	blurred /= 9.0;

	vec3 glass = mix(blurred, tint.rgb, tint.a);
	glass += vec3(0.06) * (1.0 - UV.y) * (1.0 - UV.y); // faint light from the top edge
	float rim = (1.0 - smoothstep(border_width - 0.75, border_width + 0.75, -d)) * shape;
	COLOR = vec4(mix(glass, border_color.rgb, rim * border_color.a), shape);
}
