// Logo « CENDRES » : lettres couleur os qui s'échauffent vers le bas (éclairées par la
// braise), rongées de cendre (piqûres), et révélées de gauche à droite à l'ouverture.
// Appliqué à un Label : VERTEX est en pixels dans le repère du libellé.
shader_type canvas_item;

uniform vec2 size = vec2(640.0, 150.0);
uniform vec4 top_color : source_color = vec4(0.93, 0.9, 0.83, 1.0);
uniform vec4 mid_color : source_color = vec4(0.84, 0.8, 0.72, 1.0);
uniform vec4 ember_color : source_color = vec4(0.96, 0.55, 0.2, 1.0);
uniform float erosion = 0.2;
uniform float reveal = 1.0;
uniform float heat = 1.0;

varying vec2 local;

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

void vertex() {
	local = VERTEX;
}

void fragment() {
	vec4 glyph = texture(TEXTURE, UV);
	float t = clamp(local.y / size.y, 0.0, 1.0);
	float n = vnoise(local * 0.32) * 0.55 + vnoise(local * 1.4) * 0.3 + vnoise(local * 0.06) * 0.15;
	// Couleur : os en haut, puis un bas de lettre chauffé par la braise, qui palpite.
	float flicker = 0.85 + 0.15 * sin(TIME * 2.3 + local.x * 0.01) * sin(TIME * 3.7);
	vec3 col = mix(top_color.rgb, mid_color.rgb, smoothstep(0.0, 0.6, t));
	col = mix(col, ember_color.rgb, smoothstep(0.55, 1.05, t + (n - 0.5) * 0.25) * 0.75 * heat * flicker);
	col *= 0.86 + 0.28 * n;
	// Cendre : piqûres plus nombreuses en haut des lettres.
	float cut = erosion * (1.15 - t * 0.6);
	float a = glyph.a * smoothstep(cut, cut + 0.06, n);
	// Apparition : balayage irrégulier de gauche à droite.
	float r = local.x / size.x + (n - 0.5) * 0.35;
	a *= smoothstep(r - 0.04, r + 0.04, reveal * 1.3 - 0.15);
	COLOR = vec4(col, a * COLOR.a);
}
