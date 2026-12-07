// Matériau des objets du décor : couleurs par sommet et matériaux photographiques CC0.
// - Le matériau d'une face (bois, écorce, roche, béton...) est codé dans l'alpha de sa
//   couleur de sommet (voir MeshBuilder.layer) ; la couleur de sommet le teinte.
// - Projection selon l'axe dominant de la face, dans le repère de l'objet : la texture
//   reste attachée à l'objet (balancement, objets déplacés).
// - sway : balancement au vent du feuillage (proportionnel à la hauteur).
// - cutout : les objets hauts deviennent ajourés entre la caméra et le joueur.
// - surface_detail : 1 = couleurs seules, 2 = couleurs et relief (normales, rugosité).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_back, diffuse_burley, specular_schlick_ggx;

#include "res://assets/shaders/retro.gdshaderinc"

#include "res://assets/shaders/props_layers.gdshaderinc"

// Couleurs stockées en sRGB, décodées dans le shader (le rendu Compatibilité ne décode
// pas les textures en couches marquées source_color).
uniform sampler2DArray albedo_arr : filter_nearest_mipmap, repeat_enable;
uniform sampler2DArray normal_arr : filter_nearest_mipmap, repeat_enable;
uniform float roughness_value : hint_range(0.0, 1.0) = 0.88;
uniform float metallic_value : hint_range(0.0, 1.0) = 0.0;
uniform float sway = 0.0;
uniform float sway_start = 0.8;
uniform bool cutout = false;
uniform float cutout_radius = 1.9;
uniform vec4 tint : source_color = vec4(1.0);
uniform vec4 emission_color : source_color = vec4(0.0, 0.0, 0.0, 1.0);
uniform float emission_energy = 0.0;
uniform float highlight = 0.0;
uniform float normal_strength = 1.0;

global uniform vec3 player_position;
global uniform float wind_strength;
global uniform float surface_detail;

varying vec3 world_pos;
varying vec3 obj_pos;
varying vec3 obj_normal;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

// Les couleurs de sommet sont données en sRGB (codes hexadécimaux) : conversion en linéaire.
vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

float lum(vec3 c) {
	return dot(c, vec3(0.2126, 0.7152, 0.0722));
}

void vertex() {
	// Repère de l'objet avant le balancement : la texture suit le feuillage.
	obj_pos = VERTEX;
	obj_normal = NORMAL;
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sway > 0.0) {
		float h = max(VERTEX.y - sway_start, 0.0);
		float phase = TIME * 1.3 + wp.x * 0.31 + wp.z * 0.23;
		float gust = 0.6 + 0.4 * sin(TIME * 0.37 + wp.x * 0.05);
		vec2 off = vec2(sin(phase), cos(phase * 0.83)) * sway * h * h * 0.012 * wind_strength * gust;
		VERTEX.xz += off;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = retro_position(PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)), VIEWPORT_SIZE);
}

void fragment() {
	vec3 col = srgb_to_linear(COLOR.rgb) * tint.rgb;
	float rough = roughness_value;
	int layer = clamp(int(round((1.0 - COLOR.a) * 16.0)), 0, PROPS_LAYERS - 1);
	// Dérivées hors de la branche : pas de liseré aux arêtes entre deux faces.
	vec3 dpx = dFdx(obj_pos);
	vec3 dpy = dFdy(obj_pos);
	if (layer > 0 && surface_detail > 0.5) {
		vec3 an = abs(obj_normal);
		vec2 uv;
		vec2 gx;
		vec2 gy;
		vec3 t_axis;
		vec3 b_axis;
		// u suit t_axis ; le haut de l'image suit b_axis (normales au format OpenGL).
		if (an.y >= an.x && an.y >= an.z) {
			uv = obj_pos.xz; gx = dpx.xz; gy = dpy.xz;
			t_axis = vec3(1.0, 0.0, 0.0); b_axis = vec3(0.0, 0.0, -1.0);
		} else if (an.x >= an.z) {
			uv = vec2(obj_pos.z, -obj_pos.y); gx = vec2(dpx.z, -dpx.y); gy = vec2(dpy.z, -dpy.y);
			t_axis = vec3(0.0, 0.0, 1.0); b_axis = vec3(0.0, 1.0, 0.0);
		} else {
			uv = vec2(obj_pos.x, -obj_pos.y); gx = vec2(dpx.x, -dpx.y); gy = vec2(dpy.x, -dpy.y);
			t_axis = vec3(1.0, 0.0, 0.0); b_axis = vec3(0.0, 1.0, 0.0);
		}
		float k = PROPS_SCALE[layer];
		vec3 p = vec3(uv * k, float(layer));
		vec4 a = textureGrad(albedo_arr, p, gx * k, gy * k);
		a.rgb = srgb_to_linear(a.rgb);
		float detail = mix(1.0, lum(a.rgb) / max(lum(PROPS_MEAN[layer]), 0.005), PROPS_GRAIN[layer]);
		col = mix(a.rgb, col * detail, PROPS_TINT[layer]);
		col *= mix(0.78, 1.0, a.a);
		if (surface_detail > 1.5) {
			vec4 nr = textureGrad(normal_arr, p, gx * k, gy * k);
			vec3 tn = nr.rgb * 2.0 - 1.0;
			tn.xy *= normal_strength;
			vec3 n_obj = normalize(t_axis * tn.x + b_axis * tn.y + normalize(obj_normal) * tn.z);
			NORMAL = normalize((VIEW_MATRIX * (MODEL_MATRIX * vec4(n_obj, 0.0))).xyz);
			rough = mix(rough, nr.a, 0.75);
		}
	}
	ALBEDO = col + vec3(highlight * 0.18, highlight * 0.15, highlight * 0.08);
	ROUGHNESS = rough;
	// Sans sonde de réflexion, un métal ne reflète que le fond uni (sombre) : on l'atténue.
	METALLIC = metallic_value * 0.5;
	SPECULAR = 0.25;
	EMISSION = emission_color.rgb * emission_energy + vec3(highlight * 0.06, highlight * 0.05, highlight * 0.02);
	if (cutout) {
		vec3 cam = CAMERA_POSITION_WORLD;
		vec3 target = player_position + vec3(0.0, 0.9, 0.0);
		vec3 axis = target - cam;
		float len = length(axis);
		vec3 dir = axis / max(len, 0.001);
		float along = dot(world_pos - cam, dir);
		if (along < len - 0.4) {
			float perp = length(world_pos - (cam + dir * along));
			float fade = 1.0 - smoothstep(cutout_radius * 0.55, cutout_radius, perp);
			fade *= smoothstep(len * 0.25, len * 0.6, along);
			if (fade * 0.85 > bayer4(FRAGCOORD.xy)) {
				discard;
			}
		}
	}
}

// Éclairage diffus simple (style 32 bits).
void light() {
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * clamp(dot(NORMAL, LIGHT), 0.0, 1.0) * ATTENUATION;
}
