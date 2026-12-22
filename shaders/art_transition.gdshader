shader_type canvas_item;

uniform sampler2D next_art : source_color, filter_linear, repeat_disable;
uniform sampler2D landmark_map : filter_linear, repeat_disable;
uniform sampler2D surface_positions : filter_nearest, repeat_disable;
uniform vec2 surface_origin;
uniform vec2 surface_size;
uniform vec2 canvas_size = vec2(2600.0, 3600.0);
uniform float transition = 0.0; // stage position: 0 = stage 1, 1 = stage 2, 2 = stage 3
uniform sampler2D next_art_2 : source_color, filter_linear, repeat_disable;
uniform sampler2D landmark_map_2 : filter_linear, repeat_disable;
uniform bool has_step_2 = false;
#include "res://shaders/ink_morph.gdshaderinc"

varying vec2 mesh_position;
varying vec4 tint;

void vertex() {
	tint = COLOR;
	vec2 grid = vec2(textureSize(surface_positions, 0));
	mesh_position = surface_origin + texture(surface_positions, (UV * (grid - 1.0) + 0.5) / grid).rg;
}

void fragment() {
	vec4 first = COLOR;
	vec2 offset = (texture(landmark_map, UV).rg * 255.0 - vec2(128.0)) * 0.8;
	vec2 mapped_position = surface_origin + UV * surface_size + offset;
	float blend = min(transition, 1.0);
	vec4 second;
	if (has_step_2 && transition > 1.0) {
		blend = min(transition - 1.0, 1.0);
		vec2 offset_2 = (texture(landmark_map_2, UV).rg * 255.0 - vec2(128.0)) * 0.8;
		first = texture(next_art, mix(mesh_position, mapped_position, smoothstep(0.0, 0.2, blend)) / canvas_size) * tint;
		second = texture(next_art_2, mix(mapped_position + offset_2, mesh_position, smoothstep(0.8, 1.0, blend)) / canvas_size) * tint;
	} else {
		second = texture(next_art, mix(mapped_position, mesh_position, smoothstep(0.8, 1.0, blend)) / canvas_size) * tint;
	}
	float alpha = mix(first.a, second.a, blend);
	vec3 premultiplied = mix(first.rgb * first.a, second.rgb * second.a, blend);
	COLOR = vec4(premultiplied / max(alpha, 0.00001), alpha);
	if (use_ink) {
		bool later = has_step_2 && transition > 1.0;
		vec2 source = ink_source(landmark_map, landmark_map_2, min(transition, 1.0),
			later ? min(transition - 1.0, 1.0) : 0.0, surface_origin, surface_size,
			surface_origin + UV * surface_size, mesh_position);
		vec2 source_uv = (source - surface_origin) / surface_size;
		vec2 from_position = source;
		vec2 to_position = source + (textureLod(landmark_map, source_uv, 0.0).rg * 255.0 - vec2(128.0)) * 0.8;
		if (later) {
			from_position = to_position;
			to_position += (textureLod(landmark_map_2, source_uv, 0.0).rg * 255.0 - vec2(128.0)) * 0.8;
		}
		float softness = max(fwidth(surface_origin.x + UV.x * surface_size.x), 1.0);
		vec4 morphed = ink_morph(later ? 1 : 0, later ? min(transition - 1.0, 1.0) : min(transition, 1.0),
			from_position, to_position, softness) * tint;
		if (ink_covers(from_position)) {
			COLOR = morphed;
		}
	}
}
