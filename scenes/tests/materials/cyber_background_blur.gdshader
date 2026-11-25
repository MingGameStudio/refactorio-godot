shader_type spatial;
render_mode unshaded, fog_disabled;

uniform sampler2D background_texture : source_color, filter_linear_mipmap, repeat_disable;
uniform float blur_strength : hint_range(0.0, 5.0, 0.1) = 2.0;
uniform float brightness : hint_range(0.4, 1.2, 0.05) = 0.75;
uniform float saturation : hint_range(0.5, 1.2, 0.05) = 0.85;

void fragment() {
	vec3 col = textureLod(background_texture, UV, blur_strength).rgb;
	float luma = dot(col, vec3(0.2126, 0.7152, 0.0722));
	col = mix(vec3(luma), col, saturation);
	col *= brightness;
	ALBEDO = col;
}
