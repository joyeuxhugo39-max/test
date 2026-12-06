extends Node
## État de la partie en cours : joueur, temps, zones, file de fabrication.
##
## C'est la « source de vérité » sauvegardée par SaveSystem. Les scènes du
## monde (GameWorld, Zone, Player) lisent et écrivent leur état ici.

signal crafting_changed
signal session_started

const MINUTES_PER_SECOND := 1.0   ## 1 s réelle = 1 min de jeu (une journée = 24 min)
const START_HOUR := 8.0
const HOME_ZONE := "refuge"
const DEATH_BAG_LIFETIME := 2880.0   ## minutes de jeu (2 jours)

var active := false
var player: PlayerData = PlayerData.new()
var mode := "survival"   ## "survival" ou "hardcore"
var slot := 1
var world_seed := 0
var world_minutes := 0.0
var play_time := 0.0
var current_zone := HOME_ZONE
## Position du joueur dans la zone courante (null : point d'entrée de la zone).
var player_position: Variant = null
## Point de réapparition (lit) : {"zone": id, "pos": [x, y, z]} ou vide.
var respawn_point: Dictionary = {}
var zone_states: Dictionary = {}
var crafting_queue: Array = []
var rng := RandomNumberGenerator.new()
## Référence vers la scène de jeu active (GameWorld), enregistrée par elle-même.
var world: Node = null
var _last_day := 1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


func _process(delta: float) -> void:
	if not active or world == null:
		return
	play_time += delta
	advance_time(delta * MINUTES_PER_SECOND)
	_process_crafting(delta)


# --- Nouvelle partie --------------------------------------------------------

func new_game(save_slot: int, game_mode: String, player_name: String = "Survivant") -> void:
	slot = save_slot
	mode = game_mode
	player = PlayerData.new()
	player.name = player_name
	world_seed = randi()
	rng.seed = world_seed
	world_minutes = 0.0
	play_time = 0.0
	current_zone = HOME_ZONE
	player_position = null
	respawn_point = {}
	zone_states = {}
	crafting_queue = []
	_last_day = 1
	_give_starting_kit(player)
	discover_zone(HOME_ZONE)
	active = true
	session_started.emit()


## Équipement de départ : quelques provisions, rien de plus.
static func _give_starting_kit(p: PlayerData) -> void:
	p.inventory.add_item("dirty_water", 1)
	p.inventory.add_item("berries", 4)
	p.inventory.add_item("bandage", 1)
	p.equipment.set_slot(PlayerData.EQUIP_SLOTS.find("legs"), ItemStack.create("jeans"))
	p.apply_skill_modifiers()


# --- Coopération (invité) ------------------------------------------------------------

## Invité accepté par un hôte : son survivant coop (sauvegardé sur sa machine)
## entre dans le monde de l'hôte, dont la zone courante est fournie par payload.
func start_guest(payload: Dictionary, player_name: String) -> void:
	slot = -1
	mode = "survival"
	player = PlayerData.new()
	var saved := SaveSystem.load_coop_character()
	if saved.get("player", {}) is Dictionary and not (saved.get("player", {}) as Dictionary).is_empty():
		player.load_dict(saved["player"])
	else:
		_give_starting_kit(player)
	player.name = player_name
	if player.stats.health <= 0.0:
		player.stats.health = player.stats.max_health * 0.6
	world_seed = 0
	rng.seed = randi()
	play_time = float(saved.get("play_time", 0.0))
	respawn_point = {}
	zone_states = {}
	crafting_queue = []
	apply_guest_zone(payload)
	active = true
	session_started.emit()


## Invité : adopte la zone (et l'heure) envoyées par l'hôte.
func apply_guest_zone(payload: Dictionary) -> void:
	current_zone = str(payload.get("zone", HOME_ZONE))
	zone_states = {current_zone: payload.get("state", {})}
	world_minutes = float(payload.get("minutes", world_minutes))
	_last_day = day()
	discover_zone(current_zone)
	respawn_point = {}
	var hp: Array = payload.get("host_pos", [0.0, 0.0])
	var a := randf() * TAU
	player_position = Vector3(float(hp[0]) + cos(a) * 1.6, 0.0, float(hp[1]) + sin(a) * 1.6)


