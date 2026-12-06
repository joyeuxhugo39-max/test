class_name EventDirector
extends Node
## Vie de la zone pendant une expédition :
##   - annonce les lieux (PoiBuilder) quand le joueur local s'en approche ;
##   - chez l'hôte, déclenche les événements du monde décrits dans zones.json
##     (« events » : chance par heure de jeu) : largage de ravitaillement et horde
##     errante. Les invités les reçoivent par NetSync.world_event ;
##   - fournit les repères affichés au bord de l'écran (WorldMarkers).
##
## Largage : un avion passe, une caisse descend sous parachute (14 s) puis se pose
## dans un panache de fumée rouge ; le bruit attire les infectés. La caisse reste
## dans l'état de la zone (« drops ») jusqu'à sa réinitialisation.
## Horde : 4 à 9 infectés surgissent d'un bord de la zone et marchent sur les joueurs.

const FALL_TIME := 14.0
const FALL_HEIGHT := 55.0
const GRACE := 75.0            ## secondes sans événement après l'arrivée dans une zone
const COOLDOWN_HOURS := 3
const MAX_DROPS := 3
const SMOKE_MINUTES := 240.0   ## durée du fumigène (minutes de jeu)
const HORDE_STEER := 6.0
const HORDE_TIME := 150.0
const HORDE_IDS := ["walker", "runner", "soldier_zombie", "bloater"]

var world: GameWorld
var _poi_t := 0.0
var _since_enter := 0.0
var _hour_t := 0.0
var _cooldown := 0
var _horde: Array = []
var _horde_t := 0.0
var _steer_t := 0.0
var _horde_marker_t := 0.0
var _serial := 0
var _horde_pos := Vector3.ZERO
## Caisses en cours de descente : clé -> point de chute.
var _falling: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	Events.zone_entered.connect(func(_id: String) -> void: _on_zone_entered())


func _on_zone_entered() -> void:
	_falling.clear()
	_since_enter = 0.0
	_hour_t = 0.0
	_horde.clear()
	_horde_marker_t = 0.0


func _process(delta: float) -> void:
	if world == null or world.zone == null or world.player == null or world.is_transitioning():
		return
	_poi_t -= delta
	if _poi_t <= 0.0:
		_poi_t = 0.5
		_check_pois()
	_horde_marker_t = maxf(0.0, _horde_marker_t - delta)
	if not Net.is_guest():
		_steer_horde(delta)
		_schedule(delta)


# --- Lieux et caches ------------------------------------------------------------------------

func _check_pois() -> void:
	var zone := world.zone
	if world.player.is_dead():
		return
	var pos := world.player.global_position
	var found: Array = zone.state.get("found", [])
	for poi in zone.pois:
		if not found.has(poi["key"]) and pos.distance_to(poi["pos"]) <= float(poi["radius"]):
			Exploration.discover_poi(zone, poi)
	# Cache signalée, mais déjà vidée (par un autre joueur, ou avant la lecture).
	if Game.player.rumors.has(zone.zone_id) and Exploration.stash_looted(zone.zone_id):
		Game.player.rumors.erase(zone.zone_id)
		Events.notify.emit("La cache signalée a déjà été vidée.", "warn")
	elif Game.player.rumors.has(zone.zone_id):
		for c in zone.containers_root.get_children():
			if c is LootContainer and c.key == "stash" and c.searched:
				Game.player.rumors.erase(zone.zone_id)
				Events.notify.emit("La cache signalée a déjà été vidée.", "warn")


# --- Programmation (hôte) ---------------------------------------------------------------------

func _schedule(delta: float) -> void:
	var zone := world.zone
	var events: Dictionary = zone.def.get("events", {})
	if events.is_empty() or world.players().is_empty():
		return
	_since_enter += delta
	if _since_enter < GRACE:
		return
	_hour_t += delta * Game.MINUTES_PER_SECOND
	if _hour_t < 60.0:
		return
	_hour_t -= 60.0
	if _cooldown > 0:
		_cooldown -= 1
		return
	if Game.rng.randf() < float(events.get("airdrop", 0.0)):
		trigger("airdrop")
	elif Game.day() >= 2 and Game.rng.randf() < float(events.get("horde", 0.0)):
		trigger("horde")


