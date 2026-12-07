// Post-traitement de l'écran : couleurs tramées du rendu rétro 32 bits, vignette, grain,
// voile de dégâts, désaturation quand la santé est basse, teinte toxique.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vignette = 0.42;
uniform float grain = 0.035;
uniform float damage = 0.0;
uniform float low_health = 0.0;
uniform float toxic = 0.0;
uniform float fade = 0.0;
uniform float brightness = 1.0;
// Taille (pixels d'écran) d'un pixel de l'image 3D en basse résolution (voir Retro) ;
// 0 : pas de tramage.
global uniform float retro_pixel;

// Tramage ordonné 4x4 (matrice de Bayer), centré sur 0.
float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0 - 0.5;
}

float rand(vec2 co) {
	return fract(sin(dot(co, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 col = texture(screen_tex, SCREEN_UV).rgb * brightness;
	vec2 cell = floor(FRAGCOORD.xy / max(retro_pixel, 1.0));
	if (retro_pixel > 0.0) {
		// Couleurs réduites (20 niveaux par canal) avec tramage, un peu plus vives.
		col = floor(col * 20.0 + 0.5 + bayer4(cell) * 0.8) / 20.0;
		float l = dot(col, vec3(0.299, 0.587, 0.114));
		col = mix(vec3(l), col, 1.12);
		col = (col - 0.5) * 1.06 + 0.5;
	}
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum), low_health * 0.65);
	vec2 d = UV - 0.5;
	float v = smoothstep(0.85, 0.2, length(d * vec2(1.0, 0.85)));
	col *= mix(1.0, v, vignette);
	float edge = smoothstep(0.25, 0.75, length(d));
	col = mix(col, vec3(0.45, 0.02, 0.0), edge * clamp(damage + low_health * (0.35 + 0.2 * sin(TIME * 4.0)), 0.0, 1.0) * 0.75);
	// Voile maladif léger : la teinte du cratère vient surtout de son étalonnage (BiomeLook).
	col = mix(col, col * vec3(0.88, 1.0, 0.8) + vec3(0.01, 0.025, 0.0), toxic * 0.3);
	// Grain à l'échelle des pixels de l'image 3D.
	col += (rand(cell * 0.731 + fract(TIME * 7.13)) - 0.5) * grain;
	col = mix(col, vec3(0.0), fade);
	COLOR = vec4(col, 1.0);
}