## Invité emmené par l'hôte dans une autre zone : il paie la marche comme lui.
func apply_travel_fatigue(zone_id: String) -> void:
	var cost := travel_cost(zone_id)
	var st := player.stats
	st.hunger = maxf(0.0, st.hunger - cost["hunger"])
	st.thirst = maxf(0.0, st.thirst - cost["thirst"])
	st.energy = maxf(0.0, st.energy - cost["energy"])


func end_session() -> void:
	active = false
	world = null
	crafting_queue.clear()


# --- Temps --------------------------------------------------------------------

func total_minutes() -> float:
	return START_HOUR * 60.0 + world_minutes


func day() -> int:
	return int(total_minutes() / 1440.0) + 1


func hour() -> float:
	return fmod(total_minutes(), 1440.0) / 60.0


func time_string() -> String:
	var h := hour()
	return "Jour %d — %02d:%02d" % [day(), int(h), int(fmod(h * 60.0, 60.0))]


func is_night() -> bool:
	var h := hour()
	return h < 5.5 or h >= 20.5


## Luminosité du jour : 0 la nuit, 1 en plein jour.
func daylight() -> float:
	var h := hour()
	if h < 5.0 or h > 21.5:
		return 0.0
	if h < 7.5:
		return smoothstep(5.0, 7.5, h)
	if h > 19.0:
		return 1.0 - smoothstep(19.0, 21.5, h)
	return 1.0


func advance_time(minutes: float) -> void:
	world_minutes += minutes
	var d := day()
	if d != _last_day:
		_last_day = d
		Events.new_day.emit(d)


# --- Expérience ---------------------------------------------------------------

func add_xp(amount: int, reason: String = "") -> void:
	if amount <= 0:
		return
	var bonus := 1.0 + player.progression.bonus("xp_gain")
	amount = int(round(amount * bonus))
	var levels := player.progression.add_xp(amount)
	Events.xp_gained.emit(amount, reason)
	if levels > 0:
		player.stats.heal(25.0)
		Events.level_up.emit(player.progression.level)
		Audio.play("level_up", -2.0, 0.0)


# --- Zones --------------------------------------------------------------------

func zone_state(zone_id: String) -> Dictionary:
	if not zone_states.has(zone_id):
		zone_states[zone_id] = {
			"seed": hash(str(world_seed) + zone_id) & 0x7fffffff,
			"harvested": {}, "containers": {}, "killed": {}, "bags": [],
			"structures": [], "visited": false, "reset_at": -1.0,
		}
	return zone_states[zone_id]


func is_zone_discovered(zone_id: String) -> bool:
	return zone_states.has(zone_id) and zone_states[zone_id].get("discovered", false)


func discover_zone(zone_id: String) -> void:
	var st := zone_state(zone_id)
	if not st.get("discovered", false):
		st["discovered"] = true
		Events.zone_discovered.emit(zone_id)


## Réinitialise une zone d'expédition dont le délai est écoulé (ressources,
## conteneurs, ennemis). Les sacs récents et les constructions sont conservés.
func refresh_zone_if_needed(zone_id: String) -> void:
	if Net.is_guest():
		return   # l'état des zones est celui de l'hôte
	var st := zone_state(zone_id)
	var zdef := Database.get_zone(zone_id)
	var reset_hours := float(zdef.get("reset_hours", 0))
	if reset_hours <= 0.0:
		return
	if st["reset_at"] >= 0.0 and world_minutes >= st["reset_at"]:
		st["harvested"] = {}
		st["containers"] = {}
		st["killed"] = {}
		st["drops"] = []
		st["found"] = []
		st["seed"] = (int(st["seed"]) * 1103515245 + 12345) & 0x7fffffff
		st["reset_at"] = -1.0
	if st["reset_at"] < 0.0:
		st["reset_at"] = world_minutes + reset_hours * 60.0
	var kept: Array = []
	for bag in st["bags"]:
		if world_minutes - float(bag.get("time", 0.0)) < DEATH_BAG_LIFETIME:
			kept.append(bag)
	st["bags"] = kept


## Conditions d'accès à une zone ("" si accessible).
func zone_block_reason(zone_id: String) -> String:
	var z := Database.get_zone(zone_id)
	if player.progression.level < int(z.get("level", 1)):
		return "Niveau %d requis" % int(z.get("level", 1))
	for req in z.get("requires", []):
		var has_it := player.inventory.count_item(str(req)) > 0
		for s in player.equipment.slots:
			if s != null and s.id == str(req):
				has_it = true
		if not has_it:
			return "Requis : %s" % Database.item_name(str(req))
	return ""


