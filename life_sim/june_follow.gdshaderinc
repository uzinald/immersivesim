// Shared by the colour and ink passes. Hair swings below the anchor height in
// follow.w; garments swing by their baked looseness.
instance uniform vec4 follow = vec4(0.0);

uniform mat3 torso_basis;
uniform vec3 torso_origin;
// june_cloth.gd's particles, in June's own space.
instance uniform bool simulated_cloth = false;
uniform sampler2D cloth_nodes : filter_linear, repeat_disable;
uniform mat4 cloth_space;

vec3 cloth_point(vec2 uv) {
	vec2 grid = vec2(textureSize(cloth_nodes,0)) - 1.0;
	return textureLod(cloth_nodes,(vec2(fract(uv.x),clamp(uv.y,0.0,1.0))*grid + 0.5)/(grid+1.0),0.0).xyz;
}

void drape(inout vec3 point, inout vec3 normal, vec2 uv, mat4 model) {
	if (simulated_cloth) {
		// The duplicate seam column sits at u = 1, which must not wrap to 0.
		uv.x = uv.x > 0.999 ? 0.0 : uv.x;
		mat4 local = inverse(model) * cloth_space;
		vec3 u = cloth_point(uv + vec2(0.03,0.0)) - cloth_point(uv - vec2(0.03,0.0));
		vec3 v = cloth_point(uv + vec2(0.0,0.08)) - cloth_point(uv - vec2(0.0,0.08));
		vec3 surface = normalize(cross(v,u));
		vec3 p = cloth_point(uv) + surface * (0.005 * uv.y * abs(sin(uv.x * 75.39822)));
		point = (local * vec4(p,1.0)).xyz;
		normal = normalize(mat3(local) * surface);
	}
}

// june_belly.gd's solved offset for each body vertex, in the spine's frame.
instance uniform bool soft_lap = false;
uniform sampler2D lap_offsets : filter_nearest, repeat_disable;
uniform float lap_load = 0.0;

void rest_belly(inout vec3 point, inout vec3 normal, int vertex, mat4 model) {
	if (soft_lap && lap_load > 0.0) {
		ivec2 at = ivec2(vertex % 256, vertex / 256);
		point += inverse(mat3(model)) * torso_basis * texelFetch(lap_offsets, at, 0).xyz * lap_load;
	}
}

// Both passes sample the same dome in the animated spine's frame. Using
// the current surface keeps the bulge round even when the heavy skin folds.
uniform vec4 full_region = vec4(0.25, 0.19, 1.14, 0.6); // radii, centre Y, roundness
uniform vec3 full_effect = vec3(0.0); // depth, lateral expansion, tint
uniform float full_tint_scale = 1.0;
uniform float full_normal = 1.0;

float fill_belly(inout vec3 point, inout vec3 normal, vec4 rest, mat4 model) {
	if ((full_effect.x == 0.0 && full_effect.z == 0.0) || rest.w <= 0.0 || rest.y < 0.8 || rest.y > 1.38) {
		return 0.0;
	}
	mat3 local = inverse(torso_basis) * mat3(model);
	vec3 p = local * point + inverse(torso_basis) * (model[3].xyz - torso_origin);
	vec2 radii = full_region.xy;
	vec2 uv = vec2(p.x, p.y - full_region.z) / radii;
	float distance_sq = dot(uv, uv);
	float core = 1.0 - distance_sq;
	float power = mix(3.25, 1.35, full_region.w);
	float front = rest.w * smoothstep(-0.055, 0.07, p.z);
	vec2 span = vec2(0.10);
	vec2 ends = clamp((p.y - vec2(0.94, full_region.z + 0.035)) / span, vec2(0.0), vec2(1.0));
	vec2 fade = ends * ends * (3.0 - 2.0 * ends);
	float gate = front * (fade.x - fade.y);
	// The tint can reach past the dome without moving those vertices.
	float tint_core = 1.0 - distance_sq / (full_tint_scale * full_tint_scale);
	float flush = pow(max(tint_core, 0.0), power) * gate * full_effect.z;
	if (core <= 0.0 || full_effect.x == 0.0) {
		return flush;
	}
	float dome = pow(core, power);
	float mask = dome * gate;
	vec3 push = vec3(p.x * full_effect.y * 3.0, 0.0, 1.0);
	point += inverse(local) * push * (full_effect.x * mask);
	// Tilt the normal by the dome's gradient before applying skin detail.
	vec2 gradient = -2.0 * power * pow(core, power - 1.0) * uv / radii;
	vec2 falloff = 6.0 * ends * (1.0 - ends) / span;
	gradient *= gate;
	gradient.y += dome * front * (falloff.x - falloff.y);
	vec3 n = local * normal;
	n.xy -= gradient * dot(n, push) * full_effect.x * full_normal;
	normal = normalize(inverse(local) * n);
	return flush;
}

// Left chest, right chest and belly springs. Masks are baked into CUSTOM0, so
// skin, clothing and ink move together. Meshes without masks read zero.
uniform vec3 jiggle_center[3];
uniform vec3 jiggle_offset[3];
uniform float jiggle_squash[3];

vec3 jiggle(vec3 point, vec3 mask, mat4 model) {
	vec3 world = (model * vec4(point, 1.0)).xyz;
	vec3 move = vec3(0.0);
	for (int i = 0; i < 3; i++) {
		vec3 bulge = (world - jiggle_center[i]) * vec3(-0.5, 1.0, -0.5) * jiggle_squash[i];
		move += mask[i] * (jiggle_offset[i] + bulge);
	}
	return point + inverse(mat3(model)) * move;
}

// Fitted cloth wins the depth test over skin this close beneath it (metres).
instance uniform float lift = 0.0;

// Slides a vertex towards the camera, so it stays at the same screen position.
vec3 raise(vec3 point, mat4 model_view) {
	vec3 view = (model_view * vec4(point, 1.0)).xyz;
	return point - inverse(mat3(model_view)) * normalize(view) * lift;
}

vec3 follow_through(vec3 point, vec3 normal, float loose) {
	float free = max(loose, smoothstep(0.0, 0.18, follow.w - point.y));
	vec3 shift = follow.xyz * free;
	// Clothing is fitted against the skinned surface. Resolve spring travel
	// against its tangent plane, allowing separation and sliding but no inward swing.
	if (loose > 0.0) {
		shift -= normal * min(0.0,dot(shift,normal));
	}
	return point + shift;
}