## Déclenche un événement tout de suite (hôte ou partie solo). Renvoie false s'il
## n'a pas pu avoir lieu (pas de place, zone sans ennemis...).
func trigger(kind: String) -> bool:
	if Net.is_guest() or world == null or world.zone == null:
		return false
	match kind:
		"airdrop":
			var pos := _drop_position()
			if pos == Vector3.INF:
				return false
			_serial += 1
			var key := "ev_drop_%d_%d" % [int(Game.world_minutes), _serial]
			var drops: Array = world.zone.state.get("drops", [])
			drops.append({"key": key, "pos": [pos.x, 0.0, pos.z], "t": Game.world_minutes + FALL_TIME * Game.MINUTES_PER_SECOND})
			while drops.size() > MAX_DROPS:
				drops.pop_front()
			world.zone.state["drops"] = drops
			start_airdrop(key, pos)
			Net.sync.world_event_send("airdrop", {"key": key, "pos": pos})
		"horde":
			var spawned := _spawn_horde()
			if spawned.is_empty():
				return false
			var center := _centroid(spawned)
			announce_horde(center)
			Net.sync.world_event_send("horde", {"pos": center})
		_:
			return false
	_cooldown = COOLDOWN_HOURS
	return true


## Reçu d'un hôte (invité) ou lancé localement.
func on_remote_event(kind: String, data: Dictionary) -> void:
	match kind:
		"airdrop": start_airdrop(str(data.get("key", "")), data.get("pos", Vector3.ZERO))
		"horde": announce_horde(data.get("pos", Vector3.ZERO))


# --- Largage ----------------------------------------------------------------------------------

## Point de chute : à 25-45 m d'un joueur, sur une case libre.
func _drop_position() -> Vector3:
	var zone := world.zone
	var ps := world.players()
	if ps.is_empty():
		return Vector3.INF
	var around: Vector3 = (ps[Game.rng.randi() % ps.size()] as Node3D).global_position
	for attempt in 40:
		var a := Game.rng.randf() * TAU
		var d := Game.rng.randf_range(25.0, 45.0)
		var p := around + Vector3(cos(a) * d, 0, sin(a) * d)
		if zone.in_bounds(p, 6.0) and not zone.is_occupied(p, 1.5) and zone.is_walkable(p):
			return Vector3(p.x, 0, p.z)
	return Vector3.INF