## Coût d'un voyage entre la zone courante et `zone_id`.
func travel_cost(zone_id: String) -> Dictionary:
	var from := Database.get_zone(current_zone)
	var to := Database.get_zone(zone_id)
	var a: Array = from.get("map_pos", [0.5, 0.5])
	var b: Array = to.get("map_pos", [0.5, 0.5])
	var dist := Vector2(float(a[0]), float(a[1])).distance_to(Vector2(float(b[0]), float(b[1])))
	var minutes := roundf(30.0 + dist * 240.0)
	return {
		"minutes": minutes,
		"hunger": snappedf(minutes * 0.045, 1.0),
		"thirst": snappedf(minutes * 0.06, 1.0),
		"energy": snappedf(minutes * 0.04, 1.0),
	}


## Applique le voyage. La scène de jeu recharge ensuite la zone.
func travel_to(zone_id: String) -> bool:
	if zone_id == current_zone or zone_block_reason(zone_id) != "":
		return false
	if world and world.has_method("store_state"):
		world.store_state()
	var cost := travel_cost(zone_id)
	advance_time(cost["minutes"])
	var st := player.stats
	st.hunger = maxf(0.0, st.hunger - cost["hunger"])
	st.thirst = maxf(0.0, st.thirst - cost["thirst"])
	st.energy = maxf(0.0, st.energy - cost["energy"])
	current_zone = zone_id
	player_position = null
	var first_visit := not is_zone_discovered(zone_id)
	discover_zone(zone_id)
	if first_visit:
		add_xp(int(Database.get_zone(zone_id).get("discover_xp", 40)), "Nouvelle zone")
	return true


# --- Mort ---------------------------------------------------------------------

## Le joueur est mort : en mode Survie, son inventaire reste sur place dans un sac.
func handle_player_death(death_position: Vector3) -> void:
	player.counters["deaths"] = int(player.counters.get("deaths", 0)) + 1
	crafting_queue.clear()
	if mode == "hardcore":
		return
	var items := player.inventory.to_array().filter(func(e: Dictionary) -> bool: return not e.is_empty())
	if not items.is_empty():
		if world and world.zone and world.zone.zone_id == current_zone:
			# Zone chargée : le sac est posé tout de suite (l'état de la zone sera
			# ensuite recopié depuis les sacs présents).
			world.spawn_bag(death_position, items, true)
		else:
			zone_state(current_zone)["bags"].append({
				"pos": [death_position.x, 0.0, death_position.z],
				"items": items,
				"time": world_minutes,
				"death": true,
			})
	player.inventory.clear()
	player.active_slot = -1


## Réapparition après la mort (mode Survie) : au lit ou au refuge.
## En multijoueur, on réapparaît dans la zone où se trouve le groupe.
func respawn_player() -> void:
	var st := player.stats
	st.effects.clear()
	st.health = st.max_health * 0.6
	st.hunger = maxf(st.hunger, 45.0)
	st.thirst = maxf(st.thirst, 45.0)
	st.energy = maxf(st.energy, 60.0)
	st.stamina = st.max_stamina()
	if Net.is_active():
		if not respawn_point.is_empty() and str(respawn_point["zone"]) == current_zone:
			var rp: Array = respawn_point["pos"]
			player_position = Vector3(float(rp[0]), 0.0, float(rp[2]))
		else:
			player_position = null
		Events.player_respawned.emit()
		return
	advance_time(120.0)
	if not respawn_point.is_empty():
		current_zone = str(respawn_point["zone"])
		var p: Array = respawn_point["pos"]
		player_position = Vector3(float(p[0]), 0.0, float(p[2]))
	else:
		current_zone = HOME_ZONE
		player_position = null
	Events.player_respawned.emit()


# --- Fabrication ------------------------------------------------------------

