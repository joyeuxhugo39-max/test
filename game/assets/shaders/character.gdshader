// Personnages : couleurs par sommet, flash d'impact et dissolution à la mort.
shader_type spatial;
render_mode diffuse_burley, specular_schlick_ggx;

uniform float flash = 0.0;
uniform vec4 flash_color : source_color = vec4(1.0, 0.85, 0.75, 1.0);
uniform float dissolve = 0.0;
uniform vec4 tint : source_color = vec4(1.0);
uniform float roughness_value = 0.8;
uniform vec4 eye_glow : source_color = vec4(0.0, 0.0, 0.0, 1.0);

varying vec3 local_pos;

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
}

void fragment() {
	if (dissolve > 0.0 && hash(floor(local_pos * 24.0)) < dissolve) {
		discard;
	}
	vec3 col = srgb_to_linear(COLOR.rgb) * tint.rgb;
	// Les sommets « yeux » ont une couleur pure rouge saturée : on les fait briller.
	float is_eye = step(0.9, COLOR.r) * step(COLOR.g, 0.1) * step(COLOR.b, 0.1);
	ALBEDO = mix(col, flash_color.rgb, flash * 0.55);
	ROUGHNESS = roughness_value;
	SPECULAR = 0.3;
	EMISSION = flash_color.rgb * flash * 0.9 + eye_glow.rgb * is_eye * 3.0;
}
