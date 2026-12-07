// Eau stagnante (étang) ou flaque toxique.
shader_type spatial;
render_mode blend_mix, depth_draw_always, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/retro.gdshaderinc"

uniform vec4 deep : source_color = vec4(0.05, 0.08, 0.08, 1.0);
uniform vec4 shallow : source_color = vec4(0.16, 0.2, 0.17, 1.0);
uniform float alpha = 0.88;
uniform float glow = 0.0;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = retro_position(PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)), VIEWPORT_SIZE);
}

void fragment() {
	vec2 uv1 = world_pos.xz * 0.08 + vec2(TIME * 0.012, TIME * 0.008);
	vec2 uv2 = world_pos.xz * 0.13 - vec2(TIME * 0.01, -TIME * 0.015);
	float n = texture(noise_tex, uv1).r * 0.5 + texture(noise_tex, uv2).r * 0.5;
	float nx = texture(noise_tex, uv1 + vec2(0.01, 0.0)).r - texture(noise_tex, uv1).r;
	float nz = texture(noise_tex, uv2 + vec2(0.0, 0.01)).r - texture(noise_tex, uv2).r;
	NORMAL = normalize(NORMAL + (VIEW_MATRIX * vec4(nx * 3.0, 0.0, nz * 3.0, 0.0)).xyz);
	ALBEDO = mix(deep.rgb, shallow.rgb, n);
	ALPHA = alpha;
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.6;
	EMISSION = shallow.rgb * glow * (0.6 + 0.4 * n);
}
