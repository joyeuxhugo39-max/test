class_name Progression
extends RefCounted
## Expérience, niveaux et compétences du joueur.
##
## Chaque niveau donne un point de compétence. Les compétences (data/skills.json)
## ont plusieurs rangs ; chaque rang ajoute ses « effects » aux bonus du joueur.

const MAX_LEVEL := 50

var level := 1
var xp := 0
var skill_points := 0
var skills: Dictionary = {}   ## id -> rang


static func xp_for_level(lvl: int) -> int:
	return int(round(90.0 * pow(float(lvl), 1.45)))


func xp_to_next() -> int:
	return xp_for_level(level)


func xp_ratio() -> float:
	if level >= MAX_LEVEL:
		return 1.0
	return clampf(float(xp) / float(xp_to_next()), 0.0, 1.0)


## Ajoute de l'expérience. Renvoie le nombre de niveaux gagnés.
func add_xp(amount: int) -> int:
	if amount <= 0 or level >= MAX_LEVEL:
		return 0
	xp += amount
	var gained := 0
	while level < MAX_LEVEL and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		skill_points += 1
		gained += 1
	if level >= MAX_LEVEL:
		xp = 0
	return gained


func skill_rank(id: String) -> int:
	return int(skills.get(id, 0))


## Raison pour laquelle la compétence ne peut pas être améliorée ("" si possible).
func upgrade_block_reason(id: String) -> String:
	var def: Dictionary = Database.skills.get(id, {})
	if def.is_empty():
		return "Compétence inconnue"
	var rank := skill_rank(id)
	if rank >= int(def.get("max_rank", 1)):
		return "Rang maximal atteint"
	var req_level := int(def.get("level", 1)) + rank * int(def.get("level_step", 0))
	if level < req_level:
		return "Niveau %d requis" % req_level
	var req_skill := str(def.get("requires", ""))
	if req_skill != "" and skill_rank(req_skill) <= 0:
		return "Requiert : %s" % str(Database.skills.get(req_skill, {}).get("name", req_skill))
	if skill_points < 1:
		return "Aucun point de compétence"
	return ""


func upgrade_skill(id: String) -> bool:
	if upgrade_block_reason(id) != "":
		return false
	skills[id] = skill_rank(id) + 1
	skill_points -= 1
	return true


## Somme des bonus d'un type donné apportés par les compétences.
func bonus(stat: String) -> float:
	var total := 0.0
	for id in skills:
		var def: Dictionary = Database.skills.get(id, {})
		total += float(def.get("effects", {}).get(stat, 0.0)) * int(skills[id])
	return total


func to_dict() -> Dictionary:
	return {"level": level, "xp": xp, "points": skill_points, "skills": skills.duplicate()}


func load_dict(d: Dictionary) -> void:
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	skill_points = int(d.get("points", 0))
	skills = {}
	var s: Dictionary = d.get("skills", {})
	for k in s:
		skills[k] = int(s[k])
