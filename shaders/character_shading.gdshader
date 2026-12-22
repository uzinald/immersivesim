shader_type canvas_item;

uniform vec2 surface_origin;
uniform vec2 surface_size = vec2(1.0);
uniform sampler2D height_map : filter_linear, repeat_disable;
uniform bool use_height = false;
uniform float baseline_shading = 0.0;
uniform vec4 shadow_color : source_color = vec4(0.8784314, 0.5960784, 0.5411765, 1.0);
uniform sampler2D belly_shading : source_color, filter_linear, repeat_disable;
uniform bool use_belly_art = false;
uniform vec2 belly_art_size = vec2(1.0);
uniform bool use_belly_transition = false;
uniform sampler2D belly_next_art : source_color, filter_linear, repeat_disable;
uniform sampler2D belly_next_shading : source_color, filter_linear, repeat_disable;
uniform sampler2D belly_landmark_map : filter_linear, repeat_disable;
uniform sampler2D belly_positions : filter_nearest, repeat_disable;
uniform sampler2D belly_reveal_map : filter_linear, repeat_disable;
uniform float belly_transition = 0.0; // stage position: 0 = stage 1, 1 = stage 2, 2 = stage 3
uniform sampler2D belly_next_art_2 : source_color, filter_linear, repeat_disable;
uniform sampler2D belly_next_shading_2 : source_color, filter_linear, repeat_disable;
uniform sampler2D belly_landmark_map_2 : filter_linear, repeat_disable;
uniform bool has_belly_step_2 = false;
// Line morphing (tools/make_line_morphs.py): one atlas row per weight. Columns: ink-free base colour,
// ink-free painted colour, then red = distance to the stroke, green = half width, blue = silhouette.
uniform sampler2D belly_ink : filter_linear, repeat_disable;
uniform bool use_belly_ink = false;
const vec2 INK_ORIGIN = vec2(848.0, 1456.0);
const vec2 INK_SIZE = vec2(912.0, 576.0);
const vec3 INK_COLOR = vec3(0.129, 0.110, 0.180);
#include "res://shaders/ink_morph.gdshaderinc"
// Distance-to-line maps (see tools/generate_line_maps.gd). They let the touch warp stretch the painted
// shading without ever pulling it off a drawn line (silhouette outline, ribs, navel).
uniform sampler2D belly_line_first : filter_linear, repeat_disable;
uniform sampler2D belly_line_next : filter_linear, repeat_disable;
uniform sampler2D belly_line_third : filter_linear, repeat_disable;
uniform bool use_line_maps = false;
const vec2 LINE_MAP_ORIGIN = vec2(900.0, 1450.0);
const vec2 LINE_MAP_SIZE = vec2(800.0, 560.0);
const float LINE_MAP_MAX = 256.0;
// The shading may slide at most this fraction of the way to the nearest line, so it can neither
// cross a line nor open a gap against it.
const float LINE_WARP_SLOPE = 0.6;
// The press moves the shading this much vertically relative to the raw dent slope.
const float WARP_VERTICAL_SCALE = 0.6;
uniform float layer_opacity = 1.0;
uniform bool split_reveal = false;
uniform bool front_reveal = false;
uniform vec2 pressure_uv = vec2(0.5);
uniform float pressure_radius = 100.0;
uniform float pressure_depth = 0.0;
// Belly touch model: directional dent, bulge ring and cel-shadow shift.
uniform bool use_press_model = false;
uniform vec3 light_dir = vec3(-0.35, -0.5, 1.0);
uniform float height_strength = 120.0;
uniform vec2 press_drag = vec2(0.0);
uniform float press_dent_depth = 0.8;
uniform float press_bulge = 0.5;
uniform float press_shade_strength = 0.85;
uniform float press_contact_shadow = 0.3;
uniform bool use_art_transition = false;
uniform sampler2D next_art : source_color, filter_linear, repeat_disable;
uniform sampler2D landmark_map : filter_linear, repeat_disable;
uniform sampler2D surface_positions : filter_nearest, repeat_disable;
uniform float transition = 0.0;
uniform sampler2D next_art_2 : source_color, filter_linear, repeat_disable;
uniform sampler2D landmark_map_2 : filter_linear, repeat_disable;
uniform bool has_step_2 = false;

