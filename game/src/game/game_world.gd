class_name GameWorld
extends Node3D
## Scène de jeu : assemble la zone courante, le joueur, la caméra, la lumière,
## l'interface et les effets d'écran. Gère les voyages entre zones, la mort et
## la réapparition, ainsi que l'apparition des ennemis.
##
## Le joueur, la caméra et l'interface persistent ; seule la zone (Zone) est
## reconstruite à chaque voyage.
## En multijoueur, l'hôte décide des voyages et fait apparaître les ennemis ;
## les invités suivent (voir NetSync).

var zone: Zone
var player: Player
var camera_rig: CameraRig
var day_night: DayNight
var ambience: AmbienceDirector
var events: EventDirector
var screen_fx: ColorRect
var ui: GameUI
var build_controller: BuildController
var _fx_layer: CanvasLayer
var _damage_flash := 0.0
var _transitioning := false
var _spawn_check := 0.0
var _respawn_enemy_timer := 0.0
var _fade_tween: Tween
var _players_cache: Array = []
var _players_key := Vector2i(-1, -1)
## Particules d'ambiance de la zone (poussière, cendre, spores...), qui suivent le joueur.
var _motes: CPUParticles3D


func _ready() -> void:
	Game.world = self
	day_night = DayNight.new()
	day_night.name = "DayNight"
	add_child(day_night)
	ambience = AmbienceDirector.new()
	ambience.name = "Ambience"
	add_child(ambience)
	events = EventDirector.new()
	events.name = "Events"
	events.world = self
	add_child(events)
	camera_rig = CameraRig.new()
	camera_rig.name = "CameraRig"
	add_child(camera_rig)
	player = Player.new()
	player.name = "Player"
	player.camera_rig = camera_rig
	add_child(player)
	camera_rig.target = player

	_fx_layer = CanvasLayer.new()
	_fx_layer.layer = 1
	add_child(_fx_layer)
	screen_fx = ColorRect.new()
	screen_fx.set_anchors_preset(Control.PRESET_FULL_RECT)
	screen_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/screen_fx.gdshader")
	screen_fx.material = mat
	_fx_layer.add_child(screen_fx)

	ui = GameUI.new()
	ui.name = "GameUI"
	add_child(ui)
	ui.bind_world(self)
	# Ajouté après l'interface : reçoit les entrées en premier (Échap, clics).
	build_controller = BuildController.new()
	build_controller.name = "BuildController"
	add_child(build_controller)
	var cheats := CheatCodes.new()
	cheats.name = "CheatCodes"
	cheats.world = self
	add_child(cheats)

	Events.player_damaged.connect(_on_player_damaged)
	Events.player_died.connect(_on_player_died)
	# Partie quittée sur l'écran de mort : on applique la réapparition avant de charger.
	if Game.player.stats.health <= 0.0:
		Game.respawn_player()
	Audio.preload_all()
	load_zone(Game.current_zone, Game.player_position)
	_set_fade(1.0)
	_fade_in_after_warmup()


func _exit_tree() -> void:
	if Game.world == self:
		Game.world = null


func _process(delta: float) -> void:
	var mat := screen_fx.material as ShaderMaterial
	_damage_flash = maxf(0.0, _damage_flash - delta * 1.8)
	var st := Game.player.stats
	var low := clampf(1.0 - st.health / (st.max_health * 0.3), 0.0, 1.0) if not player.is_dead() else 0.0
	mat.set_shader_parameter("damage", _damage_flash)
	mat.set_shader_parameter("low_health", low)
	var toxic_target := 1.0 if zone and zone.toxic else 0.0
	mat.set_shader_parameter("toxic", toxic_target)
	mat.set_shader_parameter("brightness", float(Settings.get_value("graphics", "brightness")))
	RenderingServer.global_shader_parameter_set("wind_strength", 0.8 + sin(Time.get_ticks_msec() * 0.0003) * 0.4)
	if _motes and is_instance_valid(_motes):
		_motes.global_position = player.global_position + Vector3(0, 2.5, 0)
	_update_enemy_spawns(delta)


# --- Zones -----------------------------------------------------------------------

