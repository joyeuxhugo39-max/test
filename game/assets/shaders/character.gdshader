// Personnages : couleurs par sommet, flash d'impact et dissolution à la mort.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/retro.gdshaderinc"

uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.85, 0.75, 1.0);
uniform float dissolve = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness_value = 0.8;
uniform vec4 eye_glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);

// Liseré de lumière sur les contours (lisibilité de nuit), réglé par DayNight.
global uniform float character_rim;

varying vec3 local_pos;

const float MAT_ROUGH[5] = float[5](0.8, 0.58, 0.5, 0.38, 0.6);
const float MAT_SPEC[5] = float[5](0.3, 0.38, 0.4, 0.5, 0.45);

float hash(vec3 p) {
	p = fract(p * 0.3183099 + 0.1);
	p *= 17.0;
	return fract(p.x * p.y * p.z * (p.x + p.y + p.z));
}

// Les couleurs de sommet sont données en sRGB (codes hexadécimaux) : conversion en linéaire.
vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	local_pos = VERTEX;
	POSITION = retro_position(PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)), VIEWPORT_SIZE);
}

void fragment() {
	if (dissolve > 0.0 && hash(floor(local_pos * 24.0)) < dissolve) {
		discard;
	}
	vec3 col = srgb_to_linear(COLOR.rgb) * tint.rgb;
	// Les sommets « yeux » ont une couleur pure rouge saturée : on les fait briller.
	float is_eye = step(0.9, COLOR.r) * step(COLOR.g, 0.1) * step(COLOR.b, 0.1);
	// Matériau codé dans l'alpha des couleurs de sommet (HumanoidModel.MAT_*) :
	// 0 tissu, 1 peau, 2 cuir, 3 métal, 4 cheveux. Tables plutôt que branches. Pas de
	// métallicité : l'éclairage simple (light()) n'ajoute aucun reflet, le métal serait noir.
	int mat_id = clamp(int(floor((1.0 - COLOR.a) * 16.0 + 0.5)), 0, 4);
	float rough = mat_id == 0 ? roughness_value : MAT_ROUGH[mat_id];
	float spec = MAT_SPEC[mat_id];
	ALBEDO = mix(col, flash_color.rgb, flash * 0.55);
	ROUGHNESS = rough;
	SPECULAR = spec;
	float fres = 1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0);
	fres *= fres * sqrt(fres);
	EMISSION = flash_color.rgb * flash * 0.9 + eye_glow.rgb * is_eye * 3.0
		+ (col * 0.6 + vec3(0.1, 0.13, 0.18)) * fres * character_rim;
}

// Éclairage diffus simple (style 32 bits).
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
}
