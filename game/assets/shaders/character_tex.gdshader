// Personnages texturés (pack CC0 « Scitizia », voir tools/build_characters.py).
// L'alpha de la texture code la zone de chaque texel : 0 haut, 1 bas, 2 chaussures, 3 peau,
// 4 cheveux / barbe / couvre-chef, 5 blanc des yeux, 6 pupille, 7 bouche.
// UV2 = position de repos (x, y) sur le corps : boue en bas des jambes, sang sur les mains...
// Variantes sans texture supplémentaire : vêtements reteints (équipement du joueur,
// pillards), salissures, peau d'infecté, yeux luisants, foulard des pillards.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/retro.gdshaderinc"

uniform sampler2D albedo_tex : source_color, filter_nearest_mipmap, repeat_disable;
// Teinture des vêtements (x : haut, y : bas) : 0 = couleurs d'origine, 1 = couleurs du jeu
// (luminosité d'origine conservée). Les couleurs passées par le jeu sont linéaires.
uniform vec2 cloth_tint = vec2(0.0);
uniform vec4 upper_color = vec4(0.3, 0.32, 0.26, 1.0);
uniform vec4 lower_color = vec4(0.23, 0.29, 0.37, 1.0);
// Luminosité moyenne (sRGB) des vêtements d'origine : la teinture garde les contrastes.
uniform float lum_upper = 0.3;
uniform float lum_lower = 0.2;
uniform float grime = 0.25;
uniform float blood = 0.0;
// Infecté : peau cireuse (teinte `zombie_skin`), yeux injectés, vêtements délavés.
uniform float zombie = 0.0;
uniform vec4 zombie_skin = vec4(0.44, 0.48, 0.38, 1.0);
// Luminosité (linéaire) de la peau d'origine : la peau d'infecté en garde les ombrages.
uniform float skin_lum = 0.4;
uniform vec4 eye_glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);
// Foulard sur le bas du visage (pillards) : hauteur de l'os de la tête (repos).
uniform float mask = 0.0;
uniform vec4 mask_color = vec4(0.18, 0.16, 0.15, 1.0);
uniform float head_y = 1.55;
uniform float seed = 0.0;
uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.85, 0.75, 1.0);
uniform float dissolve = 0.0;
// Hauteur (pose de repos) au-dessus de laquelle la tête est cachée par un casque : les
// cheveux du modèle traverseraient sinon la coque. 0 : rien de caché.
uniform float hat_clip = 0.0;
uniform vec4 tint : source_color = vec4(1.0);

// Liseré de lumière sur les contours (lisibilité de nuit), réglé par DayNight.
global uniform float character_rim;

varying vec2 rest;

float hash(vec2 p) {
	p = fract(p * vec2(0.3183099, 0.3678794) + 0.1 + seed * 0.013);
	p *= 17.0;
	return fract(p.x * p.y * (p.x + p.y));
}

float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}

float luma(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	rest = UV2;
	POSITION = retro_position(PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)), VIEWPORT_SIZE);
}