## Construit une zone et y place le joueur (position sauvegardée ou point d'arrivée).
func load_zone(zone_id: String, at: Variant = null) -> void:
	if build_controller:
		build_controller.stop()
	if zone:
		Net.sync.on_zone_unloading()
		# L'objet visé appartient à l'ancienne zone.
		if player:
			player.focus = null
		remove_child(zone)
		zone.queue_free()
		zone = null
	Game.refresh_zone_if_needed(zone_id)
	Enemy.prebuild_models()
	zone = ZoneBuilder.build(zone_id)
	add_child(zone)
	player.zone = zone
	var pos: Vector3 = at if at is Vector3 else zone.spawn_point
	if not zone.in_bounds(pos, 2.0):
		pos = zone.spawn_point
	player.global_position = Vector3(pos.x, 0.0, pos.z)
	player._last_pos = player.global_position
	camera_rig.snap_to_target()
	_apply_look(zone_id)
	ambience.setup(zone, player)
	if not Net.is_guest():
		_spawn_enemies()
	Game.player_position = player.global_position
	Net.sync.on_zone_loaded(self)
	Events.zone_entered.emit(zone_id)


## Identité visuelle de la zone : lumière, brouillard, étalonnage (DayNight), nappes
## de brume au sol et particules en suspension (selon le réglage « Effets »).
func _apply_look(zone_id: String) -> void:
	var look := BiomeLook.for_zone(zone_id)
	day_night.zone_fog_tint = Color(1, 1, 1)
	day_night.zone_fog_density = 0.0
	day_night.set_look(look)
	_motes = null
	var effects := Settings.graphics("effects")
	if effects <= 0:
		return
	if look.motes != "":
		_motes = Atmosphere.motes(look.motes, Vector3(13, 3.5, 13), 50 + 25 * effects, look.motes_color)
		zone.add_child(_motes)
		_motes.global_position = player.global_position + Vector3(0, 2.5, 0)
	var banks := look.fog_banks if effects >= 2 else look.fog_banks / 2
	if banks > 0:
		var rng := RandomNumberGenerator.new()
		rng.seed = hash(zone_id) + Game.world_seed
		var half := zone.size * 0.5 - 10.0
		for i in banks:
			var size := Vector2(rng.randf_range(16.0, 26.0), rng.randf_range(12.0, 20.0))
			var bank := Atmosphere.fog_bank(size, look.fog_bank_color, rng.randf_range(0.22, 0.34), false)
			bank.position = Vector3(rng.randf_range(-half, half), rng.randf_range(0.35, 0.8), rng.randf_range(-half, half))
			bank.rotation.y = rng.randf() * TAU
			zone.add_child(bank)


func is_transitioning() -> bool:
	return _transitioning


## Joueurs que les ennemis peuvent viser dans cette zone : le joueur local et,
## en multijoueur, les survivants des autres joueurs présents ici.
## Calculé une fois par image (chaque ennemi l'interroge à chaque pas) : ne pas modifier
## le tableau renvoyé.
func players() -> Array:
	var key := Vector2i(Engine.get_physics_frames(), Engine.get_process_frames())
	if key == _players_key:
		return _players_cache
	var out: Array = []
	if player and player.is_targetable():
		out.append(player)
	for a in Net.sync.avatars.values():
		if is_instance_valid(a) and a.is_targetable():
			out.append(a)
	_players_cache = out
	_players_key = key
	return out


func _near_any_player(pos: Vector3, dist: float) -> bool:
	for p in [player] + Net.sync.avatars.values():
		if is_instance_valid(p) and p.visible and p.global_position.distance_to(pos) <= dist:
			return true
	return false


## Voyage vers une autre zone (appelé depuis la carte du monde).
func travel(zone_id: String) -> void:
	if _transitioning:
		return
	if Net.is_guest():
		Events.notify.emit("En coopération, c'est l'hôte qui choisit la destination.", "warn")
		return
	var reason := Game.zone_block_reason(zone_id)
	if reason != "":
		Events.notify.emit(reason, "warn")
		return
	_transitioning = true
	player.input_blocked = true
	Net.sync.host_travel_begin(zone_id)
	await fade_to(1.0, 0.6)
	var cost := Game.travel_cost(zone_id)
	if Game.travel_to(zone_id):
		load_zone(zone_id)
		Net.sync.broadcast_zone()
		await ShaderWarmup.run(self)
		Events.notify.emit("Voyage : %d h %02d de marche" % [int(cost["minutes"]) / 60, int(cost["minutes"]) % 60], "info")
	player.input_blocked = false
	await fade_to(0.0, 0.8)
	_transitioning = false
	SaveSystem.save_game(Game.slot)


