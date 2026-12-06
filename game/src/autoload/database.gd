extends Node
## Base de données du jeu : charge et valide les fichiers JSON du dossier data/.
##
## Tout le contenu (objets, recettes, ennemis, zones, butin, structures,
## compétences, ressources récoltables) est défini dans des fichiers de données
## afin de pouvoir enrichir le jeu sans toucher au code.

const DATA_DIR := "res://data/"

var items: Dictionary = {}        ## id -> ItemDef
var recipes: Dictionary = {}      ## id -> Dictionary
var recipe_order: Array = []      ## ids dans l'ordre du fichier
var resources: Dictionary = {}    ## id -> Dictionary (arbres, rochers...)
var enemies: Dictionary = {}      ## id -> Dictionary
var zones: Dictionary = {}        ## id -> Dictionary
var zone_order: Array = []
var loot_tables: Dictionary = {}  ## id -> Dictionary
var structures: Dictionary = {}   ## id -> Dictionary
var structure_order: Array = []
var skills: Dictionary = {}       ## id -> Dictionary
var skill_order: Array = []

var load_errors: PackedStringArray = []


func _ready() -> void:
	load_all()


func load_all() -> void:
	load_errors.clear()
	items.clear()
	for entry in _load_list("items.json"):
		var def := ItemDef.from_dict(entry)
		if def.id == "":
			load_errors.append("items.json : objet sans identifiant")
			continue
		items[def.id] = def
	recipes.clear()
	recipe_order.clear()
	for entry in _load_list("recipes.json"):
		recipes[entry["id"]] = entry
		recipe_order.append(entry["id"])
	resources = _load_map("resources.json")
	enemies = _load_map("enemies.json")
	loot_tables = _load_map("loot_tables.json")
	zones.clear()
	zone_order.clear()
	for entry in _load_list("zones.json"):
		zones[entry["id"]] = entry
		zone_order.append(entry["id"])
	structures.clear()
	structure_order.clear()
	for entry in _load_list("structures.json"):
		structures[entry["id"]] = entry
		structure_order.append(entry["id"])
	skills.clear()
	skill_order.clear()
	for entry in _load_list("skills.json"):
		skills[entry["id"]] = entry
		skill_order.append(entry["id"])
	_validate()
	for e in load_errors:
		push_error("[Database] " + e)


