// Feuillage découpé (style 32 bits) : rameaux, bouquets de feuilles, herbes hautes et
// fougères dessinés dans foliage.png (voir tools/build_foliage.py), posés sur des plans.
// - La couleur de sommet teinte chaque arbre ; la texture apporte ses variations.
// - Normales « en boule » (depuis le centre de la couronne) : éclairage doux du volume,
//   sans facettes ni faces arrière noires.
// - sway et cutout : comme le shader des objets (vent, objets ajourés devant le joueur).
shader_type spatial;
render_mode blend_mix, depth_draw_opaque, cull_disabled, diffuse_burley, specular_disabled;

#include "res://assets/shaders/retro.gdshaderinc"

#include "res://assets/shaders/foliage_layers.gdshaderinc"

// Couleurs en sRGB, décodées dans le shader (comme les autres textures du décor).
uniform sampler2D atlas : filter_nearest_mipmap, repeat_disable;
uniform float sway = 0.0;
uniform float sway_start = 0.8;
uniform bool cutout = false;
uniform float cutout_radius = 1.9;
uniform vec4 tint : source_color = vec4(1.0);
uniform float highlight = 0.0;

global uniform vec3 player_position;
global uniform float wind_strength;

varying vec3 world_pos;

float bayer4(vec2 p) {
	ivec2 q = ivec2(mod(p, 4.0));
	int i = q.x + q.y * 4;
	float m[16] = float[16](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return (m[i] + 0.5) / 16.0;
}

vec3 srgb_to_linear(vec3 c) {
	return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(vec3(0.04045), c));
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	if (sway > 0.0) {
		float h = max(VERTEX.y - sway_start, 0.0);
		float phase = TIME * 1.3 + wp.x * 0.31 + wp.z * 0.23;
		float gust = 0.6 + 0.4 * sin(TIME * 0.37 + wp.x * 0.05);
		vec2 off = vec2(sin(phase), cos(phase * 0.83)) * sway * h * h * 0.012 * wind_strength * gust;
		// Frémissement des pointes (UV loin du rameau) en plus du balancement d'ensemble.
		off += vec2(sin(TIME * 3.1 + wp.z * 1.7), cos(TIME * 2.7 + wp.x * 1.3)) * 0.02 * sway * wind_strength;
		VERTEX.xz += off;
	}
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = retro_position(PROJECTION_MATRIX * (MODELVIEW_MATRIX * vec4(VERTEX, 1.0)), VIEWPORT_SIZE);
}

void fragment() {
	vec4 t = texture(atlas, UV);
	if (t.a < 0.5) {
		discard;
	}
	int cell = clamp(int(UV.x * 2.0) + 2 * int(UV.y * 2.0), 0, 3);
	vec3 col = srgb_to_linear(t.rgb) / FOLIAGE_MEAN[cell] * srgb_to_linear(COLOR.rgb) * tint.rgb;
	ALBEDO = col + vec3(highlight * 0.18, highlight * 0.15, highlight * 0.08);
	ROUGHNESS = 0.9;
	// Plans vus de dos : même normale « en boule » que de face.
	if (!FRONT_FACING) {
		NORMAL = -NORMAL;
	}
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

// Éclairage diffus enveloppant : le feuillage laisse passer un peu de lumière.
void light() {
	float d = dot(NORMAL, LIGHT) * 0.6 + 0.4;
	DIFFUSE_LIGHT += LIGHT_COLOR / PI * clamp(d, 0.0, 1.0) * ATTENUATION;
}
