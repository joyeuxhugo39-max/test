extends Node
## Test de jeu de bout en bout, piloté comme par un joueur (touches et souris
## simulées) : déplacement, sprint, récolte avec et sans outil, fabrication,
## stations, consommables, inventaire et coffre, construction, amélioration,
## voyage entre zones, lieux à découvrir, carnets et cache secrète, largage,
## horde, rareté, sommeil, sauvegarde puis rechargement complet, mode Extrême.
## Usage : xvfb-run godot --path . res://tests/gameplay_test.tscn -- <dossier captures>

const SLOT := 7

var out_dir := ""
var world: GameWorld
var player: Player
var results: Array = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else ""
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	SaveSystem.delete_save(SLOT)
	await get_tree().process_frame
	Game.new_game(SLOT, "survival", "Testeur")
	Game.world_minutes = (10.0 - Game.START_HOUR) * 60.0
	await _load_world()
	await _run()
	var failed := 0
	print("\n=== RÉSULTATS DU TEST DE JEU ===")
	for r in results:
		print(("[OK]    " if r[1] else "[ÉCHEC] ") + r[0] + ("  — " + r[2] if r[2] != "" else ""))
		if not r[1]:
			failed += 1
	print("%d / %d vérifications réussies" % [results.size() - failed, results.size()])
	SaveSystem.delete_save(SLOT)
	get_tree().quit(1 if failed > 0 else 0)


func _load_world() -> void:
	if is_instance_valid(world):
		world.queue_free()
		await get_tree().process_frame
	world = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(world)
	await _wait(1.5)
	player = world.player
	for e in world.zone.enemies_root.get_children():
		e.queue_free()