func _read_json(file_name: String) -> Variant:
	var path := DATA_DIR + file_name
	if not FileAccess.file_exists(path):
		load_errors.append("Fichier manquant : " + path)
		return null
	var text := FileAccess.get_file_as_string(path)
	var json := JSON.new()
	var err := json.parse(text)
	if err != OK:
		load_errors.append("%s ligne %d : %s" % [file_name, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


func _load_list(file_name: String) -> Array:
	var data: Variant = _read_json(file_name)
	if data is Array:
		return data
	if data != null:
		load_errors.append(file_name + " : une liste est attendue")
	return []


func _load_map(file_name: String) -> Dictionary:
	var data: Variant = _read_json(file_name)
	if data is Dictionary:
		return data
	if data != null:
		load_errors.append(file_name + " : un objet est attendu")
	return {}


# --- Accès -----------------------------------------------------------------

func get_item(id: String) -> ItemDef:
	return items.get(id, null)


func has_item(id: String) -> bool:
	return items.has(id)


func item_name(id: String) -> String:
	var def: ItemDef = items.get(id, null)
	return def.name if def else id


func get_recipe(id: String) -> Dictionary:
	return recipes.get(id, {})


func get_enemy(id: String) -> Dictionary:
	return enemies.get(id, {})


func get_zone(id: String) -> Dictionary:
	return zones.get(id, {})


func get_structure(id: String) -> Dictionary:
	return structures.get(id, {})


func get_resource_def(id: String) -> Dictionary:
	return resources.get(id, {})


## Tire le contenu d'une table de butin. Renvoie [{id, count}].
func roll_loot(table_id: String, rng: RandomNumberGenerator) -> Array:
	var result: Array = []
	var table: Dictionary = loot_tables.get(table_id, {})
	if table.is_empty():
		return result
	for guaranteed in table.get("always", []):
		result.append({"id": guaranteed["id"], "count": _roll_count(guaranteed, rng)})
	var rolls_range: Array = table.get("rolls", [1, 1])
	var rolls := rng.randi_range(int(rolls_range[0]), int(rolls_range[1]))
	var entries: Array = table.get("entries", [])
	var total_weight := 0.0
	for e in entries:
		total_weight += float(e.get("weight", 1))
	if total_weight <= 0.0:
		return result
	for i in rolls:
		var pick := rng.randf() * total_weight
		for e in entries:
			pick -= float(e.get("weight", 1))
			if pick <= 0.0:
				if str(e["id"]) != "nothing":
					result.append({"id": e["id"], "count": _roll_count(e, rng)})
				break
	return result


func _roll_count(entry: Dictionary, rng: RandomNumberGenerator) -> int:
	var c: Variant = entry.get("count", 1)
	if c is Array:
		return rng.randi_range(int(c[0]), int(c[1]))
	return int(c)


# --- Validation ------------------------------------------------------------

func _check_item(ref: String, context: String) -> void:
	if not items.has(ref):
		load_errors.append("%s : objet inconnu « %s »" % [context, ref])


func _validate() -> void:
	for id in items:
		var def: ItemDef = items[id]
		if not ItemDef.CATEGORY_NAMES.has(def.category):
			load_errors.append("Objet %s : catégorie inconnue %s" % [id, def.category])
		if def.is_firearm():
			_check_item(str(def.weapon.get("ammo", "")), "Arme " + id)
		if def.is_placeable() and not structures.has(str(def.place.get("structure", ""))):
			load_errors.append("Objet %s : structure inconnue" % id)
	for rid in recipes:
		var r: Dictionary = recipes[rid]
		_check_item(str(r.get("result", "")), "Recette " + rid)
		for ing in r.get("ingredients", []):
			_check_item(str(ing.get("id", "")), "Recette " + rid)
	for tid in loot_tables:
		for e in loot_tables[tid].get("entries", []):
			if str(e["id"]) != "nothing":
				_check_item(str(e["id"]), "Butin " + tid)
		for e in loot_tables[tid].get("always", []):
			_check_item(str(e["id"]), "Butin " + tid)
	for rid in resources:
		for y in resources[rid].get("yield", []):
			_check_item(str(y.get("id", "")), "Ressource " + rid)
		for y in resources[rid].get("final_yield", []):
			_check_item(str(y.get("id", "")), "Ressource " + rid)
	for eid in enemies:
		var lt := str(enemies[eid].get("loot", ""))
		if lt != "" and not loot_tables.has(lt):
			load_errors.append("Ennemi %s : table de butin inconnue %s" % [eid, lt])
	for zid in zones:
		var z: Dictionary = zones[zid]
		for spawn in z.get("enemies", []):
			if not enemies.has(str(spawn.get("id", ""))):
				load_errors.append("Zone %s : ennemi inconnu %s" % [zid, spawn.get("id", "")])
		for res in z.get("resources", []):
			if not resources.has(str(res.get("id", ""))):
				load_errors.append("Zone %s : ressource inconnue %s" % [zid, res.get("id", "")])
		for req in z.get("requires", []):
			_check_item(str(req), "Zone " + zid)
		for poi in z.get("poi", []):
			if not PoiBuilder.TYPES.has(str(poi.get("id", ""))):
				load_errors.append("Zone %s : lieu inconnu %s" % [zid, poi.get("id", "")])
		if z.has("stash") and not loot_tables.has(str(z["stash"])):
			load_errors.append("Zone %s : table de cache inconnue %s" % [zid, z["stash"]])
		for res in z.get("rare", []):
			if not resources.has(str(res.get("id", ""))):
				load_errors.append("Zone %s : ressource rare inconnue %s" % [zid, res.get("id", "")])
		for ev in z.get("events", {}):
			if not ev in ["airdrop", "horde"]:
				load_errors.append("Zone %s : événement inconnu %s" % [zid, ev])
	for t in ["camp_poi", "luggage", "heli_crate", "airdrop"]:
		if not loot_tables.has(t):
			load_errors.append("Table de butin manquante : " + t)
	for sid in structures:
		var s: Dictionary = structures[sid]
		for tier in s.get("tiers", []):
			for ing in tier.get("cost", []):
				_check_item(str(ing.get("id", "")), "Structure " + sid)
	_validate_sounds()


## Chaque son cité par les données ou le code doit exister (fichier ou variantes _1, _2...).
func _check_sound(sound: String, context: String) -> void:
	var base := "res://assets/sounds/" + sound
	if not ResourceLoader.exists(base + ".wav") and not ResourceLoader.exists(base + "_1.wav"):
		load_errors.append("%s : son introuvable « %s »" % [context, sound])


func _validate_sounds() -> void:
	for zid in zones:
		var z: Dictionary = zones[zid]
		_check_sound(str(z.get("ambience", "amb_forest")), "Zone " + zid)
		_check_sound(str(z.get("ambience_night", z.get("ambience", "amb_forest"))), "Zone " + zid)
		for key in ["ambient_day", "ambient_night"]:
			for ev in z.get(key, {}):
				if not AmbienceDirector.EVENTS.has(ev):
					load_errors.append("Zone %s : événement d'ambiance inconnu « %s »" % [zid, ev])
	for ev in AmbienceDirector.EVENTS:
		_check_sound(str(AmbienceDirector.EVENTS[ev]["sound"]), "Ambiance " + ev)
	for id in items:
		var def: ItemDef = items[id]
		if def.is_firearm():
			for key in ["sound", "reload_sound", "cycle_sound", "shell"]:
				if def.weapon.has(key):
					_check_sound(str(def.weapon[key]), "Arme " + id)
	for rid in resources:
		if resources[rid].has("sound"):
			_check_sound(str(resources[rid]["sound"]), "Ressource " + rid)
	for m in LootContainer.OPEN_SOUNDS:
		_check_sound(str(LootContainer.OPEN_SOUNDS[m]), "Conteneur " + m)
	for sid in structures:
		for t in structures[sid].get("tiers", []).size():
			_check_sound(Structure.place_sound(sid, t), "Structure " + sid)
	for surf in Zone.SURFACES:
		_check_sound("step_" + surf, "Pas")
	for sound in ["step_paw", "step_heavy", "step_drag", "loop_fire", "loop_water", "loop_toxic", "build_upgrade", "build_dismantle", "human_idle",
			"plane_flyby", "crate_land", "poi_found", "horde_far"]:
		_check_sound(sound, "Son")
