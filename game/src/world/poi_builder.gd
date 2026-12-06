class_name PoiBuilder
extends RefCounted
## Lieux à découvrir d'une zone d'expédition : camps abandonnés, carambolages,
## hélicoptère écrasé, cache secrète, plantes et filons rares.
##
## Appelé par ZoneBuilder une fois le terrain, les ressources, les conteneurs et
## le décor posés. Tout est tiré dans un générateur propre (dérivé de la graine de
## la zone) avec des clés propres (« p1 », « p2 »... et « stash ») : la position et
## la clé de tout ce qui existait avant ne changent pas, les sauvegardes restent
## valables. Chaque joueur reconstruit les mêmes lieux à partir de la même graine.
##
## Les lieux trouvés sont listés dans zone.pois ; EventDirector annonce leur
## découverte quand un joueur s'en approche.

const TYPES := {
	"camp": {"name": "Camp abandonné", "xp": 25, "radius": 9.0, "clear": 4.0},
	"wreck": {"name": "Carambolage", "xp": 20, "radius": 9.0, "clear": 4.5},
	"heli_crash": {"name": "Hélicoptère écrasé", "xp": 60, "radius": 13.0, "clear": 5.0},
}
const STASH_XP := 40
## Rayon de la zone de recherche indiquée par un carnet (la cache est dedans).
const SEARCH_RADIUS := 9.0
## Directions possibles de la cache : jamais au sud, où l'on arrive.
const STASH_SECTORS := [0, 1, 2, 3, 5, 6, 7]
const SECTOR_NAMES := ["au nord", "au nord-est", "à l'est", "au sud-est", "au sud", "au sud-ouest", "à l'ouest", "au nord-ouest"]

var zb: ZoneBuilder
var zone: Zone
var rng := RandomNumberGenerator.new()
## Gardiens des lieux, ajoutés aux apparitions d'ennemis de la zone.
var guards: Array = []
var _n := 0


func _init(builder: ZoneBuilder) -> void:
	zb = builder
	zone = builder.zone
	rng.seed = hash("poi_%s" % zone.zone_id) ^ zone.rng.seed


func build() -> void:
	# random_free_position tire dans zone.rng : on lui prête le générateur des lieux
	# le temps de les placer, pour ne pas décaler les tirages de ZoneBuilder.
	var saved := zone.rng
	zone.rng = rng
	for entry in zone.def.get("poi", []):
		if rng.randf() < float(entry.get("chance", 0.0)):
			_place(str(entry["id"]))
	if zone.def.has("stash"):
		_place_stash(str(zone.def["stash"]))
	for entry in zone.def.get("rare", []):
		for i in int(entry.get("count", 1)):
			_place_rare(str(entry["id"]))
	zone.rng = saved


func _key() -> String:
	_n += 1
	return "p%d" % _n


## Point du lieu dans le repère de la zone (décalage local tourné de rot).
static func _at(p: Vector3, rot: float, local: Vector3) -> Vector3:
	return p + Basis(Vector3.UP, rot) * local


func _place(kind: String) -> void:
	if not TYPES.has(kind):
		return
	var info: Dictionary = TYPES[kind]
	var clear := float(info["clear"])
	var p := zone.random_free_position(clear + 7.0, zone.spawn_point, 26.0, clear, 80)
	if p == Vector3.INF:
		return
	for other in zone.pois:
		if (other["pos"] as Vector3).distance_to(p) < 16.0:
			return
	var rot := rng.randf() * TAU
	match kind:
		"camp": _camp(p, rot)
		"wreck": _wreck(p, rot)
		"heli_crash": _heli(p, rot)
	zone.pois.append({"key": "poi_%s_%d" % [kind, zone.pois.size()], "kind": kind, "name": info["name"], "pos": p,
		"radius": float(info["radius"]), "xp": int(info["xp"])})


# --- Camp abandonné : tentes, feu éteint, caisse et sac, deux rôdeurs ---------------

func _camp(p: Vector3, rot: float) -> void:
	zb._stamp(Vector2(p.x, p.z), 4.5, 0, 0.75)
	_solid("campfire_cold", p, rot, 0.6, false)
	_solid("tent", _at(p, rot, Vector3(-2.4, 0, -1.8)), rot + 0.35, 1.3)
	if rng.randf() < 0.6:
		_solid("tent", _at(p, rot, Vector3(2.5, 0, -2.0)), rot - 0.4, 1.3)
	_decor("planks", _at(p, rot, Vector3(1.3, 0, 1.3)), rot + 1.2)
	_decor("branches", _at(p, rot, Vector3(-1.6, 0, 1.5)), rng.randf() * TAU)
	_decor("bag", _at(p, rot, Vector3(-0.6, 0, -1.4)), rng.randf() * TAU)
	if rng.randf() < 0.5:
		_solid("barrel", _at(p, rot, Vector3(3.3, 0, 1.0)), rng.randf() * TAU, 0.5)
	_box("crate", "camp_poi", _at(p, rot, Vector3(0.6, 0, -2.9)), rot + rng.randf_range(-0.3, 0.3))
	if rng.randf() < 0.45:
		_box("suitcase", "luggage", _at(p, rot, Vector3(-3.4, 0, 0.6)), rot + rng.randf_range(-1.0, 1.0))
	var guard := _guard_id(true)
	for i in (2 if rng.randf() < 0.7 else 1):
		_guard(guard, _at(p, rot, Vector3(-2.0 + i * 4.0, 0, 3.2)))
	zone.occupy(p, 3.0, false)


