// Grille de construction : lignes tous les 2 m autour du curseur, limitées à la zone
// constructible, et emprise de l'élément visé (verte si valide, rouge sinon).
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec2 area_min;
uniform vec2 area_max;
uniform vec2 cursor;
// Emprise : coin min (x, z) puis coin max (x, z).
uniform vec4 cell_rect;
uniform vec4 line_color : source_color = vec4(0.96, 0.78, 0.42, 0.6);
uniform vec4 cell_color : source_color = vec4(0.45, 0.95, 0.4, 0.3);
uniform float grid = 2.0;
uniform float radius = 7.5;
uniform float pulse = 0.0;

varying vec3 world_pos;

void vertex() {
	world_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	vec2 p = world_pos.xz;
	// Distance (en mètres) à la ligne de grille la plus proche, lissée à l'écran.
	vec2 g = abs(fract(p / grid - 0.5) - 0.5) * grid;
	vec2 w = fwidth(p) * 1.5 + 0.015;
	float line = 1.0 - min(smoothstep(0.0, w.x, g.x), smoothstep(0.0, w.y, g.y));
	float fade = 1.0 - smoothstep(radius * 0.45, radius, distance(p, cursor));
	vec2 in_lo = step(area_min, p);
	vec2 in_hi = step(p, area_max);
	float inside = in_lo.x * in_lo.y * in_hi.x * in_hi.y;
	float a_line = line_color.a * line * fade * inside;
	vec2 c_lo = step(cell_rect.xy, p);
	vec2 c_hi = step(p, cell_rect.zw);
	float cell = c_lo.x * c_lo.y * c_hi.x * c_hi.y;
	// Bord de l'emprise plus marqué.
	vec2 e = min(p - cell_rect.xy, cell_rect.zw - p);
	float edge = cell * (1.0 - smoothstep(0.0, 0.08 + w.x, min(e.x, e.y)));
	float a_cell = cell * cell_color.a * (0.75 + 0.25 * pulse) + edge * 0.5;
	ALPHA = clamp(max(a_line, a_cell), 0.0, 1.0);
	ALBEDO = mix(line_color.rgb, cell_color.rgb, clamp(a_cell / max(ALPHA, 0.001), 0.0, 1.0));
}