void fragment() {
	vec4 t = texture(albedo_tex, UV);
	int zone = int(floor(t.a * 8.0));
	// Grain au texel près (style 32 bits) et taches plus larges sur le corps.
	vec2 texel = floor(UV * vec2(256.0, 512.0));
	float g = hash(texel);
	float blot = vnoise(rest * vec2(9.0, 7.0) + seed);
	float blot2 = vnoise(rest * vec2(17.0, 13.0) + seed * 1.7 + 3.1);
	if (dissolve > 0.0 && hash(floor(rest * 40.0) + texel * 0.01) < dissolve) {
		discard;
	}
	if (hat_clip > 0.0 && rest.y > hat_clip) {
		discard;
	}
	vec3 col = t.rgb;
	bool cloth = zone <= 2;
	// Vêtements reteints : couleur du jeu × contraste d'origine.
	if (zone == 0 || zone == 1) {
		vec3 target = zone == 0 ? upper_color.rgb : lower_color.rgb;
		float ref = srgb_to_linear(vec3(zone == 0 ? lum_upper : lum_lower)).r;
		vec3 dyed = target * clamp(luma(col) / max(ref, 0.01), 0.35, 1.8);
		col = mix(col, dyed, zone == 0 ? cloth_tint.x : cloth_tint.y);
	}
	// Salissures : poussière sur les vêtements, boue en bas des jambes et sur les chaussures.
	float mud = clamp((0.5 - rest.y) / 0.45, 0.0, 1.0);
	if (cloth) {
		float d = grime * (0.22 * smoothstep(0.55, 0.85, blot) + 0.7 * mud * smoothstep(0.35, 0.65, blot2));
		col = mix(col, col * vec3(0.5, 0.42, 0.33), clamp(d, 0.0, 0.8));
		col *= 1.0 - grime * 0.16 * g;
	} else if (zone == 3) {
		// Peau : un peu de crasse sur les mains et le visage.
		col *= 1.0 - grime * 0.2 * smoothstep(0.65, 0.9, blot2) - grime * 0.06 * g;
	}
	// Infectés.
	if (zombie > 0.0) {
		if (zone == 3 || zone == 7) {
			// Teint cireux du type d'infecté, ombrages de la peau d'origine, marbrures.
			float shade = clamp(luma(col) / max(skin_lum, 0.02), 0.45, 1.25);
			vec3 pale = zombie_skin.rgb * shade * (0.88 + 0.24 * blot) * (0.94 + 0.12 * g);
			pale *= 1.0 - 0.3 * smoothstep(0.75, 0.92, blot2);
			col = mix(col, pale, zombie);
		} else if (zone == 4) {
			col = mix(col, vec3(luma(col)) * vec3(0.95, 0.92, 0.85), 0.55 * zombie);
		} else if (zone == 5) {
			col = mix(col, vec3(0.55, 0.45, 0.2), zombie);
		} else if (zone == 6) {
			col = mix(col, vec3(0.08, 0.01, 0.0), zombie);
		} else {
			// Vêtements délavés et déchirés (trous sombres où paraît la peau).
			col = mix(col, vec3(luma(col)) * vec3(0.95, 0.92, 0.85), 0.3 * zombie);
			float tear = step(0.86, blot2) * step(0.3, g) * (zone == 2 ? 0.0 : 1.0);
			col = mix(col, zombie_skin.rgb * 0.3, tear * zombie);
		}
	}
	// Sang : éclaboussures sur les mains, la bouche et l'avant du corps, gouttes ailleurs.
	float hands = smoothstep(0.95, 0.82, rest.y) * smoothstep(0.62, 0.72, rest.y) * step(0.14, abs(rest.x));
	float mouth = zone == 7 ? 1.0 : 0.0;
	float splat = step(0.8, blot2 * 0.75 + blot * 0.25 + hands * 0.18 + mouth * 0.35 + g * 0.1);
	col = mix(col, vec3(0.13, 0.012, 0.008) * (0.75 + 0.5 * g), splat * blood);
	// Foulard des pillards sur le bas du visage (noué sur la nuque) : bord supérieur
	// replié plus sombre, motif de petits points clairs.
	float top = head_y + 0.118;
	if (mask > 0.0 && rest.y > head_y - 0.025 && rest.y < top && zone >= 3) {
		vec2 cell = mod(texel, 4.0);
		float dots = step(cell.x, 0.5) * step(cell.y, 0.5) * step(0.5, mod(floor(texel.y / 4.0), 2.0));
		vec3 m = mask_color.rgb * (0.85 + 0.3 * g) + vec3(0.35, 0.32, 0.28) * dots;
		m *= rest.y > top - 0.012 ? 0.6 : 1.0;
		col = mix(col, m, mask);
	}
	col *= tint.rgb;
	ALBEDO = mix(col, flash_color.rgb, flash * 0.55);
	bool skin = zone == 3 || zone == 7;
	ROUGHNESS = skin ? 0.6 : (zone == 4 ? 0.55 : 0.85);
	SPECULAR = skin ? 0.4 : 0.3;
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	fres *= fres * sqrt(fres);
	float glow = zone == 6 ? zombie : 0.0;
	EMISSION = flash_color.rgb * flash * 0.9 + eye_glow.rgb * glow * 4.0
		+ (col * 0.6 + vec3(0.1, 0.13, 0.18)) * fres * character_rim;
}

// Éclairage diffus simple (style 32 bits).
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
}
