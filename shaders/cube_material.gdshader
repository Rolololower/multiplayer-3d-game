shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform vec4 base_color : source_color = vec4(0.4, 0.7, 0.9, 1.0);
uniform vec4 glow_color : source_color = vec4(0.1, 0.4, 0.8, 1.0);
uniform float glow_strength : hint_range(0.0, 3.0) = 0.18;
uniform float edge_strength : hint_range(0.0, 2.0) = 0.5;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 3.0);
	float pulse = 0.92 + 0.08 * sin(TIME * 2.2);
	ALBEDO = base_color.rgb;
	METALLIC = 0.22;
	ROUGHNESS = 0.34;
	EMISSION = glow_color.rgb * (glow_strength + fresnel * edge_strength) * pulse;
}