func _run() -> void:
	var inv := Game.player.inventory

	# --- Déplacement -------------------------------------------------------------------
	var p0 := player.global_position
	_press("move_forward")
	await _wait(1.0)
	_release("move_forward")
	await _wait(0.2)
	_check("Déplacement (touche avancer)", player.global_position.distance_to(p0) > 2.5, "%.1f m parcourus" % player.global_position.distance_to(p0))
	var stamina0 := Game.player.stats.stamina
	_press("sprint")
	_press("move_left")
	await _wait(1.5)
	_release("move_left")
	_release("sprint")
	_check("Sprint : consomme l'endurance", Game.player.stats.stamina < stamina0 - 5.0, "%.0f -> %.0f" % [stamina0, Game.player.stats.stamina])

	# --- Récolte ----------------------------------------------------------------------------
	var tree := _nearest_resource("axe")
	await _approach(tree)
	_check("Ressource visée par le curseur", player.focus == tree, tree.get_title() if tree else "aucun arbre")
	_check("Arbre sans hache : refus explicite", tree.get_block_reason(player).begins_with("Nécessite"), tree.get_block_reason(player))
	Game.player.give("stone_axe", 1)
	_select("stone_axe")
	var axe := Game.player.held_stack()
	var dura0 := axe.durability
	var wood0 := inv.count_item("wood")
	_press("interact")
	await _until(func() -> bool: return tree.depleted, 25.0)
	_release("interact")
	await _wait(0.5)
	_check("Abattage : bois obtenu", inv.count_item("wood") > wood0, "bois %d -> %d" % [wood0, inv.count_item("wood")])
	_check("Abattage : arbre épuisé", tree.depleted, "")
	_check("Usure de l'outil", axe.durability < dura0, "%.0f -> %.0f" % [dura0, axe.durability])
	await _shot("harvest")
	var bush := _nearest_resource("", "berry_bush")
	await _approach(bush)
	var berries0 := inv.count_item("berries")
	_press("interact")
	await _until(func() -> bool: return inv.count_item("berries") > berries0, 6.0)
	_release("interact")
	_check("Cueillette à mains nues", inv.count_item("berries") > berries0, "baies %d -> %d" % [berries0, inv.count_item("berries")])

	# --- Fabrication ---------------------------------------------------------------------
	Game.player.give("fiber", 8)
	Game.player.give("stone", 10)
	var crafted0 := int(Game.player.counters.get("crafted", 0))
	var fiber0 := inv.count_item("fiber")
	_check("Recette sans station acceptée", Game.queue_craft("rope", []), "")
	_check("Ingrédients retirés à la mise en file", fiber0 - inv.count_item("fiber") == 4, "fibres %d -> %d" % [fiber0, inv.count_item("fiber")])
	await _until(func() -> bool: return inv.count_item("rope") > 0, 5.0)
	_check("Fabrication terminée (corde)", inv.count_item("rope") == 1 and int(Game.player.counters.get("crafted", 0)) == crafted0 + 1, "")
	Game.player.give("wood", 6)
	_check("Pioche fabricable", Game.queue_craft("stone_pickaxe", []), Game.craft_block_reason("stone_pickaxe", []))
	await _until(func() -> bool: return inv.count_item("stone_pickaxe") > 0, 6.0)
	_check("Pioche reçue", inv.count_item("stone_pickaxe") == 1, "")
	Game.player.give("dirty_water", 1)
	_check("Recette de station refusée hors station", Game.craft_block_reason("clean_water", []).begins_with("Nécessite"), Game.craft_block_reason("clean_water", []))
	var rock := _nearest_resource("pickaxe")
	if rock:
		await _approach(rock)
		_select("stone_pickaxe")
		var stone0 := inv.count_item("stone")
		_press("interact")
		await _until(func() -> bool: return inv.count_item("stone") > stone0, 6.0)
		_release("interact")
		await _wait(1.0)
		_check("Minage à la pioche", inv.count_item("stone") > stone0, "pierre %d -> %d" % [stone0, inv.count_item("stone")])

	# --- Consommables -----------------------------------------------------------------------
	_deselect()
	Game.player.stats.hunger = 40.0
	var b_slot := _slot_of("berries")
	player.use_item(inv, b_slot)
	await _wait(1.6)
	_check("Manger des baies : faim restaurée", Game.player.stats.hunger > 40.0, "faim %.0f" % Game.player.stats.hunger)
	Game.player.stats.add_effect("bleeding")
	Game.player.give("bandage", 1)
	player.use_item(inv, _slot_of("bandage"))
	await _wait(3.0)
	_check("Bandage : hémorragie stoppée", not Game.player.stats.has_effect("bleeding"), "")

	# --- Construction (au refuge) ---------------------------------------------------------------
	player.global_position = Vector3(1, 0, 5)
	await _wait(0.3)
	Game.player.give("wood", 40)
	Game.player.give("rope", 2)
	_check("Porte verrouillée au niveau 1", Game.player.progression.level < int(Database.get_structure("door").get("level", 1)), "niveau %d requis" % int(Database.get_structure("door").get("level", 1)))
	while Game.player.progression.level < 2:
		Game.add_xp(50, "Test")
	var built0 := world.zone.structures_root.get_child_count()
	var wood_before := inv.count_item("wood")
	# Grille et fantôme : il glisse vers la case visée au lieu d'y sauter.
	var bc := world.build_controller
	bc.start_piece("floor")
	for i in 6:
		get_viewport().warp_mouse(world.camera_rig.camera.unproject_position(Vector3(1, 0, 1)))
		await get_tree().process_frame
	_check("Construction : grille et emprise au sol", bc._grid != null and bc._grid.is_inside_tree(), "")
	var far := 0.0
	for i in 4:
		get_viewport().warp_mouse(world.camera_rig.camera.unproject_position(Vector3(5, 0, 1)))
		await get_tree().process_frame
		far = maxf(far, bc._ghost.position.distance_to(bc._target.origin))
	await _wait(0.5)
	var rest := bc._ghost.position.distance_to(bc._target.origin)
	_check("Construction : le fantôme glisse jusqu'à la case visée", far > 0.3 and rest < 0.05, "écart %.2f m puis %.2f m" % [far, rest])
	await _place_at(Vector3(1, 0, 1))
	_check("Fantôme de construction valide", world.zone.structures_root.get_child_count() == built0 + 1, world.build_controller._reason)
	world.build_controller.start_piece("wall")
	await _place_at(Vector3(1, 0, 0.1))
	world.build_controller.start_piece("door")
	await _place_at(Vector3(0.1, 0, 1))
	# Capture du mode construction : grille, emprise et fantôme d'un mur à poser.
	if out_dir != "":
		world.build_controller.start_piece("wall")
		for i in 30:
			get_viewport().warp_mouse(world.camera_rig.camera.unproject_position(Vector3(2.0, 0, 1.0)))
			await get_tree().process_frame
		await _shot("build_grid")
	world.build_controller.stop()
	var built := world.zone.structures_root.get_child_count() - built0
	_check("Construction : plancher, mur et porte posés", built == 3, "%d élément(s)" % built)
	var w0 := _structure_of_kind("wall")
	if w0:
		w0.play_build_anim()
		var low := w0._visual.scale.y
		await _wait(0.6)
		_check("Construction : le mur sort de terre", low < 0.1 and absf(w0._visual.scale.y - 1.0) < 0.01, "hauteur %.2f puis %.2f" % [low, w0._visual.scale.y])
	_check("Construction : bois consommé", inv.count_item("wood") < wood_before, "%d -> %d" % [wood_before, inv.count_item("wood")])
	var wall := _structure_of_kind("wall")
	if wall:
		Game.player.give("stone", 20)
		var hp0 := wall.max_hp()
		var ok := wall.can_upgrade() and inv.has_all(wall.upgrade_cost())
		if ok:
			inv.remove_all(wall.upgrade_cost())
			wall.upgrade()
		_check("Amélioration du mur (bois -> pierre)", ok and wall.tier == 1 and wall.max_hp() > hp0, "PS max %d -> %d" % [hp0, wall.max_hp()])
	var door := _structure_of_kind("door")
	if door:
		door.interact(player)
		await _wait(0.4)
		_check("Porte : ouverture", door.door_open, "")
		door.interact(player)
	# Coffre posé depuis un kit, rempli, puis sauvegarde / rechargement.
	Game.player.give("chest_kit", 1)
	world.build_controller.start_kit(inv, _slot_of("chest_kit"))
	await _place_at(Vector3(4.5, 0, 2.5))
	world.build_controller.stop()
	var chest := _structure_of_kind("", "chest")
	_check("Coffre installé depuis un kit", chest != null and inv.count_item("chest_kit") == 0, "")
	if chest:
		Game.player.give("mushroom", 3)
		var ms := _slot_of("mushroom")
		Inventory.transfer(inv, ms, chest.storage, 0)
		_check("Transfert vers le coffre", chest.storage.count_item("mushroom") == 3 and inv.count_item("mushroom") == 0, "")
	await _shot("base")
	# Feu de camp : station de cuisson.
	Game.player.give("campfire_kit", 1)
	world.build_controller.start_kit(inv, _slot_of("campfire_kit"))
	await _place_at(Vector3(-3.5, 0, 3.5))
	world.build_controller.stop()
	player.global_position = Vector3(-3.5, 0, 5.2)
	await _wait(0.2)
	var stations := world.zone.stations_near(player.global_position, 4.0)
	_check("Feu de camp : station de cuisson disponible", stations.has("campfire"), str(stations))
	_check("Recette de station acceptée près du feu", Game.queue_craft("clean_water", stations), Game.craft_block_reason("clean_water", stations))

	# --- Son : surfaces, ambiance jour/nuit, boucles positionnées ---------------------------------
	_check("Pas sur un plancher en bois", world.zone.footstep_surface(Vector3(1, 0, 1)) == "wood", world.zone.footstep_surface(Vector3(1, 0, 1)))
	var waters: Array = world.zone.sound_anchors.get("water", [])
	_check("Étang : ancrage sonore et pas dans l'eau", not waters.is_empty() and world.zone.surface_at(waters[0][0]) == "water", str(waters.size()))
	var counts := {}
	for v in world.zone.surface:
		counts[Zone.SURFACES[v]] = int(counts.get(Zone.SURFACES[v], 0)) + 1
	_check("Refuge : herbe et terre au sol", counts.get("grass", 0) > counts.get("dirt", 0) and counts.get("dirt", 0) > 0, str(counts))
	var fire_loop := _structure_of_kind("", "campfire").get_node_or_null("Loop") as AudioStreamPlayer3D
	_check("Feu de camp : crépitement en boucle", fire_loop != null and fire_loop.playing and fire_loop.bus == "Ambience", "")
	var pond: Node = null
	for c in world.zone.get_children():
		if c is WaterSource:
			pond = c
	_check("Étang : clapotis en boucle", pond != null and pond.get_node_or_null("Loop") != null, "")
	_check("Fonds de jour et de nuit du refuge", Audio._bed_want[0] == "amb_forest" and Audio._bed_want[1] == "amb_forest_night", str(Audio._bed_want))
	var minutes_day := Game.world_minutes
	Game.world_minutes += fposmod(23.0 - Game.hour(), 24.0) * 60.0
	world.ambience._update_mix(true)
	_check("La nuit, les grillons remplacent le fond de jour", Audio._bed_mix[1] > 0.95 and Audio._bed_mix[0] < 0.1, str(Audio._bed_mix))
	var events := {}
	for i in 40:
		events[world.ambience.play_event()] = true
	_check("Événements nocturnes (chouette, grenouilles...)", events.has("owl") and events.has("frog"), str(events.keys()))
	Game.world_minutes = minutes_day
	world.ambience._update_mix(true)
	events.clear()
	for i in 40:
		events[world.ambience.play_event()] = true
	_check("Événements de jour (oiseaux...)", events.has("bird") and not events.has("owl"), str(events.keys()))
	Audio._npc_steps = 0
	Audio._window_plays = 0
	Audio._npc_window = 10.0
	for i in 8:
		Audio.footstep(player.global_position, "drag", -10.0, true)
	_check("Pas des ennemis : nombre limité", Audio._npc_steps == Audio.NPC_STEP_BUDGET, "%d" % Audio._npc_steps)
	# En plein combat (beaucoup d'effets lancés), les pas des ennemis cèdent la place.
	Audio._npc_steps = 0
	Audio._window_plays = Audio.NPC_STEP_BUSY
	Audio.footstep(player.global_position, "drag", -10.0, true)
	_check("Pas des ennemis couverts par le combat", Audio._npc_steps == 0, "%d" % Audio._npc_steps)
	Audio._window_plays = 0
	Audio._npc_window = 0.0
	var town := ZoneBuilder.build("town")
	var town_counts := {}
	for v in town.surface:
		town_counts[Zone.SURFACES[v]] = int(town_counts.get(Zone.SURFACES[v], 0)) + 1
	_check("Ville : chaussée, planchers et herbe", town.surface_at(Vector3.ZERO) == "concrete" and town_counts.get("wood", 0) > 20 and town_counts.get("grass", 0) > 0, str(town_counts))
	town.free()
	_check("Conteneurs : bruit d'ouverture propre", LootContainer.OPEN_SOUNDS.size() == LootContainer.TITLES.size(), "")

	# --- Sommeil ------------------------------------------------------------------------------------
	Game.player.stats.energy = 30.0
	var minutes0 := Game.world_minutes
	var sleep: SleepScreen = world.ui.screens["sleep"]
	world.ui.open_screen("sleep")
	await _wait(0.3)
	sleep._sleep()
	await _wait(3.5)
	_check("Sommeil : énergie restaurée", Game.player.stats.energy > 60.0, "énergie %.0f" % Game.player.stats.energy)
	_check("Sommeil : le temps passe", Game.world_minutes - minutes0 >= 60.0, "+%d min" % int(Game.world_minutes - minutes0))

	# --- Sauvegarde et rechargement ----------------------------------------------------------------
	player.global_position = Vector3(2, 0, 6)
	await _wait(0.2)
	world.store_state()
	var snapshot := {
		"level": Game.player.progression.level, "xp": Game.player.progression.xp,
		"wood": inv.count_item("wood"), "pickaxe": inv.count_item("stone_pickaxe"),
		"structures": world.zone.structures_root.get_child_count(), "minutes": Game.world_minutes,
		"pos": player.global_position, "hunger": Game.player.stats.hunger,
	}
	var tree_key: String = tree.key
	_check("Sauvegarde écrite", SaveSystem.save_game(SLOT) and SaveSystem.has_save(SLOT), SaveSystem.slot_path(SLOT))
	Game.player.inventory.clear()
	Game.end_session()
	_check("Chargement de la sauvegarde", SaveSystem.load_game(SLOT), "")
	await _load_world()
	inv = Game.player.inventory
	_check("Rechargement : niveau et expérience", Game.player.progression.level == snapshot["level"] and Game.player.progression.xp == snapshot["xp"], "niv. %d" % Game.player.progression.level)
	_check("Rechargement : inventaire", inv.count_item("wood") == snapshot["wood"] and inv.count_item("stone_pickaxe") == snapshot["pickaxe"], "bois %d / %d" % [inv.count_item("wood"), snapshot["wood"]])
	_check("Rechargement : constructions", world.zone.structures_root.get_child_count() == snapshot["structures"], "%d / %d" % [world.zone.structures_root.get_child_count(), snapshot["structures"]])
	_check("Rechargement : position", player.global_position.distance_to(snapshot["pos"]) < 0.5, str(player.global_position))
	_check("Rechargement : heure du monde", absf(Game.world_minutes - snapshot["minutes"]) < 5.0, Game.time_string())
	var chest2 := _structure_of_kind("", "chest")
	_check("Rechargement : contenu du coffre", chest2 != null and chest2.storage.count_item("mushroom") == 3, "")
	var wall2 := _structure_of_kind("wall")
	_check("Rechargement : niveau du mur amélioré", wall2 != null and wall2.tier == 1, "")
	_check("Rechargement : arbre abattu toujours abattu", world.zone.state["harvested"].has(tree_key), "")

	# --- Voyage ------------------------------------------------------------------------------------
	var xp_before := Game.player.progression.xp + Game.player.progression.level * 100000
	await world.travel("forest")
	await _wait(0.5)
	_check("Voyage vers la forêt", Game.current_zone == "forest" and world.zone.zone_id == "forest", Game.current_zone)
	_check("Découverte de zone : expérience", Game.player.progression.xp + Game.player.progression.level * 100000 > xp_before, "")
	_check("Zone découverte sur la carte", Game.is_zone_discovered("forest"), "")
	var enemies := world.zone.enemies_root.get_child_count()
	_check("La forêt est peuplée d'ennemis", enemies > 3, "%d ennemis" % enemies)
	await _shot("forest")
	for e in world.zone.enemies_root.get_children():
		e.queue_free()
	await _exploration()
	await world.travel("refuge")
	await _wait(0.5)
	_check("Retour au refuge : base intacte", world.zone.structures_root.get_child_count() == snapshot["structures"], "%d constructions" % world.zone.structures_root.get_child_count())

	await _cheat_code()

	# --- Mode Extrême ----------------------------------------------------------------------------
	Game.mode = "hardcore"
	SaveSystem.save_game(SLOT)
	for e in world.zone.enemies_root.get_children():
		e.queue_free()
	player.die("test")
	await _wait(0.5)
	_check("Mode Extrême : la mort efface la sauvegarde", not SaveSystem.has_save(SLOT), "")