# --- Carambolage : voitures retournées, calcinées, bagages éparpillés ---------------

func _wreck(p: Vector3, rot: float) -> void:
	var dir := Basis(Vector3.UP, rot) * Vector3.FORWARD
	if str(zone.def.get("biome", "")) != "town":
		# Traces de pneus et terre retournée sur une vingtaine de mètres.
		var a := p - dir * 11.0
		var b := p + dir * 11.0
		zb._paint_path(Vector2(a.x, a.z), Vector2(b.x, b.z), 2.6, 0, 1.5)
	var c := LootContainer.new()
	c.setup("car", "car_trunk", _key(), zone, rng.randi_range(0, 3))
	c.position = _at(p, rot, Vector3(-2.2, 0, 0.4))
	c.rotation.y = rot + rng.randf_range(0.2, 0.5)
	zone.containers_root.add_child(c)
	zone.occupy_rect(c.position, Vector2(1.0, 2.2), c.rotation.y)
	_solid_rect("car_burnt", _at(p, rot, Vector3(2.3, 0, -2.6)), rot - rng.randf_range(0.4, 0.8), Vector2(1.0, 2.2))
	# Voiture sur le toit.
	var flip_pos := _at(p, rot, Vector3(1.8, 0, 3.6))
	var flip_rot := rot + rng.randf_range(1.2, 1.9)
	var flipped := zb._prop("car", flip_pos + Vector3(0, 1.24, 0), flip_rot, rng.randi_range(0, 3))
	flipped.rotation = Vector3(0, flip_rot, PI)
	zone.occupy_rect(flip_pos, Vector2(1.0, 2.2), flip_rot)
	_decor("tire_stack", _at(p, rot, Vector3(-0.2, 0, -3.4)), rng.randf() * TAU)
	for i in 3:
		_decor("trash" if i % 2 == 0 else "rubble", _at(p, rot, Vector3(rng.randf_range(-3.5, 3.5), 0, rng.randf_range(-4.5, 4.5))), rng.randf() * TAU)
	_box("suitcase", "luggage", _at(p, rot, Vector3(0.2, 0, 1.4)), rng.randf() * TAU)
	if rng.randf() < 0.6:
		_box("suitcase", "luggage", _at(p, rot, Vector3(-3.6, 0, 3.0)), rng.randf() * TAU)
	if rng.randf() < 0.5:
		_guard(_guard_id(false), _at(p, rot, Vector3(0, 0, -5.0)))


# --- Hélicoptère écrasé : fumée visible de loin, caisses militaires, gardiens ------

func _heli(p: Vector3, rot: float) -> void:
	zb._stamp(Vector2(p.x, p.z), 7.0, 0, 1.0)
	zb._stamp(Vector2(p.x, p.z), 3.5, 2, 0.7)
	var tail := _at(p, rot, Vector3(1.0, 0, 5.5))
	zb._stamp(Vector2(tail.x, tail.z), 3.0, 0, 0.8)
	zb._prop("heli_wreck", p, rot)
	zone.occupy_rect(p, Vector2(1.4, 2.4), rot)
	zone.occupy_rect(_at(p, rot, Vector3(0.6, 0, 4.4)), Vector2(0.5, 1.6), rot + 0.4)
	zone.occupy(_at(p, rot, Vector3(2.0, 0, 7.6)), 0.8, true)
	var smoke := Effects.make_smoke(Color(0.16, 0.15, 0.14), 18.0)
	smoke.position = _at(p, rot, Vector3(0.2, 2.2, 0.4))
	zone.props.add_child(smoke)
	var fire := Effects.make_fire(0.7)
	fire.position = _at(p, rot, Vector3(0.3, 2.1, 0.9))
	zone.props.add_child(fire)
	_box("military", "heli_crate", _at(p, rot, Vector3(-2.8, 0, -0.6)), rot + rng.randf_range(-0.6, 0.6))
	_box("military", "heli_crate", _at(p, rot, Vector3(3.0, 0, 1.8)), rot + rng.randf_range(-0.6, 0.6))
	var heavy := int(zone.def.get("difficulty", 1)) >= 3
	_guard("soldier_zombie", _at(p, rot, Vector3(-4.5, 0, 3.0)))
	_guard("soldier_zombie" if heavy else _guard_id(false), _at(p, rot, Vector3(4.5, 0, -2.5)))
	_guard(_guard_id(false), _at(p, rot, Vector3(0.0, 0, -5.5)))


