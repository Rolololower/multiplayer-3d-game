shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

void fragment() {
	float fresnel = pow(1.0 - clamp(dot(normalize(NORMAL), normalize(VIEW)), 0.0, 1.0), 2.4);
	float pulse = 0.78 + 0.22 * sin(TIME * 1.7);
	vec3 crystal_color = vec3(0.20, 0.68, 0.98);
	ALBEDO = mix(crystal_color * 0.55, crystal_color, fresnel);
	METALLIC = 0.28;
	ROUGHNESS = 0.18;
	EMISSION = crystal_color * (0.32 + fresnel * 1.1) * pulse;
}
