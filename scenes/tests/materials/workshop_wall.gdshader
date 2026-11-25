shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec3 upper_concrete_a : source_color = vec3(0.55, 0.57, 0.56);
uniform vec3 upper_concrete_b : source_color = vec3(0.63, 0.64, 0.61);
uniform vec3 lower_tile_a : source_color = vec3(0.41, 0.48, 0.47);
uniform vec3 lower_tile_b : source_color = vec3(0.48, 0.54, 0.52);
uniform vec3 tile_grout_color : source_color = vec3(0.24, 0.28, 0.29);
uniform vec3 dado_trim_color : source_color = vec3(0.30, 0.34, 0.36);
uniform vec3 cutaway_cap_color : source_color = vec3(0.24, 0.27, 0.31);
uniform vec3 exterior_front_color : source_color = vec3(0.28, 0.32, 0.38);

uniform float wainscot_height : hint_range(0.5, 1.8, 0.05) = 1.12;
uniform vec2 wall_tile_size = vec2(0.38, 0.24);
uniform float panel_width : hint_range(0.8, 3.0, 0.1) = 1.6;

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
	// Top cutaway section face of walls: crisp dark architectural section cap
	if (v_world_normal.y > 0.65) {
		float cap_n = value_noise(v_world_pos.xz * 2.2);
		ALBEDO = cutaway_cap_color * (0.92 + cap_n * 0.14);
		ROUGHNESS = 0.92;
		SPECULAR = 0.12;
	}
	// Outer front face of front cutaway parapet wall blends cleanly with exterior HK concrete facade
	else if (v_world_normal.z > 0.7 && v_world_pos.z > 0.02) {
		float ext_n = value_noise(vec2(v_world_pos.x, v_world_pos.y) * 2.0);
		ALBEDO = exterior_front_color * (0.93 + ext_n * 0.14);
		ROUGHNESS = 0.90;
		SPECULAR = 0.15;
	} else {
		// World-space wall coordinates (uniform on both X- and Z-facing walls)
		float u = (abs(v_world_normal.z) >= abs(v_world_normal.x)) ? v_world_pos.x : v_world_pos.z;
		float h = v_world_pos.y;
		vec2 wall_uv = vec2(u, h);

		// Low-frequency stylized weathering mottling
		float mottle = value_noise(wall_uv * 0.9) * 0.65 + value_noise(wall_uv * 2.8) * 0.35;

		// Lower Hong Kong ceramic tile wainscot (0 .. wainscot_height)
		vec2 t_uv = wall_uv / wall_tile_size;
		vec2 t_cell = floor(t_uv);
		vec2 t_f = fract(t_uv);
		vec2 t_edge = min(t_f, 1.0 - t_f);
		vec2 t_fw = max(fwidth(t_uv), vec2(0.004));
		vec2 t_mask = smoothstep(vec2(0.045) - t_fw, vec2(0.045) + t_fw, t_edge);
		float is_wall_tile = t_mask.x * t_mask.y;
		float t_var = hash21(t_cell);
		vec3 tile_col = mix(lower_tile_a, lower_tile_b, t_var) * (0.92 + mottle * 0.15);
		vec3 lower_col = mix(tile_grout_color, tile_col, is_wall_tile);

		// Upper aged concrete / plaster panels with subtle vertical formwork seams
		float p_u = u / panel_width;
		float p_cell = floor(p_u);
		float p_f = fract(p_u);
		float p_edge = min(p_f, 1.0 - p_f);
		float p_fw = max(fwidth(p_u), 0.003);
		float p_seam = smoothstep(0.014 - p_fw, 0.014 + p_fw, p_edge);
		float p_var = hash21(vec2(p_cell, 7.0));
		// Subtle horizontal plaster wear streak
		float h_streak = value_noise(vec2(u * 0.45, h * 3.2));
		vec3 upper_col = mix(upper_concrete_a, upper_concrete_b, p_var * 0.55 + mottle * 0.45);
		upper_col *= (0.93 + h_streak * 0.12);
		upper_col = mix(upper_col * 0.78, upper_col, p_seam);

		// Blend lower tiles -> horizontal dado molding strip -> upper concrete
		float fw_h = max(fwidth(h), 0.005);
		float above_wainscot = smoothstep(wainscot_height - fw_h, wainscot_height + fw_h, h);
		float dado_band = smoothstep(wainscot_height - 0.035, wainscot_height - 0.015, h)
			* (1.0 - smoothstep(wainscot_height + 0.035, wainscot_height + 0.055, h));

		vec3 col = mix(lower_col, upper_col, above_wainscot);
		col = mix(col, dado_trim_color * (0.94 + mottle * 0.12), dado_band);

		// Subtle vertical grounding grime near floor and slight darkening near top cutaway edge
		float floor_grime = smoothstep(0.0, 0.28, h) * 0.16 + 0.84;
		float top_shade = (1.0 - smoothstep(2.45, 2.80, h) * 0.12);
		col *= floor_grime * top_shade;

		ALBEDO = col;
		ROUGHNESS = mix(mix(0.92, 0.74, is_wall_tile), 0.90, above_wainscot);
		SPECULAR = mix(0.24, 0.14, above_wainscot);
	}
}
