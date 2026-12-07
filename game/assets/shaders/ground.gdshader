// Sol des zones : matériaux photographiques CC0 (herbe, sous-bois, terre, gravier, route,
// sol contaminé) mélangés par la texture de « splat » générée avec la zone.
// - La couleur de chaque matériau est teintée par la palette du biome (GROUND_TINT).
// - Les transitions suivent le relief de chaque matériau (les cailloux dépassent de la terre).
// - Deux textures d'herbe à des échelles différentes, mélangées par un bruit large,
//   cassent la répétition.
// - surface_detail : 1 = couleurs seules, 2 = couleurs et relief (normales, rugosité).
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/retro.gdshaderinc"

#include "res://assets/shaders/ground_layers.gdshaderinc"

uniform sampler2D splat : filter_linear, repeat_disable;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// Couleurs stockées en sRGB, décodées dans le shader (le rendu Compatibilité ne décode
// pas les textures en couches marquées source_color).
uniform sampler2DArray albedo_arr : filter_nearest_mipmap, repeat_enable;
uniform sampler2DArray normal_arr : filter_nearest_mipmap, repeat_enable;
uniform float zone_size = 100.0;
uniform vec4 grass_a : source_color = vec4(0.23, 0.27, 0.16, 1.0);
uniform vec4 grass_b : source_color = vec4(0.31, 0.31, 0.19, 1.0);
uniform vec4 dirt : source_color = vec4(0.30, 0.24, 0.17, 1.0);
uniform vec4 road : source_color = vec4(0.17, 0.17, 0.17, 1.0);
uniform vec4 gravel : source_color = vec4(0.39, 0.37, 0.33, 1.0);
uniform vec4 special : source_color = vec4(0.30, 0.36, 0.12, 1.0);
uniform vec4 outside : source_color = vec4(0.10, 0.11, 0.08, 1.0);
uniform float special_glow = 0.0;
uniform float normal_strength = 0.9;

global uniform float surface_detail;

varying vec3 world_pos;

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

// Couleur du matériau teintée par la palette du biome (on garde son grain).
vec3 tinted(vec3 tex, int layer, vec3 base) {
	float detail = mix(1.0, lum(tex) / max(lum(GROUND_MEAN[layer]), 0.005), GROUND_GRAIN[layer]);
	return mix(tex, base * detail, GROUND_TINT[layer]);
}

// Poids d'une couche posée sur une autre : dans la zone de transition, le relief décide.
// `sharpness` règle la netteté de la transition.
float height_blend(float w, float h_top, float h_under, float sharpness) {
	return clamp((w - 0.5) * sharpness + (h_top - h_under) * 1.5 + 0.5, 0.0, 1.0);
}

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = retro_position(PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)), VIEWPORT_SIZE);
}

void fragment() {
	vec2 wxz = world_pos.xz;
	vec2 uv = wxz / zone_size + 0.5;
	vec4 s = texture(splat, uv);
	float n1 = texture(noise_tex, wxz * 0.035).r;
	float n2 = texture(noise_tex, wxz * 0.21 + vec2(13.1, 7.7)).r;
	bool relief = surface_detail > 1.5;
	// Dérivées calculées hors des branches : échantillonnage correct des couches optionnelles.
	vec2 dx = dFdx(wxz);
	vec2 dy = dFdy(wxz);

	// Herbe : deux matériaux, le second tourné et plus large.
	vec2 uv0 = wxz * GROUND_SCALE[GROUND_GRASS];
	vec2 uv1 = mat2(vec2(0.8, 0.6), vec2(-0.6, 0.8)) * wxz * GROUND_SCALE[GROUND_GRASS_ALT];
	vec4 a0 = texture(albedo_arr, vec3(uv0, float(GROUND_GRASS)));
	vec4 a1 = texture(albedo_arr, vec3(uv1, float(GROUND_GRASS_ALT)));
	a0.rgb = srgb_to_linear(a0.rgb);
	a1.rgb = srgb_to_linear(a1.rgb);
	float alt = height_blend(smoothstep(0.25, 0.8, n1 + (n2 - 0.5) * 0.3), a1.a, a0.a, 1.2) * 0.85;
	vec3 col = mix(tinted(a0.rgb, GROUND_GRASS, grass_a.rgb), tinted(a1.rgb, GROUND_GRASS_ALT, grass_b.rgb), alt);
	col *= 0.9 + 0.2 * n2;
	float h = mix(a0.a, a1.a, alt);
	vec4 nr = vec4(0.5, 0.5, 1.0, 0.95);
	if (relief) {
		nr = mix(texture(normal_arr, vec3(uv0, float(GROUND_GRASS))), texture(normal_arr, vec3(uv1, float(GROUND_GRASS_ALT))), alt);
	}

	// Couches posées sur l'herbe, dans l'ordre : terre, gravier, route, sol contaminé.
	float weights[4] = float[](
		smoothstep(0.35, 0.65, s.r + (n2 - 0.5) * 0.5),
		smoothstep(0.35, 0.65, s.b + (n2 - 0.5) * 0.45),
		smoothstep(0.42, 0.58, s.g + (n1 - 0.5) * 0.12),
		smoothstep(0.35, 0.65, s.a + (n2 - 0.5) * 0.4));
	int layers[4] = int[](GROUND_DIRT, GROUND_GRAVEL, GROUND_ROAD, GROUND_SPECIAL);
	vec3 bases[4] = vec3[](dirt.rgb, gravel.rgb, road.rgb, special.rgb);
	float special_w = 0.0;
	for (int i = 0; i < 4; i++) {
		if (weights[i] > 0.001) {
			int layer = layers[i];
			float k = GROUND_SCALE[layer];
			vec2 luv = wxz * k + vec2(float(i) * 0.37, float(i) * 0.71);
			vec4 a = textureGrad(albedo_arr, vec3(luv, float(layer)), dx * k, dy * k);
			a.rgb = srgb_to_linear(a.rgb);
			float w = height_blend(weights[i], a.a, h, 3.0);
			col = mix(col, tinted(a.rgb, layer, bases[i]), w);
			h = mix(h, a.a, w);
			if (relief) {
				nr = mix(nr, textureGrad(normal_arr, vec3(luv, float(layer)), dx * k, dy * k), w);
			}
			if (i == 3) {
				special_w = w;
			}
		}
	}

	// Hors de la zone : sous-bois sombre.
	vec2 edge = abs(uv - 0.5) * 2.0;
	float out_f = smoothstep(0.96, 1.06, max(edge.x, edge.y));
	col = mix(col, outside.rgb * (0.8 + 0.4 * n2), out_f);

	ALBEDO = col;
	AO = mix(0.72, 1.0, h);
	AO_LIGHT_AFFECT = 0.25;
	SPECULAR = 0.25;
	if (relief) {
		vec3 tn = nr.rgb * 2.0 - 1.0;
		tn.xy *= normal_strength * (1.0 - out_f);
		// Projection verticale : u suit +X, le haut de l'image suit -Z.
		vec3 nw = normalize(vec3(tn.x, tn.z, -tn.y));
		NORMAL = normalize((VIEW_MATRIX * vec4(nw, 0.0)).xyz);
		ROUGHNESS = clamp(nr.a, 0.35, 1.0);
	} else {
		ROUGHNESS = 0.9;
	}
	EMISSION = special.rgb * special_w * special_glow * (0.6 + 0.4 * sin(TIME * 1.5 + n1 * 6.0));
}

// Éclairage diffus simple (style 32 bits).
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
}
