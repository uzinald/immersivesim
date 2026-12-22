shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;

uniform float width_mm = 4.0;
uniform vec3 ink : source_color = vec3(0.085, 0.045, 0.105);

#include "june_follow.gdshaderinc"

void vertex() {
	drape(VERTEX, NORMAL, UV, MODEL_MATRIX);
	fill_belly(VERTEX, NORMAL, CUSTOM1, MODEL_MATRIX);
	rest_belly(VERTEX, NORMAL, VERTEX_ID, MODEL_MATRIX);
	VERTEX = jiggle(follow_through(VERTEX, NORMAL, CUSTOM0.w), CUSTOM0.xyz, MODEL_MATRIX);
	VERTEX = raise(VERTEX, MODELVIEW_MATRIX);
	// A fixed view-space width shrinks with perspective just like the model.
	vec4 clip = PROJECTION_MATRIX * MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec3 n = MODELVIEW_NORMAL_MATRIX * NORMAL;
	vec2 direction = (PROJECTION_MATRIX * vec4(n, 0.0)).xy * VIEWPORT_SIZE;
	vec2 projection = vec2(PROJECTION_MATRIX[0][0], PROJECTION_MATRIX[1][1]);
	clip.xy += direction / max(length(direction), 0.001) * projection * (width_mm * 0.001);
	// Set the hull just behind the surface so covered skin can't ink the fabric.
	clip.z *= clip.w / (clip.w + 0.012);
	POSITION = clip;
}

void fragment() {
	ALBEDO = ink;
}