func start_airdrop(key: String, pos: Vector3) -> void:
	var zone := world.zone
	Audio.play("plane_flyby", -5.0, 0.03)
	Events.world_event.emit("airdrop", "Un avion largue une caisse de ravitaillement %s !" % _bearing(pos), pos)
	var fall := Node3D.new()
	fall.name = "AirdropFall"
	var chute := ModelFactory.instantiate("parachute", 0)
	fall.add_child(chute)
	var box := ModelFactory.instantiate("airdrop", 0)
	fall.add_child(box)
	zone.effects_root.add_child(fall)
	fall.position = pos + Vector3(0, FALL_HEIGHT, 0)
	_falling[key] = pos
	# Cercle de chute au sol, qui se resserre à mesure que la caisse descend.
	var ring := MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	for i in 41:
		var a := TAU * i / 40.0
		im.surface_add_vertex(Vector3(cos(a) * 4.0, 0.08, sin(a) * 4.0))
	im.surface_end()
	ring.mesh = im
	ring.material_override = Materials.unshaded(Color(0.95, 0.35, 0.2, 0.85))
	ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	ring.position = pos
	zone.effects_root.add_child(ring)
	ring.create_tween().tween_property(ring, "scale", Vector3(0.3, 1, 0.3), FALL_TIME)
	var tw := fall.create_tween()
	tw.tween_property(fall, "position:y", 0.0, FALL_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_method(func(t: float) -> void:
		fall.rotation = Vector3(sin(t * 1.7) * 0.06, t * 0.25, cos(t * 1.3) * 0.06), 0.0, FALL_TIME, FALL_TIME)
	tw.tween_callback(func() -> void:
		fall.queue_free()
		ring.queue_free()
		_falling.erase(key)
		_land(key, pos))


func _land(key: String, pos: Vector3) -> void:
	var zone := world.zone
	if zone == null or not is_instance_valid(zone):
		return
	place_drop(zone, key, pos, true)
	Audio.play_3d("crate_land", pos, 2.0, 0.05)
	Effects.burst(zone.effects_root, pos + Vector3.UP * 0.3, "dust", 24)
	if world.player.global_position.distance_to(pos) < 18.0:
		Events.camera_shake.emit(0.2)
	if not Net.is_guest():
		Events.noise_emitted.emit(pos, 40.0, null)


## Caisse posée (à l'atterrissage ou à la reconstruction de la zone) : conteneur,
## parachute affalé et fumigène rouge tant qu'elle n'a pas été fouillée.
static func place_drop(zone: Zone, key: String, pos: Vector3, fresh: bool, age_minutes: float = 0.0) -> LootContainer:
	for c in zone.containers_root.get_children():
		if c is LootContainer and c.key == key:
			return c
	var c := LootContainer.new()
	c.setup("airdrop", "airdrop", key, zone)
	c.position = pos
	c.rotation.y = float(hash(key) % 628) / 100.0
	zone.containers_root.add_child(c)
	var chute := ModelFactory.instantiate("parachute", 1)
	chute.position = pos
	chute.rotation.y = c.rotation.y + 0.6
	zone.props.add_child(chute)
	zone.occupy(pos, 0.9, true)
	if not c.searched and (fresh or age_minutes < SMOKE_MINUTES):
		var smoke := Effects.make_smoke(Color(0.72, 0.2, 0.14), 11.0)
		smoke.name = "Flare"
		smoke.position = Vector3(0.75, 0.25, 0.75)
		c.add_child(smoke)
	return c


## Repères de la zone : caisses larguées encore pleines.
func _drop_markers(out: Array) -> void:
	for d in world.zone.state.get("drops", []):
		var c := _container(str(d["key"]))
		if c and not c.searched:
			out.append({"pos": c.global_position, "label": "Ravitaillement", "kind": "drop"})
		elif c and c.searched and c.has_node("Flare"):
			c.get_node("Flare").queue_free()


func _container(key: String) -> LootContainer:
	for c in world.zone.containers_root.get_children():
		if c is LootContainer and c.key == key:
			return c
	return null


# --- Horde -----------------------------------------------------------------------------------

func _spawn_horde() -> Array:
	var zone := world.zone
	var ids: Array = []
	var weights: Array = []
	for e in zone.def.get("enemies", []):
		if str(e["id"]) in HORDE_IDS:
			ids.append(str(e["id"]))
			weights.append(float(e.get("count", 1)) + float(e.get("night", 0)))
	if ids.is_empty():
		return []
	var ps := world.players()
	if ps.is_empty():
		return []
	# Hors de vue mais à portée de marche : 40 à 60 m d'un survivant, à plus de 35 m
	# de tous les autres. À défaut (zone étroite), depuis le bord de la zone.
	var origin := Vector3.INF
	for attempt in 40:
		var a := Game.rng.randf() * TAU
		var p: Vector3
		if attempt < 30:
			var around: Vector3 = (ps[Game.rng.randi() % ps.size()] as Node3D).global_position
			p = around + Vector3(cos(a), 0, sin(a)) * Game.rng.randf_range(40.0, 60.0)
		else:
			p = Vector3(cos(a), 0, sin(a)) * (zone.half - 7.0)
		var far := zone.in_bounds(p, 6.0)
		for pl in ps:
			if (pl as Node3D).global_position.distance_to(p) < 35.0:
				far = false
		if far and zone.is_walkable(p):
			origin = Vector3(p.x, 0, p.z)
			break
	if origin == Vector3.INF:
		return []
	var count := 3 + int(zone.def.get("difficulty", 1)) + Game.rng.randi_range(0, 2)
	_serial += 1
	var spawned: Array = []
	for i in count:
		var pick := Game.rng.randf() * float(weights.reduce(func(s: float, w: float) -> float: return s + w, 0.0))
		var id: String = ids[0]
		for k in ids.size():
			pick -= float(weights[k])
			if pick <= 0.0:
				id = ids[k]
				break
		var p := origin + Vector3(Game.rng.randf_range(-4, 4), 0, Game.rng.randf_range(-4, 4))
		if not zone.is_walkable(p):
			p = origin
		var e: Node = world._spawn_enemy({"id": id, "key": "ev_h%d_%d" % [_serial, i], "pos": p, "night": false})
		if e is Enemy:
			(e as Enemy).horde = true
		spawned.append(e)
	_horde = spawned
	_horde_t = HORDE_TIME
	_steer_t = 0.0
	return spawned


func announce_horde(pos: Vector3) -> void:
	_horde_marker_t = 25.0
	_horde_pos = pos
	Audio.play_ambient_3d("horde_far", world.player.global_position + (pos - world.player.global_position).normalized() * 30.0, 2.0)
	Events.world_event.emit("horde", "Une horde approche %s !" % _bearing(pos, false), pos)



## La horde marche sur le joueur le plus proche ; chacun la charge dès qu'il le voit.
func _steer_horde(delta: float) -> void:
	if _horde.is_empty():
		return
	_horde_t -= delta
	_steer_t -= delta
	if _horde_t <= 0.0:
		for e in _horde:
			if is_instance_valid(e) and e is Enemy:
				(e as Enemy).horde = false
		_horde.clear()
		return
	if _steer_t > 0.0:
		return
	_steer_t = HORDE_STEER
	var ps := world.players()
	var alive: Array = []
	for e in _horde:
		if not is_instance_valid(e) or not e.is_alive():
			continue
		alive.append(e)
		var best: Node3D = null
		for pl in ps:
			if best == null or (pl as Node3D).global_position.distance_to(e.global_position) < best.global_position.distance_to(e.global_position):
				best = pl
		if best and not e.is_alerted():
			e._investigate(best.global_position + Vector3(randf_range(-3, 3), 0, randf_range(-3, 3)), true)
	_horde = alive
	if not alive.is_empty():
		_horde_pos = _centroid(alive)


func _centroid(nodes: Array) -> Vector3:
	var c := Vector3.ZERO
	var n := 0
	for e in nodes:
		if is_instance_valid(e):
			c += (e as Node3D).global_position
			n += 1
	return c / maxf(n, 1)


# --- Repères ---------------------------------------------------------------------------------

## Repères à afficher : [{pos, label, kind, radius?}].
func markers() -> Array:
	var out: Array = []
	if world == null or world.zone == null:
		return out
	var area := Exploration.rumor_area(world.zone)
	if not area.is_empty():
		out.append({"pos": area["center"], "label": "Cache signalée", "kind": "stash", "radius": area["radius"]})
	_drop_markers(out)
	for k in _falling:
		out.append({"pos": _falling[k], "label": "Largage", "kind": "drop"})
	if _horde_marker_t > 0.0:
		out.append({"pos": _horde_pos, "label": "Horde", "kind": "horde"})
	return out


## « au nord-est (40 m) » par rapport au joueur local.
func _bearing(pos: Vector3, with_distance: bool = true) -> String:
	var from := world.player.global_position
	var v := pos - from
	var a := fposmod(atan2(v.x, -v.z), TAU)
	var sector := int(round(a / (PI / 4.0))) % 8
	var text: String = PoiBuilder.SECTOR_NAMES[sector]
	if with_distance:
		text += " (%d m)" % int(round(Vector2(v.x, v.z).length()))
	return text
