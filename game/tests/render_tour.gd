extends Node
## Lance une partie, prend des captures d'écran et quitte.
## Usage : xvfb-run godot --path . res://tests/render_tour.tscn -- <dossier_sortie> [zone] [heure]

var out_dir := "user://tour"
var shots := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		out_dir = args[0]
	DirAccess.make_dir_recursive_absolute(out_dir)
	Game.new_game(9, "survival")
	if args.size() > 1:
		Game.current_zone = args[1]
	if args.size() > 2:
		Game.world_minutes = (float(args[2]) - Game.START_HOUR) * 60.0
	var world: Node = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(world)
	await get_tree().create_timer(2.5).timeout
	await _shot("a_spawn")
	var p: Player = Game.world.player
	Input.action_press("move_forward")
	await get_tree().create_timer(1.5).timeout
	Input.action_release("move_forward")
	await _shot("b_walk")
	Game.world.camera_rig._target_distance = 13.0
	await get_tree().create_timer(1.0).timeout
	await _shot("c_close")
	print("Position joueur : ", p.global_position, " PV ", Game.player.stats.health)
	get_tree().quit(0)


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	shots += 1
	img.save_png("%s/%02d_%s.png" % [out_dir, shots, label])
