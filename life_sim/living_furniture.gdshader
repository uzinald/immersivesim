shader_type spatial;
uniform bool metal;

uniform sampler2D swatches : source_color, filter_linear_mipmap_anisotropic;
uniform sampler2D details : source_color, filter_linear_mipmap_anisotropic;
uniform vec4 dye : source_color = vec4(1.0);
uniform int tile = -1;
instance uniform vec4 box = vec4(0.0);
instance uniform vec4 front = vec4(0.0);
varying vec2 face_uv;
varying vec3 local_normal;
varying float local_height;
varying vec3 local_point;

void vertex() {
	// Godot arranges the six BoxMesh faces in one UV sheet. Use the entire tile
	// per face instead, with the lengthwise grain following the long edges.
	face_uv = UV;
	if (box.y > 0.) {
		vec3 p = VERTEX/(2.0*box.xyz);
		if (abs(NORMAL.y)>0.5) {
			face_uv = vec2(p.x,p.z * NORMAL.y) + vec2(0.5);
		} else if (abs(NORMAL.x)>0.5) {
			face_uv = vec2(-p.z*NORMAL.x,-p.y) + vec2(0.5);
		} else {
			face_uv = vec2(p.x*NORMAL.z,-p.y) + vec2(0.5);
		}
	}
	// Pull the outer rows of a subdivided box around a rounded edge.
	// Each face shares the same curved normals, while its UVs cover a whole swatch.
	if (box.w > 0.0) {
		vec3 edge = clamp(VERTEX, -box.xyz + box.w, box.xyz - box.w);
		vec3 delta = VERTEX - edge;
		if (length(delta) > 0.00001) {
			NORMAL = normalize(delta);
			VERTEX = edge + NORMAL * box.w;
		}
	}
	local_normal = NORMAL;
	local_height = VERTEX.y;
	local_point = VERTEX;
}

void fragment() {
	vec2 paper = clamp(face_uv, vec2(0.015), vec2(0.985));
	vec3 base = dye.rgb;
	if (tile >= 0) {
		vec2 offset = vec2(float(tile % 4),float(tile / 4));
		if (tile == 2 || tile == 4) {
			// Keep the weave fine and consistent across wide seats and small pillows.
			vec3 d = abs(local_normal);
			vec2 extent = d.y > 0.99 ? box.xz : d.x > 0.99 ? box.zy : box.xy;
			if (box.y > 0.0) {
				paper = clamp(fract(face_uv*ceil(extent*2.8)),vec2(0.01),vec2(0.99));
			}
		}
		base *= texture(swatches,(offset+paper)/vec2(4.0,2.0)).rgb;
	}
	// Illustrated cabinet fronts are optional. The other five faces retain their finish.
	if (front.z > 0.0 && local_normal.z > 0.94) {
		base = texture(details,front.xy+paper*front.zw).rgb;
	}
	// Brush marks follow object coordinates, so moving a door carries the grain with it.
	vec2 stroke = vec2(local_point.x+local_point.z, local_point.y+local_point.z*0.42);
	float grain = sin(stroke.y*137.0 + sin(stroke.x*21.0)) * sin(stroke.x*52.0+stroke.y*33.0);
	float tone = 1.0 + grain*0.038;
	float rim = pow(1.0-clamp(dot(NORMAL,VIEW),0.0,1.0),3.0);
	base += vec3(0.074,0.049,0.022) * rim;
	if (tile==7) {
		base += vec3(0.11,0.19,0.23)*pow(1.0-abs(dot(normalize(VIEW),NORMAL)),2.0);
	}
	if (box.y > 0.0) {
		tone *= mix(0.81,1.0,smoothstep(-1.0,-0.55,local_height/box.y));
	}
	// A warm ink edge like the linework of the background paintings.
	float facing = abs(dot(normalize(NORMAL),VIEW));
	float ink = 1.0-smoothstep(0.22,0.22+max(fwidth(facing),0.07),facing);
	if (box.y > 0.0) {
		vec2 border = min(face_uv,1.0-face_uv) / max(fwidth(face_uv),vec2(0.00001));
		ink = max(ink,1.0-smoothstep(0.25,1.25,min(border.x,border.y)));
	}
	ALBEDO = mix(base*tone,vec3(0.068,0.026,0.013),ink*0.46);
	// Filter out subpixel fibres and pores before they turn into moving highlights.
	bool woven = tile == 2 || tile == 4;
	bool wood = tile == 0 || tile == 1;
	vec2 threads = stroke * (woven ? vec2(970.0,865.0) : vec2(69.0,570.0));
	float fade = 1.0-smoothstep(1.0,3.0,max(fwidth(threads.x),fwidth(threads.y)));
	threads.y += 2.3*sin(threads.x*0.23);
	vec2 slope = vec2(cos(threads.x),sin(threads.y))*fade;
	NORMAL_MAP = vec3(0.5+slope*(woven ? 0.066 : wood ? 0.043 : 0.004),1.0);
	ROUGHNESS = woven ? 0.93 : wood ? 0.48+grain*0.08 : tile == 7 ? 0.14 : tile == 5 ? 0.26 : 0.62;
	if (metal) {
		METALLIC = 0.74;
		ROUGHNESS = 0.29;
	}
}
