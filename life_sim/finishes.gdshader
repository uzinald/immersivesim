shader_type spatial;


uniform sampler2D swatch : source_color, repeat_enable, filter_linear_mipmap_anisotropic;
uniform vec2 repeat_count;
uniform vec3 pigment : source_color;
uniform bool wall;
uniform bool ceramic;
varying vec3 local_at;

void vertex() {
	local_at = VERTEX;
}

void fragment() {
	vec2 p = UV * vec2(3.0,2.0) * repeat_count;
	vec3 paint = texture(swatch,p).rgb * pigment;
	float grain = sin(p.x*63.0 + sin(19.0*p.y))*sin(p.y*97.0+p.x*23.0);
	float paper = 0.982 + 0.016*grain*(1.0-smoothstep(0.008,0.03,length(fwidth(p))));
	if (wall) {
		vec2 stipple = p*vec2(413.0,721.0);
		float fade = 1.0-smoothstep(1.0,3.0,length(fwidth(stipple)));
		NORMAL_MAP = vec3(0.5+vec2(sin(stipple.x),cos(stipple.y+sin(stipple.x)))*0.044*fade,1.0);
		ROUGHNESS = 0.88;
		float warm = smoothstep(-1.36,0.88,local_at.y);
		paint *= mix(vec3(0.67,0.56,0.62),vec3(1.0,0.99,0.94),warm);
	} else {
		// Rounded shoulders on the grout and a shallow groove between oak boards.
		vec2 joint = ceramic ? p : p*vec2(1.0,4.0);
		vec2 edge = fract(joint)-0.5;
		vec2 relief = smoothstep(vec2(0.453),vec2(0.498),abs(edge))*sign(edge);
		if (!ceramic) {
			relief.x = 0.0;
			float fibre = p.y*440.0+sin(p.x*24.0+sin(p.y*37.0))*2.0;
			relief.y += 0.15*sin(fibre)*(1.0-smoothstep(1.0,3.0,fwidth(fibre)));
		}
		NORMAL_MAP = vec3(0.5+relief*0.18*(1.0-smoothstep(0.02,0.12,length(fwidth(joint)))),1.0);
		ROUGHNESS = mix(ceramic ? 0.26 : 0.49,0.87,min(1.0,length(relief)));
		if (ceramic) {
			vec2 cell = floor(p);
			float tint = fract(sin(dot(cell,vec2(23.7,71.3)))*1739.123);
			paint *= mix(vec3(0.78,0.92,0.96),vec3(1.0,0.98,0.89),tint);
			float gloss = pow(max(dot(normalize(NORMAL),VIEW),0.0),4.0);
			paint += vec3(0.042,0.071,0.074)*(1.0-gloss);
		}
	}
	ALBEDO = paint*paper;
}
