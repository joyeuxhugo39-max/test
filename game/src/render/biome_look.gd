class_name BiomeLook
extends RefCounted
## Identité visuelle d'un lieu : teintes appliquées par DayNight par-dessus le cycle
## jour/nuit (soleil, ambiance, brouillard), étalonnage, brume au sol et poussières
## en suspension (voir Atmosphere). Les valeurs neutres ne changent rien.
##
## Principe de la direction artistique : chaleur = sécurité (refuge, feu), froid = danger.

var sun_tint := Color(1, 1, 1)
var sun_energy := 1.0
var ambient_tint := Color(1, 1, 1)
var ambient_energy := 1.0
## Multiplicateur de lune et d'ambiance la nuit (lisibilité des zones sombres).
var night_lift := 1.0
var fog_tint := Color(1, 1, 1)
## Densité ajoutée au brouillard exponentiel.
var fog_density := 0.0
## Brume au ras du sol (brouillard de hauteur) : densité et hauteur de la nappe.
var ground_fog := 0.0
var ground_fog_height := 1.5
var saturation := 0.78
var contrast := 1.08
var exposure := 1.1
## Particules d'ambiance (Atmosphere.motes) : "", "ash", "dust", "spores", "pollen", "snow".
var motes := ""
var motes_color := Color(1, 1, 1, 0.5)
## Nappes de brume (Atmosphere.fog_bank) : nombre et couleur.
var fog_banks := 0
var fog_bank_color := Color(0.6, 0.65, 0.7)


static func for_zone(zone_id: String) -> BiomeLook:
	var l := BiomeLook.new()
	match zone_id:
		"refuge":
			# Le seul endroit chaud : ambiance dorée, peu de brume.
			l.sun_tint = Color(1.05, 1.0, 0.93)
			l.ambient_tint = Color(1.05, 1.0, 0.93)
			l.fog_tint = Color(1.1, 1.0, 0.86)
			l.ambient_energy = 1.08
			l.night_lift = 1.25
			l.saturation = 0.8
			l.motes = "pollen"
			l.motes_color = Color(1.0, 0.86, 0.6, 0.55)
		"forest":
			# Brume froide entre les troncs, sous-bois humide.
			l.sun_tint = Color(0.94, 1.0, 0.98)
			l.ambient_tint = Color(0.88, 0.98, 0.95)
			l.ambient_energy = 1.12
			l.night_lift = 1.5
			l.fog_tint = Color(0.84, 0.95, 0.96)
			l.fog_density = 0.002
			l.ground_fog = 0.012
			l.ground_fog_height = 1.2
			l.saturation = 0.8
			l.contrast = 1.12
			l.exposure = 1.05
			l.motes = "dust"
			l.motes_color = Color(0.8, 0.86, 0.8, 0.4)
			l.fog_banks = 6
			l.fog_bank_color = Color(0.62, 0.68, 0.7)
		"quarry":
			# Poussière minérale, lumière crue et blanchie.
			l.sun_tint = Color(1.04, 1.0, 0.94)
			l.ambient_tint = Color(1.05, 1.02, 0.96)
			l.fog_tint = Color(1.04, 1.0, 0.92)
			l.fog_density = 0.0015
			l.saturation = 0.7
			l.contrast = 1.14
			l.exposure = 1.02
			l.motes = "dust"
			l.motes_color = Color(0.9, 0.86, 0.78, 0.5)
		"town":
			# Béton froid, gris bleuté.
			l.sun_tint = Color(0.94, 0.97, 1.04)
			l.ambient_tint = Color(0.92, 0.97, 1.06)
			l.fog_tint = Color(0.9, 0.96, 1.06)
			l.fog_density = 0.001
			l.saturation = 0.62
			l.contrast = 1.12
			l.motes = "ash"
			l.motes_color = Color(0.72, 0.72, 0.72, 0.5)
		"industrial":
			# Brume de rouille, ciel jaunâtre et lourd.
			l.sun_tint = Color(1.06, 0.98, 0.84)
			l.ambient_tint = Color(1.04, 0.98, 0.88)
			l.fog_tint = Color(1.06, 0.98, 0.82)
			l.fog_density = 0.003
			l.saturation = 0.72
			l.contrast = 1.14
			l.motes = "ash"
			l.motes_color = Color(0.62, 0.55, 0.48, 0.55)
		"bunker":
			# Le plus froid : bleu acier, aucune chaleur.
			l.sun_tint = Color(0.88, 0.95, 1.08)
			l.ambient_tint = Color(0.86, 0.94, 1.1)
			l.fog_tint = Color(0.88, 0.95, 1.06)
			l.fog_density = 0.002
			l.saturation = 0.6
			l.contrast = 1.14
			l.motes = "snow"
			l.motes_color = Color(0.86, 0.9, 0.96, 0.5)
		"crater":
			# Brouillard toxique vert, spores luminescentes.
			l.sun_tint = Color(0.96, 1.0, 0.9)
			l.ambient_tint = Color(0.94, 1.0, 0.9)
			l.fog_tint = Color(0.86, 0.94, 0.8)
			l.fog_density = 0.006
			l.ground_fog = 0.02
			l.ground_fog_height = 1.8
			l.saturation = 0.6
			l.motes = "spores"
			l.motes_color = Color(0.72, 0.9, 0.3, 0.75)
			l.fog_banks = 8
			l.fog_bank_color = Color(0.5, 0.62, 0.3)
	return l


## Veillée du menu principal : heure bleue glacée, seul le feu réchauffe.
static func menu() -> BiomeLook:
	var l := BiomeLook.new()
	l.sun_tint = Color(0.62, 0.78, 1.15)
	l.sun_energy = 0.9
	l.ambient_tint = Color(0.7, 0.86, 1.12)
	l.ambient_energy = 0.9
	l.fog_tint = Color(0.82, 1.02, 1.3)
	l.fog_density = 0.006
	l.ground_fog = 0.12
	l.ground_fog_height = 1.0
	l.saturation = 0.8
	l.contrast = 1.14
	l.exposure = 1.15
	l.fog_banks = 7
	l.fog_bank_color = Color(0.42, 0.5, 0.6)
	return l
