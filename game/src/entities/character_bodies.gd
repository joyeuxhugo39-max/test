class_name CharacterBodies
extends RefCounted
## Corps des personnages : modèles low-poly aux proportions réalistes du pack CC0
## « Scitizia : pessoas », préparés par tools/build_characters.py (assets/characters/,
## data/characters.json). Squelette aux noms et repères de HumanoidModel.
##
## Le jeu choisit un corps d'après le rôle (joueur, rôdeur, pillard...) ; les variantes
## (vêtements reteints, infectés, foulard) sont faites par character_tex.gdshader.

const DIR := "res://assets/characters/"
const DATA := "res://data/characters.json"

## Corps possibles par rôle (le premier est celui par défaut).
const ROLES := {
	"player": ["multidao_05"],
	# Multijoueur : corps de chaque joueur d'après son numéro (1 = l'hôte, même corps qu'en solo).
	"remote": ["multidao_20", "multidao_05", "multidao_09", "multidao_15", "multidao_02", "multidao_01", "multidao_19", "multidao_07"],
	"survivor": ["multidao_05", "multidao_20", "multidao_09", "multidao_01"],
	"walker": ["multidao_01", "multidao_03", "multidao_04", "multidao_11", "multidao_12", "multidao_17", "multidao_21", "multidao_02", "multidao_06"],
	"runner": ["multidao_07", "multidao_19", "multidao_02", "multidao_01"],
	"brute": ["multidao_24", "multidao_15", "multidao_06"],
	"bloater": ["multidao_06", "multidao_21", "multidao_17"],
	"screamer": ["multidao_09", "multidao_12", "multidao_04", "multidao_19"],
	"soldier": ["multidao_08", "multidao_18"],
	"bandit": ["multidao_15", "multidao_20", "multidao_05", "multidao_24"],
	"gunner": ["multidao_18", "multidao_06", "multidao_01"],
}

static var _meta: Dictionary = {}
static var _scenes: Dictionary = {}
static var _textures: Dictionary = {}


static func meta(id: String) -> Dictionary:
	if _meta.is_empty():
		var f := FileAccess.open(DATA, FileAccess.READ)
		if f:
			var d: Variant = JSON.parse_string(f.get_as_text())
			if d is Dictionary:
				_meta = d
	return _meta.get(id, {})


static func has(id: String) -> bool:
	return not meta(id).is_empty()


## Corps d'un rôle ; `index` < 0 : le corps par défaut, sinon un corps de la liste.
static func pick(role: String, index: int = -1) -> String:
	var list: Array = ROLES.get(role, ROLES["walker"])
	if index < 0:
		return list[0]
	return list[index % list.size()]


static func scene(id: String) -> PackedScene:
	if not _scenes.has(id):
		_scenes[id] = load(DIR + id + ".glb")
	return _scenes[id]


static func texture(id: String) -> Texture2D:
	if not _textures.has(id):
		_textures[id] = load(DIR + id + ".png")
	return _textures[id]


## Squelette animable du corps (avec son maillage), prêt à être ajouté à la scène.
static func instantiate(id: String) -> Skeleton3D:
	var root := scene(id).instantiate()
	var found := root.find_children("*", "Skeleton3D", true, false)
	var sk: Skeleton3D = found[0] if not found.is_empty() else null
	if sk:
		sk.get_parent().remove_child(sk)
		sk.owner = null
		for c in sk.get_children():
			c.owner = null
	root.free()
	return sk
