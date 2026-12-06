extends Node
## Visite des lieux à découvrir : construit chaque zone d'expédition, liste ses lieux
## (camps, carambolages, hélicoptère, cache, ressources rares), puis photographie
## chacun d'eux depuis la caméra du jeu, ainsi qu'un largage en cours de chute.
## Usage : xvfb-run godot --path . res://tests/poi_tour.tscn -- <dossier> [graine]

var out_dir := "user://poi"
var shots := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.new_game(9, "survival")
	if args.size() > 1:
		Game.world_seed = int(args[1])
	Game.world_minutes = (11.0 - Game.START_HOUR) * 60.0
	Game.player.progression.add_xp(5000)
	var world: GameWorld = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(world)
	await get_tree().create_timer(2.0).timeout
	var cam := world.camera_rig
	for zid in ["forest", "quarry", "town", "industrial", "bunker", "crater"]:
		Game.zone_states.erase(zid)
		world.load_zone(zid)
		await get_tree().create_timer(0.4).timeout
		for e in world.zone.enemies_root.get_children():
			e.queue_free()
		var stash: Variant = world.zone.get_meta("stash_pos", null)
		var area := PoiBuilder.stash_area(zid)
		print("%s : %d lieux, cache %s (secteur %s), ressources rares %d" % [zid, world.zone.pois.size(),
			"posée" if stash != null else "ABSENTE", area.get("direction", "?"),
			world.zone.resources_root.get_children().filter(func(h: Node) -> bool: return str(h.get("key")).begins_with("p")).size()])
		var guards := (world.zone.get_meta("enemy_spawns") as Array).filter(func(s: Dictionary) -> bool: return str(s["key"]).begins_with("p"))
		print("   gardiens : %s" % ", ".join(guards.map(func(s: Dictionary) -> String: return str(s["id"]))))
		for poi in world.zone.pois:
			print("   %s à %s" % [poi["name"], poi["pos"]])
			await _look(world, poi["pos"], 16.0 if poi["kind"] == "heli_crash" else 12.0)
			await _shot("%s_%s" % [zid, poi["kind"]])
		if stash != null:
			await _look(world, stash, 6.0)
			await _shot("%s_stash" % zid)
	# Largage : la caisse en pleine descente, puis posée.
	world.load_zone("forest")
	await get_tree().create_timer(0.4).timeout
	for e in world.zone.enemies_root.get_children():
		e.queue_free()
	var ok := world.events.trigger("airdrop")
	print("Largage déclenché : %s" % ok)
	var drops: Array = world.zone.state.get("drops", [])
	if ok and not drops.is_empty():
		var p: Array = drops[-1]["pos"]
		var pos := Vector3(float(p[0]), 0, float(p[2]))
		world.player.global_position = pos + Vector3(1.5, 0, 6)
		cam.distance = 16.0
		cam._target_distance = 16.0
		cam.snap_to_target()
		await get_tree().create_timer(EventDirector.FALL_TIME * 0.85).timeout
		await _shot("airdrop_falling")
		await get_tree().create_timer(EventDirector.FALL_TIME * 0.15 + 1.5).timeout
		await _shot("airdrop_landed")
		world.player.global_position = pos + Vector3(26, 0, 30)
		cam.snap_to_target()
		await get_tree().create_timer(0.5).timeout
		await _shot("airdrop_marker")
	get_tree().quit(0)


func _look(world: GameWorld, pos: Vector3, dist: float) -> void:
	world.player.global_position = pos + Vector3(0, 0, 2.5 if dist < 10.0 else 4.0)
	world.camera_rig.distance = dist
	world.camera_rig._target_distance = dist
	world.camera_rig.snap_to_target()
	await get_tree().create_timer(0.5).timeout


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	shots += 1
	img.save_png("%s/%02d_%s.png" % [out_dir, shots, label])
