shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 column_color_a : source_color = vec3(0.31, 0.35, 0.40);
uniform vec3 column_color_b : source_color = vec3(0.38, 0.42, 0.46);
uniform vec3 band_color : source_color = vec3(0.22, 0.25, 0.30);
uniform vec3 cap_color : source_color = vec3(0.20, 0.23, 0.27);
uniform float band_spacing : hint_range(0.3, 1.5, 0.05) = 0.68;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(127.1, 311.7));
	p += dot(p, p + 34.23);
	return fract(p.x * p.y);
}

float value_noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	float a = hash21(i);
	float b = hash21(i + vec2(1.0, 0.0));
	float c = hash21(i + vec2(0.0, 1.0));
	float d = hash21(i + vec2(1.0, 1.0));
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}

void vertex() {
	v_world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	v_world_normal = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}

void fragment() {
	if (v_world_normal.y > 0.65) {
		ALBEDO = cap_color;
		ROUGHNESS = 0.92;
		SPECULAR = 0.12;
	} else {
		float u = (abs(v_world_normal.z) >= abs(v_world_normal.x)) ? v_world_pos.x : v_world_pos.z;
		float h = v_world_pos.y;
		float n = value_noise(vec2(u * 2.2, h * 1.8)) * 0.65 + value_noise(vec2(u * 5.0, h * 5.0)) * 0.35;

		// Subtle horizontal poured-concrete formwork grooves
		float bh = h / band_spacing;
		float bf = fract(bh);
		float b_edge = min(bf, 1.0 - bf);
		float b_fw = max(fwidth(bh), 0.004);
		float is_concrete = smoothstep(0.028 - b_fw, 0.028 + b_fw, b_edge);

		vec3 col = mix(column_color_a, column_color_b, n);
		col = mix(band_color, col, is_concrete);

		// Darker concrete plinth at bottom of column
		float plinth = 1.0 - smoothstep(0.18, 0.24, h);
		col = mix(col, band_color * 0.92, plinth * 0.55);

		ALBEDO = col;
		ROUGHNESS = 0.91;
		SPECULAR = 0.16;
	}
}
