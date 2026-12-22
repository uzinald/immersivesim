shader_type canvas_item;
// Foil sheen over a hovered card, and a paper-ash dissolve for burned out ones.

uniform float sheen = 0.0;
uniform float burn = 0.0;
uniform float seed = 0.0;
uniform vec2 card_size = vec2(176.0, 316.0);

varying vec2 local;

void vertex() {
	local = VERTEX;
}

float noise(vec2 p) {
	return fract(sin(dot(floor(p), vec2(12.9898, 78.233)) + seed) * 43758.5453);
}

void fragment() {
	vec2 uv = local / card_size;
	float along = uv.x * 0.75 + uv.y * 0.45;
	float band = smoothstep(0.16, 0.0, abs(along - fract(TIME * 0.45) * 2.6 + 0.6));
	vec3 tint = 0.5 + 0.5 * cos(vec3(0.0, 2.1, 4.2) + along * 5.0 + TIME);
	COLOR.rgb *= 1.0 + sheen * band * (0.30 + tint * 0.35);
	if (burn > 0.0) {
		float grain = noise(local / 5.0) * 0.45 + (1.0 - uv.y) * 0.55;
		float edge = grain - (1.0 - burn * 0.75);
		float grey = dot(COLOR.rgb, vec3(0.3, 0.59, 0.11));
		COLOR.rgb = mix(COLOR.rgb, vec3(grey * 0.45), burn);
		if (edge > 0.0) {
			COLOR.rgb = mix(vec3(1.0, 0.45, 0.1), vec3(0.08), clamp(edge * 9.0, 0.0, 1.0));
		}
	}
}