## Raison pour laquelle une recette ne peut pas être lancée ("" si possible).
## stations : liste des identifiants de stations à proximité du joueur.
func craft_block_reason(recipe_id: String, stations: Array) -> String:
	var r := Database.get_recipe(recipe_id)
	if r.is_empty():
		return "Recette inconnue"
	if player.progression.level < int(r.get("level", 1)):
		return "Niveau %d requis" % int(r.get("level", 1))
	if r.get("blueprint", false) and not player.known_blueprints.has(recipe_id):
		return "Plan inconnu"
	var station := str(r.get("station", ""))
	if station != "" and not stations.has(station):
		return "Nécessite : %s" % str(Database.get_structure(station).get("name", station))
	if not player.inventory.has_all(r.get("ingredients", [])):
		return "Ressources insuffisantes"
	if crafting_queue.size() >= 8:
		return "File de fabrication pleine"
	return ""


func queue_craft(recipe_id: String, stations: Array) -> bool:
	if craft_block_reason(recipe_id, stations) != "":
		return false
	var r := Database.get_recipe(recipe_id)
	player.inventory.remove_all(r.get("ingredients", []))
	var speed := 1.0 + player.progression.bonus("craft_speed")
	var t := float(r.get("time", 2.0)) / speed
	crafting_queue.append({"recipe": recipe_id, "time": t, "left": t})
	crafting_changed.emit()
	return true


func cancel_craft(index: int) -> void:
	if index < 0 or index >= crafting_queue.size():
		return
	var job: Dictionary = crafting_queue[index]
	crafting_queue.remove_at(index)
	var r := Database.get_recipe(job["recipe"])
	for ing in r.get("ingredients", []):
		_give_or_drop(str(ing["id"]), int(ing["count"]))
	crafting_changed.emit()


func _process_crafting(delta: float) -> void:
	if crafting_queue.is_empty():
		return
	var job: Dictionary = crafting_queue[0]
	job["left"] = float(job["left"]) - delta
	if job["left"] <= 0.0:
		crafting_queue.remove_at(0)
		complete_craft(job["recipe"])
		crafting_changed.emit()


func complete_craft(recipe_id: String) -> void:
	var r := Database.get_recipe(recipe_id)
	var result := str(r["result"])
	var amount := int(r.get("count", 1))
	_give_or_drop(result, amount)
	player.counters["crafted"] = int(player.counters.get("crafted", 0)) + 1
	Events.item_crafted.emit(result, amount)
	add_xp(int(r.get("xp", 5)), "Fabrication")
	Audio.play("craft_done", -3.0)


## Donne des objets au joueur ; ce qui ne rentre pas tombe au sol dans un sac.
func _give_or_drop(item_id: String, amount: int) -> void:
	var leftover := player.give(item_id, amount)
	if leftover > 0:
		drop_items_near_player([ItemStack.create(item_id, leftover)])
		Events.notify.emit("Inventaire plein : %s déposé au sol" % Database.item_name(item_id), "warn")


func drop_items_near_player(stacks: Array) -> void:
	if world and world.has_method("drop_bag_at_player"):
		world.drop_bag_at_player(stacks)


# --- Sérialisation ------------------------------------------------------------

func to_dict() -> Dictionary:
	if world and world.has_method("store_state"):
		world.store_state()
	var pos: Variant = null
	if player_position is Vector3:
		pos = [player_position.x, player_position.y, player_position.z]
	return {
		"mode": mode,
		"seed": world_seed,
		"minutes": world_minutes,
		"play_time": play_time,
		"zone": current_zone,
		"position": pos,
		"respawn": respawn_point,
		"player": player.to_dict(),
		"zones": zone_states,
		"crafting": crafting_queue,
	}


func load_dict(d: Dictionary, save_slot: int) -> void:
	slot = save_slot
	mode = str(d.get("mode", "survival"))
	world_seed = int(d.get("seed", 0))
	rng.seed = world_seed + int(d.get("minutes", 0.0))
	world_minutes = float(d.get("minutes", 0.0))
	play_time = float(d.get("play_time", 0.0))
	current_zone = str(d.get("zone", HOME_ZONE))
	if not Database.zones.has(current_zone):
		current_zone = HOME_ZONE
	var p: Variant = d.get("position", null)
	player_position = Vector3(float(p[0]), float(p[1]), float(p[2])) if p is Array and p.size() == 3 else null
	respawn_point = d.get("respawn", {})
	player = PlayerData.new()
	player.load_dict(d.get("player", {}))
	zone_states = d.get("zones", {})
	crafting_queue = d.get("crafting", [])
	_last_day = day()
	active = true
	session_started.emit()
