// Sol des zones : mélange herbe / terre / route / gravier / sol contaminé
// piloté par une texture de « splat » générée avec la zone.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D splat : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
uniform float zone_size = 100.0;
uniform vec4 grass_a : source_color = vec4(0.23, 0.27, 0.16, 1.0);
uniform vec4 grass_b : source_color = vec4(0.31, 0.31, 0.19, 1.0);
uniform vec4 dirt : source_color = vec4(0.30, 0.24, 0.17, 1.0);
uniform vec4 road : source_color = vec4(0.17, 0.17, 0.17, 1.0);
uniform vec4 gravel : source_color = vec4(0.39, 0.37, 0.33, 1.0);
uniform vec4 special : source_color = vec4(0.30, 0.36, 0.12, 1.0);
uniform vec4 outside : source_color = vec4(0.10, 0.11, 0.08, 1.0);
uniform float special_glow = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 uv = world_pos.xz / zone_size + 0.5;
	vec4 s = texture(splat, uv);
	float n1 = texture(noise_tex, world_pos.xz * 0.035).r;
	float n2 = texture(noise_tex, world_pos.xz * 0.21 + vec2(13.1, 7.7)).r;
	float n3 = texture(noise_tex, world_pos.xz * 0.9 + vec2(3.3, 1.9)).r;
	vec3 col = mix(grass_a.rgb, grass_b.rgb, smoothstep(0.3, 0.7, n1));
	col *= 0.86 + 0.28 * n2;
	// Terre (chemins, sol nu)
	float d = smoothstep(0.35, 0.65, s.r + (n2 - 0.5) * 0.5);
	vec3 dirt_col = dirt.rgb * (0.85 + 0.3 * n3);
	col = mix(col, dirt_col, d);
	// Gravier / roche
	float g = smoothstep(0.35, 0.65, s.b + (n2 - 0.5) * 0.45);
	vec3 gravel_col = gravel.rgb * (0.75 + 0.45 * n3);
	col = mix(col, gravel_col, g);
	// Route / béton
	float r = smoothstep(0.45, 0.55, s.g + (n3 - 0.5) * 0.12);
	vec3 road_col = road.rgb * (0.85 + 0.25 * n2) * (0.92 + 0.12 * n3);
	col = mix(col, road_col, r);
	// Sol contaminé / boue
	float t = smoothstep(0.35, 0.65, s.a + (n2 - 0.5) * 0.4);
	col = mix(col, special.rgb * (0.8 + 0.4 * n3), t);
	// Hors de la zone : sous-bois sombre
	vec2 edge = abs(uv - 0.5) * 2.0;
	float out_f = smoothstep(0.96, 1.06, max(edge.x, edge.y));
	col = mix(col, outside.rgb * (0.8 + 0.4 * n2), out_f);
	ALBEDO = col;
	ROUGHNESS = mix(0.95, 0.75, r);
	SPECULAR = 0.2;
	EMISSION = special.rgb * t * special_glow * (0.6 + 0.4 * sin(TIME * 1.5 + n1 * 6.0));
}