## Invité : l'hôte part en voyage, le groupe le suit.
func guest_travel_begin(zone_id: String) -> void:
	_transitioning = true
	player.input_blocked = true
	if ui and ui.current and ui.current.screen_id != "death":
		ui.close_screen()
	Game.apply_travel_fatigue(zone_id)
	Events.notify.emit("Le groupe part pour : %s" % str(Database.get_zone(zone_id).get("name", zone_id)), "info")
	await fade_to(1.0, 0.6)


## Invité : la zone de destination est arrivée de l'hôte.
func guest_load_zone(zone_id: String, at: Vector3) -> void:
	_transitioning = true
	_set_fade(1.0)
	load_zone(zone_id, at)
	await ShaderWarmup.run(self)
	player.input_blocked = false
	await fade_to(0.0, 0.8)
	_transitioning = false


func store_state() -> void:
	if zone:
		zone.store_state()
		for e in zone.enemies_root.get_children():
			if e.has_method("store_state"):
				e.store_state(zone.state)
	if player and not player.is_dead():
		Game.player_position = player.global_position


func can_autosave() -> bool:
	return not _transitioning and player != null and not player.is_dead() and not _enemies_alerted()


func _enemies_alerted() -> bool:
	if zone == null:
		return false
	for e in zone.get_enemies():
		if e.has_method("is_alerted") and e.is_alerted():
			return true
	return false


## Dépose des objets au sol dans un sac près du joueur (inventaire plein, objets jetés).
## Un sac existant tout proche est complété (synchronisé comme inventaire partagé).
func drop_bag_at_player(stacks: Array) -> void:
	if zone == null or stacks.is_empty():
		return
	# Réutilise un sac déjà posé tout près s'il y a de la place.
	for b in zone.bags_root.get_children():
		if b is LootBag and not b.is_death_bag and not b.is_queued_for_deletion() and b.global_position.distance_to(player.global_position) < 1.6:
			var rest: Array = []
			for s in stacks:
				var left: ItemStack = b.inventory.add_stack(s)
				if left:
					rest.append(left)
			stacks = rest
			if stacks.is_empty():
				return
	var offset := Vector3(randf_range(-0.6, 0.6), 0, randf_range(-0.6, 0.6))
	spawn_bag(Vector3(player.global_position.x, 0, player.global_position.z) + player._facing * 0.8 + offset, stacks)


## Pose un sac au sol (objets en ItemStack ou dictionnaires sauvegardés).
## broadcast : le sac apparaît aussi chez les autres joueurs.
func spawn_bag(pos: Vector3, items: Array, death_bag: bool = false, uid: String = "", broadcast: bool = true, time: float = -1.0) -> LootBag:
	var bag := LootBag.new()
	bag.setup(items, zone, death_bag, time, uid)
	bag.position = Vector3(pos.x, 0.0, pos.z)
	zone.bags_root.add_child(bag)
	if broadcast:
		Net.sync.bag_added(bag)
	return bag


## Installation d'un meuble depuis un kit de l'inventaire.
func start_placement(inv: Inventory, slot: int) -> void:
	if ui and ui.current:
		ui.close_screen()
	build_controller.start_kit(inv, slot)


# --- Ennemis ---------------------------------------------------------------------

func _spawn_enemies() -> void:
	var spawns: Array = zone.get_meta("enemy_spawns", [])
	var killed: Dictionary = zone.state.get("killed", {})
	var night := Game.is_night()
	for sp in spawns:
		if killed.has(sp["key"]):
			continue
		if sp["night"] and not night:
			continue
		if (sp["pos"] as Vector3).distance_to(player.global_position) < 14.0:
			continue
		_spawn_enemy(sp)


func _spawn_enemy(sp: Dictionary) -> Node:
	var enemy := Enemy.new()
	enemy.setup(str(sp["id"]), str(sp["key"]), zone)
	enemy.night_only = sp["night"]
	enemy.position = sp["pos"]
	zone.enemies_root.add_child(enemy)
	return enemy


