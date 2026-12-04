// Touffes d'herbe (MultiMesh) : balancement au vent et écartement au passage du joueur.
shader_type spatial;
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform vec4 tint : source_color = vec4(1.0);
global uniform vec3 player_position;
global uniform float wind_strength;

// Les couleurs de sommet sont données en sRGB (codes hexadécimaux) : conversion en linéaire.
vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float h = max(VERTEX.y, 0.0);
	float phase = TIME * 1.7 + wp.x * 0.45 + wp.z * 0.37;
	vec2 wind = vec2(sin(phase), cos(phase * 0.7)) * 0.11 * h * wind_strength;
	vec2 away = wp.xz - player_position.xz;
	float dist = length(away);
	vec2 push = dist < 1.1 ? normalize(away + vec2(0.001)) * (1.1 - dist) * 0.55 * h : vec2(0.0);
	vec3 offset = vec3(wind.x + push.x, -length(push) * 0.4, wind.y + push.y);
	VERTEX += (inverse(MODEL_MATRIX) * vec4(offset, 0.0)).xyz;
}

void fragment() {
	ALBEDO = srgb_to_linear(COLOR.rgb) * tint.rgb;
	ROUGHNESS = 0.95;
	BACKLIGHT = vec3(0.12, 0.14, 0.05);
}