uniform bool use_cast = false;
uniform bool use_second_cast = false;
uniform sampler2D cast_texture_a : filter_linear, repeat_disable;
uniform sampler2D cast_texture_b : filter_linear, repeat_disable;
uniform vec2 cast_origin_a;
uniform vec2 cast_size_a = vec2(1.0);
uniform vec2 cast_origin_b;
uniform vec2 cast_size_b = vec2(1.0);
uniform vec2 cast_pivot_a;
uniform vec2 cast_pivot_b;
uniform float cast_angle_a = 0.0;
uniform float cast_angle_b = 0.0;
uniform float cast_angle_b_right = 0.0;
uniform vec2 cast_pivot_b_right;
uniform bool split_second_cast = false;
uniform vec2 cast_offset = vec2(4.0, 25.0);
uniform float cast_blur = 16.0;
uniform float cast_strength = 0.3;

varying vec2 mesh_position;
varying vec4 tint; // modulate, so that a hidden part hides its stage-2 art too

void vertex() {
	tint = COLOR;
	if (use_belly_transition) {
		vec2 grid = vec2(textureSize(belly_positions, 0));
		mesh_position = surface_origin + texture(belly_positions, (UV * (grid - 1.0) + 0.5) / grid).rg;
	} else if (use_art_transition) {
		vec2 grid = vec2(textureSize(surface_positions, 0));
		mesh_position = surface_origin + texture(surface_positions, (UV * (grid - 1.0) + 0.5) / grid).rg;
	} else {
		mesh_position = surface_origin + VERTEX;
	}
}

float line_distance(sampler2D map, vec2 point) {
	vec2 uv = (point - LINE_MAP_ORIGIN) / LINE_MAP_SIZE;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	float v = texture(map, uv).r;
	return LINE_MAP_MAX * v * v;
}

float mask_at(sampler2D source, vec2 origin, vec2 size, vec2 point) {
	vec2 uv = (point - origin) / size;
	if (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) {
		return 0.0;
	}
	return texture(source, uv).a;
}

vec2 unrotate(vec2 point, vec2 pivot, float angle) {
	vec2 p = point - pivot;
	float c = cos(angle);
	float s = sin(angle);
	return pivot + vec2(c * p.x + s * p.y, -s * p.x + c * p.y);
}

float soft_mask(sampler2D source, vec2 origin, vec2 size, vec2 point) {
	vec2 x = vec2(cast_blur, 0.0);
	vec2 y = vec2(0.0, cast_blur);
	return mask_at(source, origin, size, point) * 0.2
		+ (mask_at(source, origin, size, point + x)
		+ mask_at(source, origin, size, point - x)
		+ mask_at(source, origin, size, point + y)
		+ mask_at(source, origin, size, point - y)) * 0.12
		+ (mask_at(source, origin, size, point + x + y)
		+ mask_at(source, origin, size, point + x - y)
		+ mask_at(source, origin, size, point - x + y)
		+ mask_at(source, origin, size, point - x - y)) * 0.08;
}

// p is measured from the contact point in units of pressure_radius.
// x: dent under the finger, y: bulge ring around it, z: flesh piling up ahead of a drag.
vec3 press_shape_p(vec2 p) {
	float speed = clamp(length(press_drag), 0.0, 1.0);
	vec2 dir = speed > 0.001 ? normalize(press_drag) : vec2(1.0, 0.0);
	vec2 q = vec2(dot(p, dir), dot(p, vec2(-dir.y, dir.x)));
	float elong = 1.0 + 1.2 * speed;
	// While dragging, the dent trails behind the fingertip instead of sitting under it.
	float trail = q.x + 0.45 * speed;
	float dent = exp(-2.0 * (trail * trail / (elong * elong) + q.y * q.y));
	// A still press gets only a faint ring; a drag turns it into a crescent of flesh bunched ahead.
	float ring_distance = (length(p) - 1.3) / 0.6;
	float ring = exp(-ring_distance * ring_distance);
	ring *= mix(0.35, smoothstep(-0.8, 0.9, q.x), speed);
	vec2 ahead = p - dir * speed;
	float lead = exp(-2.0 * dot(ahead, ahead)) * speed;
	return vec3(dent, ring, lead);
}

vec3 press_shape(vec2 uv) {
	return press_shape_p((uv - pressure_uv) * surface_size / pressure_radius);
}