# --- Cache secrète ---------------------------------------------------------------

## Zone de recherche de la cache d'une zone : centre et direction depuis le centre.
## Calculée à partir de la seule graine de la zone, pour que les carnets puissent
## l'indiquer sans construire la zone.
static func stash_area(zone_id: String) -> Dictionary:
	var zdef := Database.get_zone(zone_id)
	if not zdef.has("stash"):
		return {}
	var st := Game.zone_state(zone_id)
	var half := float(zdef.get("size", 100)) * 0.5
	var r := RandomNumberGenerator.new()
	r.seed = hash("stash_%s" % zone_id) ^ int(st.get("seed", 1))
	var sector: int = STASH_SECTORS[r.randi() % STASH_SECTORS.size()]
	var a := sector * PI / 4.0
	var dist := half * r.randf_range(0.48, 0.64)
	return {"center": Vector3(sin(a) * dist, 0, -cos(a) * dist), "sector": sector, "radius": SEARCH_RADIUS,
		"direction": SECTOR_NAMES[sector]}


func _place_stash(table: String) -> void:
	var area := stash_area(zone.zone_id)
	if area.is_empty():
		return
	var center: Vector3 = area["center"]
	for attempt in 80:
		var reach := SEARCH_RADIUS if attempt < 50 else SEARCH_RADIUS * 1.7
		var a := rng.randf() * TAU
		var d := sqrt(rng.randf()) * reach
		var p := center + Vector3(cos(a) * d, 0, sin(a) * d)
		if not zone.in_bounds(p, 4.0) or zone.is_occupied(p, 1.0) or not zone.is_walkable(p):
			continue
		var c := LootContainer.new()
		c.setup("stash", table, "stash", zone)
		c.position = p
		c.rotation.y = rng.randf() * TAU
		zone.containers_root.add_child(c)
		zone.occupy(p, 1.0, false)
		zone.set_meta("stash_pos", p)
		return


# --- Plantes et filons rares --------------------------------------------------------

func _place_rare(id: String) -> void:
	var rdef := Database.get_resource_def(id)
	if rdef.is_empty():
		return
	var solid := str(rdef.get("tool", "")) != ""
	var p := zone.random_free_position(6.0, zone.spawn_point, 10.0, 1.4 if solid else 0.6, 40)
	if p == Vector3.INF:
		return
	var h := Harvestable.new()
	h.setup(id, _key(), zone, 0)
	h.position = p
	h.rotation.y = rng.randf() * TAU
	zone.resources_root.add_child(h)
	zone.occupy(p, float(rdef.get("radius", 0.4)) + 0.4, solid)


# --- Briques -------------------------------------------------------------------------

## Conteneur à clé propre aux lieux.
func _box(model: String, table: String, pos: Vector3, rot: float) -> LootContainer:
	var c := LootContainer.new()
	c.setup(model, table, _key(), zone)
	c.position = pos
	c.rotation.y = rot
	zone.containers_root.add_child(c)
	zone.occupy(pos, 0.8, model != "suitcase")
	return c


func _solid(model: String, pos: Vector3, rot: float, radius: float, collide: bool = true) -> void:
	zb._prop(model, pos, rot, 0, collide)
	zone.occupy(pos, radius, collide)


func _solid_rect(model: String, pos: Vector3, rot: float, extents: Vector2) -> void:
	zb._prop(model, pos, rot)
	zone.occupy_rect(pos, extents, rot)


func _decor(model: String, pos: Vector3, rot: float) -> void:
	zb._prop(model, pos, rot, 0, false)


func _guard(id: String, pos: Vector3) -> void:
	if id == "" or not Database.enemies.has(id) or not zone.is_walkable(pos):
		return
	guards.append({"id": id, "pos": pos, "key": _key(), "night": false})


## Occupants typiques de la zone : pillards s'il y en a (camps), sinon l'ennemi le plus courant.
func _guard_id(camp: bool) -> String:
	var best := ""
	var best_n := -1
	for e in zone.def.get("enemies", []):
		var id := str(e["id"])
		if camp and id == "bandit":
			return id
		if id == "wolf":
			continue
		if int(e.get("count", 0)) > best_n:
			best_n = int(e.get("count", 0))
			best = id
	return best
