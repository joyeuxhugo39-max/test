class_name StatusEffects
extends RefCounted
## Catalogue des effets d'état (saignement, intoxication...).
##
## Les effets « temporaires » sont stockés dans PlayerStats.effects avec une durée
## restante (en secondes réelles) ; les effets « dérivés » (affamé, surchargé...)
## sont recalculés à chaque frame à partir des statistiques.

const DEFS := {
	"bleeding": {
		"name": "Saignement", "kind": "bad", "duration": 90.0,
		"desc": "Perte de santé continue. Un bandage arrête l'hémorragie.",
		"health_per_sec": -0.6,
	},
	"food_poisoning": {
		"name": "Intoxication alimentaire", "kind": "bad", "duration": 120.0,
		"desc": "Faim et soif chutent plus vite, endurance réduite. Antibiotiques ou repos.",
		"hunger_mult": 2.0, "thirst_mult": 2.5, "stamina_regen_mult": 0.6,
	},
	"infection": {
		"name": "Infection", "kind": "bad", "duration": 300.0,
		"desc": "Blessure infectée : la santé diminue lentement. Antibiotiques nécessaires.",
		"health_per_sec": -0.15, "no_regen": true,
	},
	"toxic": {
		"name": "Contamination", "kind": "bad", "duration": 0.0,
		"desc": "Air toxique : la santé diminue. Un masque à gaz protège.",
		"health_per_sec": -1.2,
	},
	"painkillers": {
		"name": "Antidouleurs", "kind": "good", "duration": 60.0,
		"desc": "Régénération de santé accélérée.",
		"health_per_sec": 0.5,
	},
	"well_fed": {
		"name": "Rassasié", "kind": "good", "duration": 0.0,
		"desc": "Faim et soif élevées : la santé se régénère plus vite.",
	},
	"warm": {
		"name": "Réchauffé", "kind": "good", "duration": 0.0,
		"desc": "Près d'un feu : l'énergie se recharge doucement.",
	},
	"starving": {
		"name": "Affamé", "kind": "bad", "duration": 0.0,
		"desc": "Faim à zéro : vous perdez de la santé.",
	},
	"hungry": {
		"name": "Faim", "kind": "warn", "duration": 0.0,
		"desc": "Endurance réduite, pas de régénération de santé.",
	},
	"dehydrated": {
		"name": "Déshydraté", "kind": "bad", "duration": 0.0,
		"desc": "Soif à zéro : vous perdez rapidement de la santé.",
	},
	"thirsty": {
		"name": "Soif", "kind": "warn", "duration": 0.0,
		"desc": "Endurance maximale réduite.",
	},
	"exhausted": {
		"name": "Épuisé", "kind": "bad", "duration": 0.0,
		"desc": "Énergie très basse : déplacements ralentis, endurance réduite. Dormez.",
	},
	"tired": {
		"name": "Fatigué", "kind": "warn", "duration": 0.0,
		"desc": "Récupération d'endurance réduite.",
	},
	"overloaded": {
		"name": "Surchargé", "kind": "warn", "duration": 0.0,
		"desc": "Trop de poids : impossible de courir, déplacements ralentis.",
	},
}


static func display_name(id: String) -> String:
	return str(DEFS.get(id, {}).get("name", id))


static func get_def(id: String) -> Dictionary:
	return DEFS.get(id, {})


static func default_duration(id: String) -> float:
	return float(DEFS.get(id, {}).get("duration", 30.0))
