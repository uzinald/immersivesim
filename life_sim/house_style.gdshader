shader_type canvas_item;
render_mode unshaded, blend_disabled;

uniform sampler2D scene : hint_screen_texture, filter_linear, repeat_disable;
uniform float sunset : hint_range(0.0, 1.0) = 0.0;

uniform float banding = 0.74;
uniform float shadow_tint = 1.0;

float value(vec3 c) {
	return dot(c, vec3(0.25, 0.65, 0.10));
}

void fragment() {
	vec2 uv = SCREEN_UV;
	// Keep the line weight close to one pixel at 1080p.
	vec2 px = SCREEN_PIXEL_SIZE * max(1.0, 1.15 / (1080.0 * SCREEN_PIXEL_SIZE.y));
	vec3 center = texture(scene, uv).rgb;
	vec3 left = texture(scene, uv - vec2(px.x, 0.0)).rgb;
	vec3 right = texture(scene, uv + vec2(px.x, 0.0)).rgb;
	vec3 up = texture(scene, uv - vec2(0.0, px.y)).rgb;
	vec3 down = texture(scene, uv + vec2(0.0, px.y)).rgb;
	vec3 average = (left + right + up + down) * 0.25;
	float edge = length(vec2(value(left-right), value(up-down)));

	// Smooth fine texture within a surface, keeping high contrast boundaries crisp.
	vec3 paint = mix(center, average, 0.58 * (1.0-smoothstep(0.04, 0.19, edge)));
	float y = value(paint);
	float shade = 1.0-smoothstep(0.18, 0.72, y);
	vec3 ink = vec3(0.15, 0.095, 0.16);
	float line = smoothstep(0.135, 0.39, edge);
	// Band the final illumination so overlapping lamps keep a single set of shadow steps.
	float levels = 7.0 * y;
	float feather = clamp(fwidth(levels)*0.55, 0.18, 0.49);
	float step_y = (floor(levels)+smoothstep(0.5-feather, 0.5+feather, fract(levels)))/7.0;
	// Keep near-white gradients around windows and ceiling fixtures continuous.
	paint += (step_y-y)*banding*(1.0-smoothstep(0.61,0.9,y));
	paint = mix(vec3(value(paint)), paint, 1.19);
	paint += vec3(0.02, 0.018, 0.075) * shade * shadow_tint;
	line *= 0.74;

	// Warm the highlights and cool the shadows as the sun drops.
	vec3 evening = ((paint-0.5)*1.12+0.46)*vec3(0.94, 0.96, 1.06);
	evening += mix(vec3(0.132, 0.005, -0.09),vec3(0.067, 0.052, 0.19),shade);
	paint = mix(paint,evening,sunset);
	vec2 radius = uv-0.5;
	paint *= 1.0-0.15*dot(radius,radius);
	COLOR = vec4(mix(paint,ink,line),1.0);
}
