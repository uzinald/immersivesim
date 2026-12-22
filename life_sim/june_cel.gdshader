shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D diffuse_map : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D detail_map : hint_normal, filter_linear_mipmap, repeat_enable;
uniform bool skin = false;
uniform bool hair = false;

// Only the head sets these. The hull outline can't see the jaw against the neck.
uniform float jaw_width = 0.0;
uniform mat4 head_from_world;
uniform vec3 ink : source_color = vec3(0.085, 0.045, 0.105);
// Lighting controls, set from june_look.gd. "color_depth" multiplies the pigment in a
// second time (1 was the old, muddier skin; cloth and hair were tuned with it).
uniform vec3 lit_color : source_color = vec3(0.880, 0.822, 0.787);
uniform vec3 shade_color : source_color = vec3(0.528, 0.359, 0.323);
uniform float intensity = 1.0;
uniform float contrast = 1.0;
uniform float saturation = 1.0;
uniform float brightness = 1.0;
uniform float warmth = 0.0;
uniform float highlight = 0.24;
uniform float shadow_edge = 0.16;
uniform float softness = 0.0;
uniform float color_depth = 1.0;
uniform float ambient = 1.0;
uniform float fill = 0.0;
uniform float light_tint = 1.0;
uniform float rim = 0.0;
uniform float detail = 1.0;
uniform float fold_width_mm = 4.0;
uniform float creases = 1.0;

varying vec3 head_rest;
varying float eye_side;

// June's heaviness, 0..1. Drives the skin creases below.
uniform float heft = 0.0;
varying vec3 body_rest;
uniform vec3 full_tint : source_color = vec3(1.0, 0.35, 0.48);
varying float belly_flush;

// Fold profile in rest metres. Keep the contact narrow inside a soft hollow.
float hollow(float distance, float width) {
	float t = distance / width;
	return exp(-t * t);
}

// Height in metres, recess depth for occlusion, and navel depth for ink.
vec3 relief(vec3 rest) {
	float x = abs(rest.x);
	float y = rest.y;
	float growth = smoothstep(0.0, 1.0, heft);

	// The small upper rolls pinch only at the flanks, leaving the centre open.
	float side = smoothstep(0.065, 0.162, x);
	float outer = max(x - 0.17, 0.0);
	float waist = y - (1.173 - 0.041 * side + 3.0 * outer * outer);
	float tuck = smoothstep(0.065, 0.148, x) * (1.0 - smoothstep(0.183, 0.234, x));
	float upper = tuck * hollow(waist, 0.012);
	float cushion = tuck * hollow(waist - 0.033, 0.029);

	vec2 dome = vec2(x / 0.128, (y - 1.087) / 0.094);
	float roundness = exp(-dot(dome, dome));

	// A short hood over the navel widens as the belly fills out.
	float span = x / mix(0.012, 0.037, growth);
	float lip = y - 1.069 + 0.015 * span;
	float navel = (1.0 - smoothstep(0.32, 1.0, span)) * hollow(lip, 0.004);
	float navel_depth = mix(0.46, 1.28, growth) * navel;
	float depth = growth * 0.92 * upper + navel_depth;
	float height = growth * (0.038 * roundness + 0.009 * cushion) - 0.0038 * depth;
	return vec3(height, depth, navel_depth);
}

#include "june_follow.gdshaderinc"

