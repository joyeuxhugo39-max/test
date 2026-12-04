extends Node
## Capture du menu principal et de ses sous-écrans.
## Usage : xvfb-run godot --path . res://tests/menu_shot.tscn -- <dossier>

func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://menu"
	DirAccess.make_dir_recursive_absolute(out)
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	get_tree().root.add_child.call_deferred(menu)
	await get_tree().create_timer(2.5).timeout
	await _shot(out, "menu")
	menu._show_new_game()
	await get_tree().create_timer(0.5).timeout
	await _shot(out, "menu_new")
	menu._show_load()
	await get_tree().create_timer(0.5).timeout
	await _shot(out, "menu_load")
	menu._show_join()
	await get_tree().create_timer(0.5).timeout
	await _shot(out, "menu_join")
	menu._show_settings()
	await get_tree().create_timer(0.5).timeout
	await _shot(out, "menu_settings")
	get_tree().quit()


func _shot(out: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, label])
