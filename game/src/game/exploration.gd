class_name Exploration
extends RefCounted
## Règles de l'exploration : carnets qui signalent une cache, cache trouvée,
## lieux découverts. Fonctions sans état propre (l'état vit dans PlayerData et
## dans l'état des zones), partagées par le joueur, le monde, l'interface et les tests.


## Lit un carnet : signale la cache secrète d'une zone d'expédition à portée du
## survivant (niveau de la zone au plus 4 au-dessus du sien, cache pas encore vidée).
## Renvoie le texte à afficher.
static func read_note(p: PlayerData, rng: RandomNumberGenerator) -> String:
	var candidates: Array = []
	for zid in Database.zones:
		var z: Dictionary = Database.zones[zid]
		if not z.has("stash") or p.rumors.has(zid) or stash_looted(zid):
			continue
		if int(z.get("level", 1)) > p.progression.level + 4:
			continue
		candidates.append(zid)
	if candidates.is_empty():
		Game.add_xp(4, "Lecture")
		return "Le carnet ne parle que d'endroits déjà fouillés."
	# Priorité à la zone où l'on se trouve : la piste est tout de suite exploitable.
	var zid: String = Game.current_zone if candidates.has(Game.current_zone) and rng.randf() < 0.5 else candidates[rng.randi() % candidates.size()]
	p.rumors.append(zid)
	Game.add_xp(8, "Lecture")
	return "Carnet : une cache serait dissimulée %s." % where(zid)


## « au nord-est de la zone « Forêt des Pendus » » ; sans direction quand elle est
## inconnue (invité : l'hôte n'a pas encore transmis la graine de cette zone).
static func where(zone_id: String) -> String:
	var zname := str(Database.get_zone(zone_id).get("name", zone_id))
	var dir := direction(zone_id)
	if dir == "":
		return "dans la zone « %s »" % zname
	return "%s de la zone « %s »" % [dir, zname]


static func direction(zone_id: String) -> String:
	if Net.is_guest() and zone_id != Game.current_zone:
		return ""
	var area := PoiBuilder.stash_area(zone_id)
	return str(area.get("direction", ""))


static func stash_looted(zone_id: String) -> bool:
	if not Game.zone_states.has(zone_id):
		return false
	var c: Dictionary = Game.zone_states[zone_id].get("containers", {}).get("stash", {})
	return bool(c.get("searched", false))


## Cache fouillée pour la première fois par ce joueur.
static func stash_found(zone: Zone) -> void:
	Game.player.rumors.erase(zone.zone_id)
	Game.add_xp(PoiBuilder.STASH_XP, "Cache secrète")
	Game.player.counters["stashes"] = int(Game.player.counters.get("stashes", 0)) + 1
	Events.poi_discovered.emit("Cache secrète", "Contenu mis à l'abri par un survivant")
	Audio.ui("poi_found")


## Zone de recherche signalée dans la zone courante (ou vide).
static func rumor_area(zone: Zone) -> Dictionary:
	if zone == null or not Game.player.rumors.has(zone.zone_id):
		return {}
	return PoiBuilder.stash_area(zone.zone_id)


## Lieu atteint : annoncé une fois par réinitialisation de la zone.
static func discover_poi(zone: Zone, poi: Dictionary) -> void:
	var found: Array = zone.state.get("found", [])
	if found.has(poi["key"]):
		return
	found.append(poi["key"])
	zone.state["found"] = found
	Game.add_xp(int(poi["xp"]), "Découverte")
	Game.player.counters["places"] = int(Game.player.counters.get("places", 0)) + 1
	Events.poi_discovered.emit(str(poi["name"]), "Lieu découvert")
	Audio.ui("poi_found")