// Height change caused by the touch, in the same units as height_at()'s press term.
float press_field(vec2 p) {
	vec3 shape = press_shape_p(p);
	return -shape.x + press_bulge * (0.55 * shape.y + 0.6 * shape.z);
}

// Existing painted shading is not recoloured; it is slid along the slope of the press field, so its
// shadow and light edges are pulled into the dent and pushed aside by the bulge (a crease toward the
// pressure point). Returns the lookup shift in surface pixels.
vec2 press_warp(vec2 uv) {
	vec2 p = (uv - pressure_uv) * surface_size / pressure_radius;
	float e = 0.06;
	vec2 slope = vec2(
		press_field(p + vec2(e, 0.0)) - press_field(p - vec2(e, 0.0)),
		press_field(p + vec2(0.0, e)) - press_field(p - vec2(0.0, e))) / (2.0 * e);
	return slope * pressure_radius * pressure_depth * press_dent_depth * press_shade_strength * 0.5;
}

float height_at(vec2 uv, bool pressed) {
	float h = texture(height_map, clamp(uv, vec2(0.0), vec2(1.0))).r;
	if (pressed) {
		if (use_press_model) {
			vec3 shape = press_shape(uv);
			h += pressure_depth * press_dent_depth * (pressure_radius / 160.0) * (-shape.x + press_bulge * (0.55 * shape.y + 0.6 * shape.z));
		} else {
			vec2 distance_from_pressure = (uv - pressure_uv) * surface_size / pressure_radius;
			h *= 1.0 - pressure_depth * exp(-2.0 * dot(distance_from_pressure, distance_from_pressure));
		}
	}
	return h;
}

float illumination(vec2 uv, bool pressed) {
	// A wider sampling step smooths out the 8-bit banding of the height map.
	float reach = use_press_model ? 4.0 : 1.0;
	vec2 step_uv = reach / surface_size;
	float dx = (height_at(uv + vec2(step_uv.x, 0.0), pressed)
		- height_at(uv - vec2(step_uv.x, 0.0), pressed)) / (2.0 * reach);
	float dy = (height_at(uv + vec2(0.0, step_uv.y), pressed)
		- height_at(uv - vec2(0.0, step_uv.y), pressed)) / (2.0 * reach);
	vec3 normal = normalize(vec3(-dx * height_strength, -dy * height_strength, 1.0));
	return dot(normal, normalize(light_dir));
}

vec3 ink_sample(int stage, float column, vec2 position) {
	vec2 pixel = clamp(position - INK_ORIGIN, vec2(0.5), INK_SIZE - 0.5);
	return texture(belly_ink, (pixel + vec2(column, float(stage)) * INK_SIZE)
		/ (INK_SIZE * vec2(3.0, 3.0))).rgb;
}