# --- Exploration (phase 8) ----------------------------------------------------------------------------

func _exploration() -> void:
	var zone := world.zone
	# Mêmes lieux et même cache à graine égale : chaque joueur d'une partie à plusieurs les voit.
	var again := ZoneBuilder.build("forest")
	var same: bool = again.pois.size() == zone.pois.size() and again.get_meta("stash_pos", Vector3.INF) == zone.get_meta("stash_pos", Vector3.ZERO)
	for i in mini(again.pois.size(), zone.pois.size()):
		same = same and (again.pois[i]["pos"] as Vector3).distance_to(zone.pois[i]["pos"]) < 0.01
	again.free()
	_check("Lieux et cache identiques à graine égale", same, "%d lieu(x)" % zone.pois.size())
	var keys := {}
	var dup := false
	for c in zone.containers_root.get_children():
		if c is LootContainer:
			dup = dup or keys.has(c.key)
			keys[c.key] = true
	_check("Cache posée, clés de conteneurs uniques", not dup and keys.has("stash"), "%d conteneurs" % keys.size())
	var herbs := zone.resources_root.get_children().filter(func(h: Node) -> bool: return h is Harvestable and h.res_id == "herb_patch")
	_check("Herbes médicinales dans la forêt, recettes associées", herbs.size() >= 3 and Database.recipes.has("antibiotics_herb"), "%d touffes" % herbs.size())

	# Un lieu est annoncé (et rapporte de l'expérience) quand on s'en approche.
	var poi: Dictionary = zone.pois[0] if not zone.pois.is_empty() else {}
	if poi.is_empty():
		poi = {"key": "poi_test", "kind": "camp", "name": "Camp abandonné", "pos": player.global_position + Vector3(6, 0, 0), "radius": 9.0, "xp": 25}
		zone.pois.append(poi)
	var xp0 := _xp_total()
	player.global_position = (poi["pos"] as Vector3) + Vector3(2.0, 0, 2.0)
	await _wait(0.8)
	_check("Lieu découvert en s'approchant", (zone.state.get("found", []) as Array).has(poi["key"]) and _xp_total() > xp0, str(poi["name"]))

	# Carnet : il signale une cache ; repère au bord de l'écran ; fouille de la cache.
	Game.player.rumors.clear()
	Game.player.give("scrap_note", 1)
	player.use_item(Game.player.inventory, _slot_of("scrap_note"))
	await _wait(2.0)
	_check("Carnet lu : une cache est signalée", Game.player.rumors.size() == 1 and Game.player.inventory.count_item("scrap_note") == 0, str(Game.player.rumors))
	Game.player.rumors.clear()
	Game.player.rumors.append("forest")
	var area := PoiBuilder.stash_area("forest")
	var stash_pos: Vector3 = zone.get_meta("stash_pos", Vector3.INF)
	var marks := world.events.markers().filter(func(m: Dictionary) -> bool: return m["kind"] == "stash")
	_check("Repère de la cache signalée", marks.size() == 1 and stash_pos.distance_to(area["center"]) <= PoiBuilder.SEARCH_RADIUS * 1.7 + 0.1, "%s, %.0f m du centre" % [area["direction"], stash_pos.distance_to(area["center"])])
	var stash := _container("stash")
	if stash:
		player.global_position = stash.global_position + Vector3(1.2, 0, 0)
		await _wait(0.3)
		xp0 = _xp_total()
		stash.interact(player)
		await _wait(0.3)
		world.ui.close_screen()
		_check("Cache fouillée : butin, expérience, piste close", not stash.inventory.is_empty() and not Game.player.rumors.has("forest") and _xp_total() > xp0 + 30, "%d objet(s)" % stash.inventory.to_array().filter(func(e: Dictionary) -> bool: return not e.is_empty()).size())

	# Largage : la caisse descend, se pose, est signalée et reste dans la zone.
	_check("Largage déclenché", world.events.trigger("airdrop"), "")
	var falling := world.events.markers().filter(func(m: Dictionary) -> bool: return m["kind"] == "drop").size()
	await _wait(EventDirector.FALL_TIME + 1.0)
	var drop: Dictionary = (zone.state.get("drops", []) as Array).back()
	var crate := _container(str(drop["key"]))
	_check("Caisse larguée posée et signalée", crate != null and crate.table == "airdrop" and falling == 1, str(drop["key"]))
	world.store_state()
	world.load_zone("forest", player.global_position)
	await _wait(0.5)
	for e in world.zone.enemies_root.get_children():
		e.queue_free()
	_check("Caisse larguée conservée dans la zone", _container(str(drop["key"])) != null, "")

	# Horde : des infectés surgissent d'un bord de la zone et marchent sur le joueur.
	await _wait(0.1)
	_check("Horde déclenchée", world.events.trigger("horde"), "")
	var horde := world.zone.enemies_root.get_children().filter(func(e: Node) -> bool: return e is Enemy and str(e.spawn_key).begins_with("ev_h"))
	var d0 := _mean_distance(horde)
	await _wait(8.0)
	var d1 := _mean_distance(horde)
	_check("Horde : 4 infectés ou plus marchent sur le joueur", horde.size() >= 4 and d1 < d0 - 3.0, "%d infectés, %.0f m -> %.0f m" % [horde.size(), d0, d1])
	for e in horde:
		if is_instance_valid(e):
			e.queue_free()

	# Rareté (remplace la valeur de troc qui n'avait pas d'usage).
	var tip := ItemTooltip.build(ItemStack.create("shotgun", 1))
	var troc := tip.find_children("*", "Label", true, false).any(func(l: Node) -> bool: return (l as Label).text.contains("Troc"))
	tip.free()
	_check("Rareté des objets affichée", Database.get_item("wood").rarity() == 0 and Database.get_item("shotgun").rarity() == 3 and Database.get_item("antibiotics").rarity_name() == "Peu commun" and not troc, "")


