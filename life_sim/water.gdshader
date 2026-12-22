shader_type spatial;
render_mode cull_disabled, depth_draw_never, specular_schlick_ggx;

uniform sampler2D heights : filter_linear, repeat_disable;
uniform vec2 extent;
uniform float depth;
uniform float agitation;

// Red is signed wave displacement in metres. Sample the same field as buoyancy.
float height_at(vec2 uv) {
	return textureLod(heights,uv,0.0).r;
}

void vertex() {
	VERTEX.y += height_at(UV);
}

void fragment() {
	vec2 cell = 1.0 / vec2(textureSize(heights,0));
	vec2 slope = vec2(height_at(UV + vec2(cell.x,0.0))-height_at(UV - vec2(cell.x,0.0)),
		height_at(UV + vec2(0.0,cell.y))-height_at(UV - vec2(0.0,cell.y))) / (2.0 * cell * extent);
	slope += agitation*0.034*sin(UV.yx*extent.yx*97.0+TIME*vec2(5.3,3.4));
	vec3 n = normalize(vec3(-slope.x,1.0,-slope.y));
	NORMAL = normalize((VIEW_MATRIX * MODEL_MATRIX * vec4(n,0.0)).xyz);
	float edge = pow(1.0 - clamp(dot(VIEW,NORMAL),0.0,1.0), 3.0);
	float rim_dist = min(min(UV.x,1.0-UV.x)*extent.x,min(UV.y,1.0-UV.y)*extent.y);
	float foam = 1.0-smoothstep(0.001,0.009+0.012*agitation,rim_dist);
	float ripple = smoothstep(0.12,0.35,length(slope));
	float shine = smoothstep(0.88,0.97,cos(dot(n.xz,vec2(8.0,6.0))+UV.x*2.7+UV.y*5.6));
	ALBEDO = mix(vec3(0.09,0.65,0.69),vec3(0.018,0.34,0.45),smoothstep(0.0,0.46,depth));
	EMISSION = vec3(0.06,0.22,0.24)+vec3(0.68,0.88,0.9)*(edge+0.74*foam+0.38*ripple+0.27*shine);
	ROUGHNESS = 0.16;
	ALPHA = clamp(0.38+depth*0.65+edge+foam+ripple*0.29,0.0,0.98);
}
