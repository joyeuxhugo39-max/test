extends Node
## Lance une partie, parcourt les écrans en prenant des captures, puis quitte.
## Usage : xvfb-run godot --path . res://tests/render_tour.tscn -- <dossier> [zone] [heure] [écrans] [x,z] [distance]
## (« - » pour garder la valeur par défaut d'un argument). x,z : position du joueur ;
## distance : recul de la caméra (vue d'ensemble).

var out_dir := "user://tour"
var shots := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.new_game(9, "survival")
	if args.size() > 1 and args[1] != "-":
		Game.current_zone = args[1]
	if args.size() > 2 and args[2] != "-":
		Game.world_minutes = (float(args[2]) - Game.START_HOUR) * 60.0
	var screens := args[3].split(",", false) if args.size() > 3 and args[3] != "-" else PackedStringArray()
	var p := Game.player
	for e in [["stone_axe", 1], ["spear", 1], ["pistol", 1], ["ammo_9mm", 14], ["wood", 26], ["stone", 12], ["fiber", 9],
			["cooked_meat", 2], ["campfire_kit", 1], ["chest_kit", 1], ["leather_jacket", 1], ["backpack", 1]]:
		p.give(e[0], e[1])
	p.progression.add_xp(400)
	p.stats.hunger = 64.0
	p.stats.thirst = 41.0
	p.stats.add_effect("bleeding")
	var world: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(world)
	await get_tree().create_timer(2.5).timeout
	# Écran noir tant que les shaders se préparent (plus ou moins long selon la machine).
	var waited := 0.0
	while waited < 30.0 and float((Game.world.screen_fx.material as ShaderMaterial).get_shader_parameter("fade")) > 0.01:
		await get_tree().create_timer(0.25).timeout
		waited += 0.25
	if args.size() > 4 and args[4] != "-":
		var xz := args[4].split_floats(",")
		Game.world.player.global_position = Vector3(xz[0], 0.0, xz[1])
		Game.world.camera_rig.snap_to_target()
	if args.size() > 5 and args[5] != "-":
		Game.world.camera_rig.distance = float(args[5])
		Game.world.camera_rig._target_distance = float(args[5])
		await get_tree().create_timer(0.6).timeout
	Game.world.player.select_hotbar(0)
	await get_tree().create_timer(0.4).timeout
	await _shot("hud")
	for id in screens:
		Events.ui_request.emit(id)
		await get_tree().create_timer(0.8).timeout
		await _shot(id)
		Game.world.ui.close_screen()
		await get_tree().create_timer(0.2).timeout
	print("Position joueur : ", Game.world.player.global_position, " PV ", Game.player.stats.health)
	get_tree().quit(0)


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	shots += 1
	img.save_png("%s/%02d_%s.png" % [out_dir, shots, label])
