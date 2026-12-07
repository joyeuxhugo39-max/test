// Nappe de brume : quadrilatère toujours tourné vers la caméra (autour de l'axe vertical),
// densité tirée d'un bruit qui dérive lentement, bords et base très adoucis pour se
// fondre dans le sol. Sans éclairage ni ombres : quelques pixels transparents par nappe.
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.6, 0.65, 0.7, 1.0);
uniform float density = 0.35;
uniform float drift = 0.012;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// Pas de face caméra pour une nappe couchée au ras du sol.
uniform bool upright = true;
// Distance (m) en dessous de laquelle la nappe s'efface quand la caméra la traverse.
uniform float near_fade = 4.0;

void vertex() {
	if (upright) {
		vec3 side = normalize(cross(vec3(0.0, 1.0, 0.0), INV_VIEW_MATRIX[2].xyz));
		vec3 fwd = normalize(cross(side, vec3(0.0, 1.0, 0.0)));
		MODELVIEW_MATRIX = VIEW_MATRIX * mat4(vec4(side, 0.0), vec4(0.0, 1.0, 0.0, 0.0), vec4(fwd, 0.0), MODEL_MATRIX[3]);
		MODELVIEW_NORMAL_MATRIX = mat3(MODELVIEW_MATRIX);
	}
}

void fragment() {
	vec2 seed = MODEL_MATRIX[3].xz * 0.071;
	float t = TIME * drift;
	float n1 = texture(noise_tex, UV * vec2(1.3, 0.7) + vec2(t, t * 0.2) + seed).r;
	float n2 = texture(noise_tex, UV * vec2(0.6, 0.4) + vec2(-t * 0.7, 0.0) + seed.yx).r;
	float n = n1 * 0.55 + n2 * 0.65;
	// Bords : très doux sur les côtés et en haut, base plus dense qui se fond au sol.
	float edge = smoothstep(0.0, 0.32, UV.x) * smoothstep(1.0, 0.68, UV.x);
	edge *= upright ? smoothstep(0.0, 0.55, UV.y) * smoothstep(1.0, 0.82, UV.y)
		: smoothstep(0.0, 0.3, UV.y) * smoothstep(1.0, 0.7, UV.y);
	float a = edge * smoothstep(0.3, 0.95, n) * density;
	a *= smoothstep(near_fade * 0.4, near_fade, length(VERTEX));
	ALBEDO = tint.rgb;
	ALPHA = clamp(a, 0.0, 1.0);
}
