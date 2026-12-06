shader_type spatial;
// Zone d'attaque d'un ennemi, dessinée au sol pendant sa préparation.
// UV.x : distance au centre (0 -> 1, bord), UV.y : position le long de l'arc (0 -> 1).
// La zone se remplit du centre vers le bord ; le coup part quand elle est pleine.
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;

uniform vec4 tint : source_color = vec4(0.95, 0.28, 0.12, 1.0);
uniform float fill = 0.0;
uniform float alpha = 1.0;
// 1 pour un secteur (bords latéraux visibles), 0 pour un disque ou une ligne.
uniform float sides = 1.0;

void fragment() {
	float r = UV.x;
	float rim = smoothstep(0.9, 0.97, r);
	float lat = sides * (1.0 - smoothstep(0.0, 0.035, min(UV.y, 1.0 - UV.y)));
	float inside = step(r, fill);
	float front = inside * smoothstep(fill - 0.08, fill, r);
	float a = rim * 0.75 + lat * 0.45 + 0.07 + inside * 0.22 + front * 0.45;
	ALBEDO = tint.rgb * (1.0 + front * 0.6);
	ALPHA = clamp(a * alpha, 0.0, 1.0);
}
