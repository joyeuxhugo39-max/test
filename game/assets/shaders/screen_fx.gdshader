// Post-traitement de l'écran : vignette, grain, voile de dégâts,
// désaturation quand la santé est basse, teinte toxique.
shader_type canvas_item;

uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float vignette = 0.42;
uniform float grain = 0.035;
uniform float damage = 0.0;
uniform float low_health = 0.0;
uniform float toxic = 0.0;
uniform float fade = 0.0;
uniform float brightness = 1.0;

float rand(vec2 co) {
	return fract(sin(dot(co, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	vec3 col = texture(screen_tex, SCREEN_UV).rgb * brightness;
	float lum = dot(col, vec3(0.299, 0.587, 0.114));
	col = mix(col, vec3(lum), low_health * 0.65);
	vec2 d = UV - 0.5;
	float v = smoothstep(0.85, 0.2, length(d * vec2(1.0, 0.85)));
	col *= mix(1.0, v, vignette);
	float edge = smoothstep(0.25, 0.75, length(d));
	col = mix(col, vec3(0.45, 0.02, 0.0), edge * clamp(damage + low_health * (0.35 + 0.2 * sin(TIME * 4.0)), 0.0, 1.0) * 0.75);
	// Voile maladif léger : la teinte du cratère vient surtout de son étalonnage (BiomeLook).
	col = mix(col, col * vec3(0.88, 1.0, 0.8) + vec3(0.01, 0.025, 0.0), toxic * 0.3);
	col += (rand(UV * 731.0 + fract(TIME * 7.13)) - 0.5) * grain;
	col = mix(col, vec3(0.0), fade);
	COLOR = vec4(col, 1.0);
}
