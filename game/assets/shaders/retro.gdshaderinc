// Rendu « rétro 32 bits » commun aux matériaux du monde (voir Retro) :
//  - sommets calés sur une grille d'écran grossière : les polygones « vibrent » légèrement
//    quand la caméra bouge, comme sur les consoles 32 bits ;
//  - éclairage diffus simple (Lambert, sans reflet spéculaire).
// L'image 3D est en outre calculée en basse résolution (agrandie sans lissage) et ses
// couleurs sont tramées (screen_fx.gdshader).

// Lignes de la grille par demi-hauteur d'écran (0 : pas de calage).
global uniform float retro_snap;

vec4 retro_position(vec4 clip, vec2 viewport) {
	if (retro_snap > 0.0) {
		vec2 grid = vec2(retro_snap * viewport.x / max(viewport.y, 1.0), retro_snap);
		clip.xy = round(clip.xy / clip.w * grid) / grid * clip.w;
	}
	return clip;
}