func _xp_total() -> int:
	return Game.player.progression.xp + Game.player.progression.level * 100000


func _container(key: String) -> LootContainer:
	for c in world.zone.containers_root.get_children():
		if c is LootContainer and c.key == key:
			return c
	return null


func _mean_distance(nodes: Array) -> float:
	var total := 0.0
	var n := 0
	for e in nodes:
		if is_instance_valid(e):
			total += (e as Node3D).global_position.distance_to(player.global_position)
			n += 1
	return total / maxf(n, 1)


# --- Outils ---------------------------------------------------------------------------------------

func _press(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = true
	Input.parse_input_event(e)


func _release(action: String) -> void:
	var e := InputEventAction.new()
	e.action = action
	e.pressed = false
	Input.parse_input_event(e)


func _nearest_resource(tool_kind: String, res_id: String = "") -> Harvestable:
	var best: Harvestable = null
	var best_d := INF
	for n in world.zone.resources_root.get_children():
		var h := n as Harvestable
		if h == null or h.depleted:
			continue
		if res_id != "" and h.res_id != res_id:
			continue
		if res_id == "" and h.required_tool() != tool_kind:
			continue
		var d := h.global_position.distance_to(player.global_position)
		if d < best_d:
			best_d = d
			best = h
	return best


## Place le joueur à côté d'une ressource, souris dessus.
func _approach(h: Interactable) -> void:
	if h == null:
		return
	var p := h.interaction_point()
	var best := p + Vector3(0, 0, 1.0 + h.interaction_radius())
	for a in 12:
		var dir := Vector3(sin(a * TAU / 12.0), 0, cos(a * TAU / 12.0))
		var c := p + dir * (h.interaction_radius() + 0.75)
		if world.zone.is_walkable(c):
			best = c
			break
	player.global_position = Vector3(best.x, 0, best.z)
	player.velocity = Vector3.ZERO
	await _wait(0.2)
	for i in 10:
		get_viewport().warp_mouse(world.camera_rig.camera.unproject_position(p + Vector3.UP * 0.5))
		await get_tree().physics_frame


## Vise un point du sol avec le fantôme de construction et clique.
func _place_at(target: Vector3) -> void:
	for i in 8:
		get_viewport().warp_mouse(world.camera_rig.camera.unproject_position(target))
		await get_tree().process_frame
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = get_viewport().get_mouse_position()
	Input.parse_input_event(e)
	await get_tree().process_frame
	var r := InputEventMouseButton.new()
	r.button_index = MOUSE_BUTTON_LEFT
	r.pressed = false
	r.position = e.position
	Input.parse_input_event(r)
	await _wait(0.2)


# --- Code HUGO44 --------------------------------------------------------------------------------

## Tape un code comme sur un clavier AZERTY : la touche « 4 » sans Maj donne une apostrophe.
func _type_code(code: String) -> void:
	for ch in code:
		var key := InputEventKey.new()
		key.pressed = true
		if ch.is_valid_int():
			key.physical_keycode = (KEY_0 + int(ch)) as Key
			key.keycode = KEY_APOSTROPHE
			key.unicode = "'".unicode_at(0)
		else:
			key.physical_keycode = OS.find_keycode_from_string(ch)
			key.keycode = key.physical_keycode
			key.unicode = ch.to_lower().unicode_at(0)
		Input.parse_input_event(key)
		var up := key.duplicate() as InputEventKey
		up.pressed = false
		Input.parse_input_event(up)
		await get_tree().process_frame


func _cheat_code() -> void:
	var data := Game.player
	await _type_code("HUGO44")
	await _wait(0.2)
	_check("Code HUGO44 : invincibilité activée", player.god_mode, "")
	var missing: Array = []
	for id in Database.items:
		if (Database.items[id] as ItemDef).is_weapon() and data.inventory.count_item(id) == 0:
			missing.append(id)
	_check("Code HUGO44 : toutes les armes reçues", missing.is_empty(), "manquantes : %s" % str(missing))
	var pistol: ItemStack = null
	for s in data.inventory.slots:
		if s != null and s.id == "pistol":
			pistol = s
	_check("Code HUGO44 : armes chargées et munitions", pistol != null and pistol.ammo == 12 and data.inventory.count_item("ammo_9mm") >= 120, "")
	var worn := [data.equipped("head"), data.equipped("body"), data.equipped("back")].map(func(s: ItemStack) -> String: return s.id if s else "")
	_check("Code HUGO44 : meilleure armure portée", worn == ["military_helmet", "military_vest", "military_backpack"], str(worn))
	player.take_damage(5000.0, player.global_position + Vector3.FORWARD, {"bleed_chance": 1.0})
	data.stats.health = 1.0
	data.stats.add_effect("bleeding")
	await _wait(0.3)
	_check("Code HUGO44 : intuable", player.state != Player.State.DEAD and data.stats.health == data.stats.max_health, "santé %.0f" % data.stats.health)
	# Le même code une deuxième fois rend le joueur à nouveau vulnérable.
	await _type_code("HUGO44")
	await _wait(0.2)
	player.take_damage(10.0, player.global_position + Vector3.FORWARD)
	_check("Code HUGO44 retapé : invincibilité désactivée", not player.god_mode and data.stats.health < data.stats.max_health, "santé %.0f" % data.stats.health)
	data.stats.remove_effect("bleeding")
	data.stats.health = data.stats.max_health


func _structure_of_kind(kind: String, id: String = "") -> Structure:
	for s in world.zone.structures_root.get_children():
		if s is Structure and not s.is_queued_for_deletion() and (kind == "" or s.kind() == kind) and (id == "" or s.struct_id == id):
			return s
	return null


func _slot_of(item_id: String) -> int:
	var inv := Game.player.inventory
	for i in inv.size():
		var s := inv.get_slot(i)
		if s and s.id == item_id:
			return i
	return -1


func _select(item_id: String) -> void:
	var i := _slot_of(item_id)
	if i >= 0 and i < PlayerData.HOTBAR_SIZE and Game.player.active_slot != i:
		player.select_hotbar(i)
	elif i >= PlayerData.HOTBAR_SIZE:
		# Pas dans la ceinture : on l'y déplace comme le ferait le joueur.
		var free := Game.player.inventory.first_empty(0)
		Inventory.transfer(Game.player.inventory, i, Game.player.inventory, free if free >= 0 and free < PlayerData.HOTBAR_SIZE else 0)
		player.select_hotbar(_slot_of(item_id))


func _deselect() -> void:
	if Game.player.active_slot >= 0:
		player.select_hotbar(Game.player.active_slot)


func _until(cond: Callable, timeout: float) -> void:
	var t := 0.0
	while t < timeout and not cond.call():
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(label: String, ok: bool, detail: String) -> void:
	results.append([label, ok, detail])
	print(("  ✓ " if ok else "  ✗ ") + label + ("  (" + detail + ")" if detail != "" else ""))


func _shot(label: String) -> void:
	if out_dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/game_%s.png" % [out_dir, label])
