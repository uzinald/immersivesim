// Line-art morphing for staged drawings (data from tools/make_ink_morphs.py).
// Atlas cells (5 x 2): colour w1 w2 w3, shape w1 w2 / shape w3, lines 1>2 from, to, lines 2>3 from, to.
uniform sampler2D ink_atlas : filter_linear, repeat_disable;
uniform bool use_ink = false;
uniform vec2 ink_origin = vec2(0.0);
uniform vec2 ink_size = vec2(1.0);
uniform vec3 ink_color = vec3(0.13, 0.11, 0.18);

const vec3 INK_TONE_LIGHT = vec3(0.878, 0.596, 0.541);
const vec3 INK_TONE_DARK = vec3(0.878, 0.596, 0.541);

bool ink_covers(vec2 position) {
	return all(greaterThanEqual(position, ink_origin)) && all(lessThan(position, ink_origin + ink_size));
}

vec2 ink_shift(sampler2D map_1, sampler2D map_2, float t1, float t2, vec2 uv) {
	vec2 moved = (textureLod(map_1, uv, 0.0).rg * 255.0 - vec2(128.0)) * 0.8 * t1;
	if (t2 > 0.0) {
		moved += (textureLod(map_2, uv, 0.0).rg * 255.0 - vec2(128.0)) * 0.8 * t2;
	}
	return moved;
}

// The stage-1 pixel that the two maps carry to `target`, solved per pixel (Newton) because a coarse
// mesh is only exact at its vertices and lines would be read from the wrong place.
vec2 ink_source(sampler2D map_1, sampler2D map_2, float t1, float t2, vec2 origin, vec2 size, vec2 guess,
		vec2 target) {
	vec2 p = guess;
	const float H = 6.0;
	for (int i = 0; i < 5; i++) {
		vec2 moved = ink_shift(map_1, map_2, t1, t2, (p - origin) / size);
		vec2 dx = (ink_shift(map_1, map_2, t1, t2, (p + vec2(H, 0.0) - origin) / size) - moved) / H;
		vec2 dy = (ink_shift(map_1, map_2, t1, t2, (p + vec2(0.0, H) - origin) / size) - moved) / H;
		vec2 miss = p + moved - target;
		float a = 1.0 + dx.x, b = dy.x, c = dx.y, d = 1.0 + dy.y;
		float det = max(a * d - b * c, 0.3);
		vec2 step_to = vec2(d * miss.x - b * miss.y, a * miss.y - c * miss.x) / det;
		p -= step_to * min(1.0, 24.0 / max(length(step_to), 0.001));
	}
	return p;
}

vec4 ink_cell(int column, int row, vec2 position) {
	vec2 pixel = clamp(position - ink_origin, vec2(0.5), ink_size - 0.5);
	return texture(ink_atlas, (pixel + vec2(float(column), float(row)) * ink_size) / (ink_size * vec2(5.0, 2.0)));
}

float ink_stroke(float half_width, float distance_px, float softness) {
	return clamp((half_width - distance_px) / softness + 0.5, 0.0, 1.0) * clamp(half_width, 0.0, 1.0);
}

// step_index 0 = stage 1 -> 2, 1 = stage 2 -> 3. `from_position` and `to_position` are the canvas
// pixels of this fragment in the two drawings.
vec4 ink_morph(int step_index, float blend, vec2 from_position, vec2 to_position, float softness) {
	vec4 shape_a = step_index == 0 ? ink_cell(3, 0, from_position) : ink_cell(4, 0, from_position);
	vec4 shape_b = step_index == 0 ? ink_cell(4, 0, to_position) : ink_cell(0, 1, to_position);
	vec4 shape = mix(shape_a, shape_b, blend);
	vec4 painted = mix(ink_cell(step_index, 0, from_position), ink_cell(step_index + 1, 0, to_position), blend);
	vec3 colour = painted.rgb;
	// Each line keeps its own darkness (a black body outline beside purple garment lines).
	vec3 stroke_color = ink_color * max(painted.a * 255.0 - 32.0, 0.0) / 223.0 * 2.0;
	// Flat colour bands move as one edge.
	float light_band = mix(shape_a.b, shape_b.b, blend) * 256.0 - 128.0;
	float dark_band = (mix(shape_a.a, shape_b.a, blend) * 255.0 - 32.0) / 223.0 * 256.0 - 128.0;
	colour = mix(colour, INK_TONE_LIGHT, clamp(light_band / softness + 0.5, 0.0, 1.0));
	colour = mix(colour, INK_TONE_DARK, clamp(dark_band / softness + 0.5, 0.0, 1.0));

	vec4 a = ink_cell(1 + 2 * step_index, 1, from_position);
	vec4 b = ink_cell(2 + 2 * step_index, 1, to_position);
	float line = ink_stroke(mix(a.g, b.g, blend) * 16.0, mix(a.r, b.r, blend) * 32.0, softness);
	// Lines with no partner taper away, or in.
	float lone_a = max(a.a * 255.0 - 32.0, 0.0) / 223.0 * 16.0;
	float lone_b = max(b.a * 255.0 - 32.0, 0.0) / 223.0 * 16.0;
	line = max(line, ink_stroke(lone_a * (1.0 - blend), a.b * 32.0, softness));
	line = max(line, ink_stroke(lone_b * blend, b.b * 32.0, softness));

	float silhouette = shape.r * 64.0 - 32.0;
	float ramp = max(shape.g * 24.0, softness);
	float alpha = max(clamp(silhouette / ramp + 0.5, 0.0, 1.0), line);
	return vec4(mix(colour, stroke_color, line), alpha);
}
