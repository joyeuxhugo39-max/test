// Ciel d'ambiance (jamais affiché : la caméra regarde le sol). Il fournit la lumière
// ambiante et les reflets : plus claire d'en haut, renvoyée par le sol d'en bas.
// Il n'utilise pas la direction du soleil : la lumière ambiante n'est recalculée que
// lorsque ses couleurs changent (voir DayNight._update_sky), pas à chaque image.
shader_type sky;

uniform vec3 top_color : source_color = vec3(0.35, 0.42, 0.55);
uniform vec3 horizon_color : source_color = vec3(0.5, 0.52, 0.5);
uniform vec3 ground_horizon_color : source_color = vec3(0.4, 0.4, 0.38);
uniform vec3 ground_color : source_color = vec3(0.15, 0.14, 0.11);
uniform float sky_curve = 0.12;
uniform float ground_curve = 0.05;

void sky() {
	float v_angle = acos(clamp(EYEDIR.y, -1.0, 1.0));
	if (EYEDIR.y >= 0.0) {
		float c = 1.0 - v_angle / (PI * 0.5);
		COLOR = mix(horizon_color, top_color, clamp(1.0 - pow(1.0 - c, 1.0 / sky_curve), 0.0, 1.0));
	} else {
		float c = (v_angle - PI * 0.5) / (PI * 0.5);
		COLOR = mix(ground_horizon_color, ground_color, clamp(1.0 - pow(1.0 - c, 1.0 / ground_curve), 0.0, 1.0));
	}
}