void vertex() {
	drape(VERTEX, NORMAL, UV, MODEL_MATRIX);
	body_rest = CUSTOM1.xyz;
	belly_flush = fill_belly(VERTEX, NORMAL, CUSTOM1, MODEL_MATRIX);
	rest_belly(VERTEX, NORMAL, VERTEX_ID, MODEL_MATRIX);
	VERTEX = jiggle(follow_through(VERTEX, NORMAL, CUSTOM0.w), CUSTOM0.xyz, MODEL_MATRIX);
	head_rest = (head_from_world * MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	vec3 eye = (head_from_world * INV_VIEW_MATRIX[3]).xyz - vec3(0.0, 1.69, 0.04);
	eye_side = normalize(eye).x;
	VERTEX = raise(VERTEX, MODELVIEW_MATRIX);
}

// One side of the jaw from chin to ear: points and normals sampled from the
// exported head. Width is measured along the skin, so depth error doesn't break it.
float jaw_line(vec3 point) {
	const vec3 path[10] = {
		vec3(0.0, 1.6550, 0.0945), vec3(0.008, 1.6565, 0.0910), vec3(0.016, 1.6600, 0.0865),
		vec3(0.024, 1.6650, 0.0833), vec3(0.032, 1.6697, 0.0787), vec3(0.0440, 1.6780, 0.068),
		vec3(0.0515, 1.6850, 0.055), vec3(0.0558, 1.6920, 0.042), vec3(0.0594, 1.6990, 0.030),
		vec3(0.0615, 1.7070, 0.018)
	};
	const vec3 facing[10] = {
		vec3(0.0, -0.38, 0.92), vec3(0.45, -0.38, 0.80), vec3(0.55, -0.42, 0.72),
		vec3(0.55, -0.52, 0.66), vec3(0.64, -0.59, 0.49), vec3(0.76, -0.57, 0.22),
		vec3(0.83, -0.55, 0.09), vec3(0.87, -0.49, 0.0), vec3(0.90, -0.42, -0.08),
		vec3(0.89, -0.43, -0.07)
	};
	// Seen from the side, the near line drops to a flatter one under the jaw.
	float turn = smoothstep(0.2, 0.8, eye_side * sign(point.x));
	// Height above that line, turned into a distance along the skin.
	float rise = point.y - mix(1.669, 1.6505, smoothstep(0.02, 0.095, point.z));
	float slope = length(vec2(dFdx(rise), dFdy(rise))) / max(length(fwidth(point)), 0.00001);
	float under_gap = abs(rise) / max(slope, 0.2);
	float under_width = jaw_width * mix(0.4, 1.15, smoothstep(0.02, 0.05, point.z));
	point.x = abs(point.x);
	float line = 0.0;
	float soft = max(length(fwidth(point)) * 0.5, 0.0001);
	for (int i = 0; i < 9; i++) {
		vec3 span = path[i + 1] - path[i];
		float t = clamp(dot(point - path[i], span) / dot(span, span), 0.0, 1.0);
		vec3 offset = point - path[i] - span * t;
		vec3 normal = normalize(mix(facing[i], facing[i + 1], t));
		float depth = dot(offset, normal);
		float gap = length(offset - normal * depth);
		// Taper towards the ear.
		float width = jaw_width * (1.0 - 0.8 * smoothstep(5.0, 9.0, float(i) + t));
		line = max(line, (1.0 - smoothstep(width - soft, width + soft, gap))
			* (1.0 - smoothstep(0.004, 0.006, abs(depth))));
	}
	float under = (1.0 - smoothstep(under_width - soft, under_width + soft, under_gap))
		* smoothstep(0.015, 0.03, point.z) * step(point.y, 1.69);
	return max(line * (1.0 - turn), under * turn);
}

void fragment() {
	vec3 pigment = texture(diffuse_map, UV).rgb;
	if (skin) {
		// Keep the blush and facial features while shifting the shared skin midtone.
		vec3 pale = vec3(1.0, 0.79, 0.73);
		pigment = pale * pow(pigment / vec3(0.43, 0.21, 0.17), vec3(0.72));
		pigment = min(pigment, vec3(1.05, 0.92, 0.89));
	}
	float line = jaw_width > 0.0 ? jaw_line(head_rest) : 0.0;
	pigment = mix(vec3(dot(pigment, vec3(0.2126, 0.7152, 0.0722))), pigment, saturation);
	pigment = max(pigment * brightness * (vec3(1.0) + warmth * vec3(0.12, 0.0, -0.12)), vec3(0.0));
	if (skin) {
		pigment = mix(pigment, full_tint, belly_flush);
	}
	ALBEDO = pigment * (1.0 - line);
	AO = ambient;
	AO_LIGHT_AFFECT = 0.0;
	ROUGHNESS = 1.0;
	NORMAL_MAP = texture(detail_map, UV).rgb;
	NORMAL_MAP_DEPTH = (skin ? 0.32 : 0.24) * detail;
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
	if (skin && body_rest.y > 0.90 && body_rest.y < 1.27 && body_rest.z > 0.0) {
		// Fade the imported muscle and navel normals under the softer relief.
		float belly = smoothstep(0.90, 0.955, body_rest.y) * (1.0 - smoothstep(1.20, 1.26, body_rest.y))
			* smoothstep(0.015, 0.115, body_rest.z);
		NORMAL_MAP_DEPTH *= 1.0 - belly * min(creases, 1.0) * mix(0.62, 1.0, heft);
		vec3 shape = relief(body_rest) * creases * belly;
		vec3 across = dFdx(VERTEX);
		vec3 down = dFdy(VERTEX);
		vec3 r1 = cross(down, NORMAL);
		vec3 r2 = cross(NORMAL, across);
		float det = dot(across, r1);
		vec3 slope = sign(det) * (dFdx(shape.x) * r1 + dFdy(shape.x) * r2);
		// Collapsed screen-space derivatives leave no direction to normalize.
		vec3 relief_normal = abs(det) * NORMAL - slope;
		if (dot(relief_normal, relief_normal) > 0.0) {
			NORMAL = normalize(relief_normal);
		}
		// Keep ink inside the navel. The flanks only affect normals and occlusion.
		float aa = clamp(fwidth(shape.z) * 0.5, 0.05, 0.32);
		float threshold = 1.045 - 0.025 * fold_width_mm;
		line = smoothstep(threshold - aa, threshold + aa, shape.z) * min(fold_width_mm, 1.0);
		line *= 0.9;
		ALBEDO *= 1.0 - line;
		AO *= 1.0 - 0.65 * min(shape.y, 1.0);
		AO_LIGHT_AFFECT = 0.38;
	}
	// A flat lift that ignores the room's lamps.
	EMISSION = ink * line + ALBEDO * fill;
}

void light() {
	float facing = dot(NORMAL, LIGHT);
	float feather = clamp(fwidth(facing), 0.012, 0.065) + softness;
	float lit = smoothstep(shadow_edge - feather, shadow_edge + feather, facing);
	float bright = smoothstep(0.76 - feather, 0.76 + feather, facing);
	vec3 ramp = mix(shade_color, lit_color, lit);
	ramp += bright * highlight;
	// Push lit and shaded apart (or together) around a midtone.
	ramp = max((ramp - 0.4) * contrast + 0.4, vec3(0.0));
	// The grazing edge catches a little extra light.
	ramp += rim * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 source = mix(vec3(dot(LIGHT_COLOR, vec3(0.2126, 0.7152, 0.0722))), LIGHT_COLOR, light_tint);
	vec3 energy = source * ATTENUATION * intensity / PI;
	// Godot multiplies DIFFUSE_LIGHT by ALBEDO afterwards.
	DIFFUSE_LIGHT += mix(vec3(1.0), ALBEDO, color_depth) * ramp * energy;
	if (hair) {
		float sheen = 1.0 - smoothstep(0.065, 0.10, abs(dot(NORMAL, VIEW) - 0.73));
		SPECULAR_LIGHT += vec3(0.075, 0.067, 0.095) * sheen * lit * energy;
	} else if (!skin) {
		float gloss = smoothstep(0.68, 0.79, facing);
		SPECULAR_LIGHT += vec3(0.036, 0.032, 0.052) * gloss * energy;
	}
}
