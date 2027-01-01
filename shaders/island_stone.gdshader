shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

varying vec3 world_position;

void vertex() {
	world_position = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 cell_uv = UV * 2.0 - 1.0;
	float edge = max(abs(cell_uv.x), abs(cell_uv.y));
	float grout = 1.0 - smoothstep(0.955, 0.985, edge);
	float grain = fract(sin(dot(floor(world_position.xz * 3.7), vec2(127.1, 311.7))) * 43758.5453);
	float variation = mix(0.94, 1.055, grain);
	vec3 stone = COLOR.rgb * variation;
	stone *= mix(0.82, 1.0, grout);
	ALBEDO = stone;
	ROUGHNESS = 0.94;
	METALLIC = 0.02;
}
