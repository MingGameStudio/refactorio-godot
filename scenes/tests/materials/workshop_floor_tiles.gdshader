shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float tile_size : hint_range(0.3, 2.0, 0.05) = 0.85;
uniform float grout_width : hint_range(0.01, 0.1, 0.005) = 0.038;
uniform vec3 tile_color_a : source_color = vec3(0.36, 0.41, 0.46);
uniform vec3 tile_color_b : source_color = vec3(0.43, 0.46, 0.49);
uniform vec3 grout_color : source_color = vec3(0.20, 0.23, 0.27);
uniform vec3 slab_edge_color : source_color = vec3(0.25, 0.29, 0.35);
uniform float roughness_tile : hint_range(0.4, 1.0, 0.02) = 0.82;
uniform float roughness_grout : hint_range(0.5, 1.0, 0.02) = 0.96;

varying vec3 v_world_pos;
varying vec3 v_world_normal;

float hash21(vec2 p) {
	p = fract(p * vec2(123.34, 456.21));
	p += dot(p, p + 45.32);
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
	// Outer vertical edge of floor slab blends cleanly into exterior concrete
	if (abs(v_world_normal.y) < 0.5) {
		float edge_n = value_noise(v_world_pos.xz * 2.5 + vec2(v_world_pos.y * 4.0));
		ALBEDO = slab_edge_color * (0.92 + edge_n * 0.14);
		ROUGHNESS = 0.92;
		SPECULAR = 0.15;
	} else {
		vec2 p = v_world_pos.xz / tile_size;
		vec2 cell = floor(p);
		vec2 f = fract(p);

		// Anti-aliased tile grout seams for crisp orthographic readability
		vec2 edge_dist = min(f, 1.0 - f);
		vec2 fw = max(fwidth(p), vec2(0.002));
		vec2 line_mask = smoothstep(vec2(grout_width) - fw, vec2(grout_width) + fw, edge_dist);
		float is_tile = line_mask.x * line_mask.y;

		// Subtle inner bevel highlight/shadow near tile edge
		float near_edge = 1.0 - smoothstep(grout_width, grout_width + 0.09, min(edge_dist.x, edge_dist.y));

		// Per-tile stylized tonal variation + soft weathered mottling
		float h_tile = hash21(cell);
		float h_checker = mod(cell.x + cell.y, 2.0) * 0.04;
		float mottle = value_noise(v_world_pos.xz * 0.75) * 0.65 + value_noise(v_world_pos.xz * 2.4) * 0.35;

		vec3 base_tile = mix(tile_color_a, tile_color_b, h_tile * 0.75 + h_checker);
		base_tile *= (0.91 + mottle * 0.16);
		base_tile *= (1.0 - near_edge * 0.07);

		// Subtle grime/AO near Room 1702 perimeter walls for grounded wall-floor transition
		float in_1702 = step(0.05, v_world_pos.x) * step(v_world_pos.x, 11.15)
			* step(-7.15, v_world_pos.z) * step(v_world_pos.z, -0.05);
		float d_left = abs(v_world_pos.x - 0.10);
		float d_right = abs(11.10 - v_world_pos.x);
		float d_back = abs(v_world_pos.z + 7.10);
		float d_front = abs(-0.10 - v_world_pos.z);
		float d_wall = min(min(d_left, d_right), min(d_back, d_front));
		float wall_ao = mix(1.0, smoothstep(0.0, 0.42, d_wall) * 0.16 + 0.84, in_1702);

		// Subtle brighter industrial tile clarity inside 1702 workshop vs slightly muted outer rooms
		float room_lift = mix(0.93, 1.04, in_1702);

		vec3 final_col = mix(grout_color, base_tile, is_tile) * wall_ao * room_lift;
		ALBEDO = final_col;
		ROUGHNESS = mix(roughness_grout, roughness_tile + (mottle - 0.5) * 0.08, is_tile);
		SPECULAR = mix(0.08, 0.22, is_tile);
	}
}