void fragment() {
	vec4 original = COLOR;
	vec2 first_position = surface_origin + UV * surface_size;
	vec2 next_art_uv = vec2(0.0);
	vec2 next_position = vec2(0.0);
	if (use_art_transition) {
		vec2 offset = (texture(landmark_map, UV).rg * 255.0 - vec2(128.0)) * 0.8;
		vec2 mapped_position = first_position + offset;
		float blend = min(transition, 1.0);
		vec4 next_color;
		if (has_step_2 && transition > 1.0) {
			blend = min(transition - 1.0, 1.0);
			vec2 offset_2 = (texture(landmark_map_2, UV).rg * 255.0 - vec2(128.0)) * 0.8;
			original = texture(next_art, mix(mesh_position, mapped_position, smoothstep(0.0, 0.2, blend)) / vec2(2600.0, 3600.0)) * tint;
			next_color = texture(next_art_2, mix(mapped_position + offset_2, mesh_position, smoothstep(0.8, 1.0, blend)) / vec2(2600.0, 3600.0)) * tint;
		} else {
			next_color = texture(next_art, mix(mapped_position, mesh_position, smoothstep(0.8, 1.0, blend)) / vec2(2600.0, 3600.0)) * tint;
		}
		float alpha = mix(original.a, next_color.a, blend);
		vec3 premultiplied = mix(original.rgb * original.a, next_color.rgb * next_color.a, blend);
		original = vec4(premultiplied / max(alpha, 0.00001), alpha);
		if (use_ink) {
			bool later = has_step_2 && transition > 1.0;
			vec2 source = ink_source(landmark_map, landmark_map_2, min(transition, 1.0),
				later ? min(transition - 1.0, 1.0) : 0.0, surface_origin, surface_size, first_position,
				mesh_position);
			vec2 source_uv = (source - surface_origin) / surface_size;
			vec2 from_position = source;
			vec2 to_position = source + (textureLod(landmark_map, source_uv, 0.0).rg * 255.0 - vec2(128.0)) * 0.8;
			if (later) {
				from_position = to_position;
				to_position += (textureLod(landmark_map_2, source_uv, 0.0).rg * 255.0 - vec2(128.0)) * 0.8;
			}
			vec4 morphed = ink_morph(later ? 1 : 0, later ? min(transition - 1.0, 1.0) : min(transition, 1.0),
				from_position, to_position, max(fwidth(first_position.x), 1.0)) * tint;
			if (ink_covers(from_position)) {
				original = morphed;
			}
		}
	}
	// The two drawings being blended: stage 1 -> 2, or stage 2 -> 3.
	bool second_step = has_belly_step_2 && belly_transition > 1.0;
	float belly_blend = second_step ? min(belly_transition - 1.0, 1.0) : min(belly_transition, 1.0);
	vec2 from_position = first_position;
	bool inked = use_belly_art && use_belly_transition && use_belly_ink;
	float line_cover = 0.0;
	if (inked) {
		// Both drawings are sampled on matching strokes, so one line is drawn between them.
		next_position = first_position + (texture(belly_landmark_map, UV).rg * 255.0 - vec2(128.0)) * 0.8;
		if (second_step) {
			from_position = next_position;
			next_position += (texture(belly_landmark_map_2, UV).rg * 255.0 - vec2(128.0)) * 0.8;
		}
		next_art_uv = next_position / belly_art_size;
		int stage = second_step ? 1 : 0;
		vec3 field = mix(ink_sample(stage, 2.0, from_position), ink_sample(stage + 1, 2.0, next_position),
			belly_blend);
		float line_distance_px = field.r * 32.0;
		float half_width = field.g * 16.0;
		float softness = max(fwidth(first_position.x), 1.0);
		line_cover = clamp((half_width - line_distance_px) / softness + 0.5, 0.0, 1.0)
			* clamp(half_width, 0.0, 1.0);
		float inside = clamp((field.b * 64.0 - 32.0) / softness + 0.5, 0.0, 1.0);
		original = vec4(mix(ink_sample(stage, 0.0, from_position), ink_sample(stage + 1, 0.0, next_position),
			belly_blend), max(inside, line_cover)) * tint;
	} else if (use_belly_transition) {
		vec2 offset = (texture(belly_landmark_map, UV).rg * 255.0 - vec2(128.0)) * 0.8;
		vec2 mapped_position = first_position + offset;
		if (second_step) {
			vec2 offset_2 = (texture(belly_landmark_map_2, UV).rg * 255.0 - vec2(128.0)) * 0.8;
			from_position = mix(mesh_position, mapped_position, smoothstep(0.0, 0.2, belly_blend));
			next_position = mix(mapped_position + offset_2, mesh_position, smoothstep(0.8, 1.0, belly_blend));
			original = texture(belly_next_art, from_position / belly_art_size) * tint;
		} else {
			next_position = mix(mapped_position, mesh_position, smoothstep(0.8, 1.0, belly_blend));
		}
		next_art_uv = next_position / belly_art_size;
		vec4 next_color = second_step ? texture(belly_next_art_2, next_art_uv) * tint : texture(belly_next_art, next_art_uv);
		float alpha = mix(original.a, next_color.a, belly_blend);
		vec3 premultiplied = mix(original.rgb * original.a, next_color.rgb * next_color.a, belly_blend);
		original = vec4(premultiplied / max(alpha, 0.00001), alpha);
	}
	float shadow = 0.0;
	float highlight = 0.0;
	float pressure_shadow = 0.0;
	float press_delta = 0.0;
	float press_contact = 0.0;
	if (use_cast) {
		vec2 point = surface_origin + UV * surface_size - cast_offset;
		float mask = soft_mask(cast_texture_a, cast_origin_a, cast_size_a,
			unrotate(point, cast_pivot_a, cast_angle_a));
		if (use_second_cast) {
			bool use_right = split_second_cast && point.x > 1300.0;
			float second = soft_mask(cast_texture_b, cast_origin_b, cast_size_b,
				unrotate(point, use_right ? cast_pivot_b_right : cast_pivot_b,
					use_right ? cast_angle_b_right : cast_angle_b));
			mask = 1.0 - (1.0 - mask) * (1.0 - second);
		}
		shadow += mask * cast_strength;
	}
	if (use_height && (baseline_shading > 0.0 || pressure_depth > 0.0)) {
		float base_light = illumination(UV, false);
		shadow += max(0.0, 0.85 - base_light) * baseline_shading;
		if (pressure_depth > 0.0) {
			float pressed_light = illumination(UV, true);
			if (!use_press_model) {
				pressure_shadow = (base_light - pressed_light) * 0.65;
				highlight = clamp((pressed_light - base_light) * 0.12, 0.0, 0.08);
			}
		}
	}
	if (use_belly_art) {
		vec2 art_uv = (surface_origin + UV * surface_size) / belly_art_size;
		vec2 warp_uv = vec2(0.0);
		if (use_press_model && pressure_depth > 0.0) {
			vec2 warp_px = press_warp(UV);
			warp_px.y *= WARP_VERTICAL_SCALE;
			if (use_line_maps) {
				float line_dist;
				if (second_step) {
					line_dist = mix(line_distance(belly_line_next, from_position),
						line_distance(belly_line_third, next_position), belly_blend);
				} else {
					line_dist = line_distance(belly_line_first, first_position);
					if (use_belly_transition) {
						line_dist = mix(line_dist, line_distance(belly_line_next, next_position), belly_blend);
					}
				}
				float allowed = LINE_WARP_SLOPE * line_dist;
				float warp_length = length(warp_px);
				if (warp_length > allowed) {
					warp_px *= allowed / max(warp_length, 0.0001);
				}
			}
			warp_uv = warp_px / belly_art_size;
		}
		vec4 painted = second_step ? texture(belly_next_shading, from_position / belly_art_size + warp_uv)
			: texture(belly_shading, art_uv + warp_uv);
		if (inked) {
			int stage = second_step ? 1 : 0;
			vec2 warp_px = warp_uv * belly_art_size;
			painted = vec4(mix(ink_sample(stage, 1.0, from_position + warp_px),
				ink_sample(stage + 1, 1.0, next_position + warp_px), belly_blend), 1.0);
		} else if (use_belly_transition) {
			vec4 next_painted = second_step ? texture(belly_next_shading_2, next_art_uv + warp_uv)
				: texture(belly_next_shading, next_art_uv + warp_uv);
			float alpha = mix(painted.a, next_painted.a, belly_blend);
			vec3 premultiplied = mix(painted.rgb * painted.a, next_painted.rgb * next_painted.a, belly_blend);
			painted = vec4(premultiplied / max(alpha, 0.00001), alpha);
		}
		vec3 shaded = mix(original.rgb, painted.rgb, painted.a);
		shaded = mix(shaded, original.rgb, clamp(-pressure_shadow, 0.0, 1.0));
		shaded = mix(shaded, shaded * vec3(0.75, 0.68, 0.68),
			clamp(pressure_shadow, 0.0, 1.0));
		shaded = mix(shaded, INK_COLOR * tint.rgb, line_cover);
		float reveal = 1.0;
		if (split_reveal && belly_transition > 0.0) {
			vec2 limits = texture(belly_reveal_map, vec2(UV.x, 0.5)).rg;
			float reveal_progress = min(belly_transition, 1.0);
			float edge = mix(limits.x, limits.y, reveal_progress);
			float distance = (UV.y - edge) * surface_size.y;
			float front_mask = 1.0 - smoothstep(-0.5, 0.5, distance);
			float stroke = smoothstep(-3.0, -1.5, distance) * front_mask;
			float complete = smoothstep(0.98, 1.0, reveal_progress);
			front_mask = mix(front_mask, 1.0, complete);
			reveal = front_reveal ? front_mask : 1.0 - front_mask;
			if (front_reveal) {
				shaded = mix(shaded, vec3(0.11, 0.08, 0.15), stroke * (1.0 - complete));
			}
		}
		COLOR = vec4(mix(shaded, vec3(1.0), highlight), original.a * layer_opacity * reveal);
	} else {
		COLOR = vec4(mix(mix(original.rgb, min(original.rgb, shadow_color.rgb),
			clamp(shadow + pressure_shadow, 0.0, 1.0)), vec3(1.0), highlight), original.a);
	}
}