## Les ennemis de nuit apparaissent au crépuscule ; les morts reviennent quand la zone se renouvelle.
func _update_enemy_spawns(delta: float) -> void:
	if zone == null or Net.is_guest() or players().is_empty():
		return
	_spawn_check -= delta
	if _spawn_check > 0.0:
		return
	_spawn_check = 5.0
	var present := {}
	for e in zone.enemies_root.get_children():
		if "spawn_key" in e:
			present[e.spawn_key] = true
	var night := Game.is_night()
	var killed: Dictionary = zone.state.get("killed", {})
	for sp in zone.get_meta("enemy_spawns", []):
		if present.has(sp["key"]) or killed.has(sp["key"]):
			continue
		if sp["night"] and night and not _near_any_player(sp["pos"], 18.0):
			_spawn_enemy(sp)
	# Le jour venu, les rôdeurs nocturnes éloignés se dispersent.
	if not night:
		for e in zone.enemies_root.get_children():
			if e.get("night_only") and not _near_any_player(e.global_position, 25.0) and not (e.has_method("is_alerted") and e.is_alerted()):
				e.queue_free()


# --- Mort et réapparition -------------------------------------------------------------

func _on_player_damaged(amount: float) -> void:
	_damage_flash = clampf(_damage_flash + amount / 30.0, 0.0, 0.9)


func _on_player_died(_cause: String) -> void:
	SaveSystem.cancel_autosave = true
	if Net.is_guest():
		SaveSystem.save_coop_character()
		return
	if Game.mode == "hardcore":
		SaveSystem.delete_save(Game.slot)
	else:
		# La mort est enregistrée immédiatement : pas de rechargement pour l'éviter.
		store_state()
		Game.player_position = null
		SaveSystem.save_game(Game.slot)


## Appelé par l'écran de mort (mode Survie).
func respawn() -> void:
	if _transitioning:
		return
	_transitioning = true
	await fade_to(1.0, 0.5)
	if Net.is_active():
		# Multijoueur : on se relève dans la zone du groupe, sans la recharger.
		Game.respawn_player()
		var at: Variant = Game.player_position
		var p: Vector3 = at if at is Vector3 and zone.in_bounds(at, 2.0) else zone.spawn_point
		player.revive_at(Vector3(p.x, 0.0, p.z))
		camera_rig.snap_to_target()
		SaveSystem.cancel_autosave = false
		SaveSystem.save_game(Game.slot)
		await fade_to(0.0, 0.8)
		_transitioning = false
		return
	var from_zone := Game.current_zone
	Game.respawn_player()
	var pos: Variant = Game.player_position
	if Game.current_zone != from_zone or zone == null:
		load_zone(Game.current_zone, pos)
	else:
		store_state()
		load_zone(Game.current_zone, pos)
	player.revive_at(player.global_position)
	camera_rig.snap_to_target()
	SaveSystem.cancel_autosave = false
	SaveSystem.save_game(Game.slot)
	await fade_to(0.0, 0.8)
	_transitioning = false


# --- Fondu ------------------------------------------------------------------------------

## Écran noir le temps de préchauffer les shaders, puis apparition de la scène.
func _fade_in_after_warmup() -> void:
	await ShaderWarmup.run(self)
	# Calculs lents faits une fois par session, tant que l'écran est noir.
	MapScreen.background()
	if is_inside_tree():
		fade_to(0.0, 0.8)


func _set_fade(v: float) -> void:
	(screen_fx.material as ShaderMaterial).set_shader_parameter("fade", v)


func fade_to(v: float, duration: float) -> void:
	var mat := screen_fx.material as ShaderMaterial
	# Un nouveau fondu remplace le précédent (celui qui l'attendait reprend aussitôt).
	if _fade_tween and _fade_tween.is_valid() and _fade_tween.is_running():
		var old := _fade_tween
		old.kill()
		old.finished.emit()
	var tw := create_tween()
	_fade_tween = tw
	tw.tween_method(func(x: float) -> void: mat.set_shader_parameter("fade", x), float(mat.get_shader_parameter("fade")), v, duration)
	await tw.finished
