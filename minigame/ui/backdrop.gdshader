shader_type canvas_item;
// The office behind the table: woven carpet, slow window light, a vignette and a deadline pulse.

uniform float alarm = 0.0;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5453);
}

void fragment() {
	vec2 px = FRAGCOORD.xy;
	vec3 col = mix(vec3(0.17, 0.16, 0.23), vec3(0.11, 0.13, 0.19), UV.y);
	float weave = step(0.5, fract((px.x + px.y) / 14.0)) * step(0.5, fract((px.x - px.y) / 14.0));
	col += weave * 0.012 + (hash(floor(px / 3.0)) - 0.5) * 0.018;
	float blinds = smoothstep(0.35, 0.65, fract(UV.x * 3.0 - UV.y * 1.3 + sin(TIME * 0.07) * 0.4));
	col += vec3(0.05, 0.04, 0.02) * blinds * (1.0 - UV.y);
	float edge = distance(UV, vec2(0.5));
	col *= 1.0 - smoothstep(0.45, 0.85, edge) * 0.55;
	col = mix(col, vec3(0.55, 0.05, 0.05), alarm * smoothstep(0.3, 0.75, edge) * (0.55 + 0.45 * sin(TIME * 7.0)));
	COLOR = vec4(col, 1.0);
}
