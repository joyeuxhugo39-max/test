extends Node
## Capture du menu principal et de ses sous-écrans.
## Usage : xvfb-run godot --path . res://tests/menu_shot.tscn -- <dossier>
## Les sauvegardes des tests sont isolées (SaveSystem) : on y crée deux sauvegardes de
## démonstration pour montrer « Continuer » et les cartes de chargement, puis on les efface.

const DEMO := {
	1: {"name": "Aldric", "level": 7, "day": 12, "time": "Jour 12 — 21:40", "zone": "Forêt des Pendus", "mode": "survival", "play_time": 8040.0, "saved_at": "2026-12-06T18:32:10"},
	3: {"name": "Maëlle", "level": 3, "day": 4, "time": "Jour 4 — 09:15", "zone": "Le Refuge", "mode": "hardcore", "play_time": 2310.0, "saved_at": "2026-12-02T21:05:44"},
}

var _created: Array = []


func _ready() -> void:
	var out: String = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://menu"
	DirAccess.make_dir_recursive_absolute(out)
	_write_demo_saves()
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	get_tree().root.add_child.call_deferred(menu)
	await get_tree().create_timer(0.95).timeout
	await _shot(out, "menu_intro")
	await get_tree().create_timer(1.8).timeout
	await _shot(out, "menu")
	menu._show_new_game()
	await get_tree().create_timer(0.8).timeout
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
	for s in _created:
		SaveSystem.delete_save(s)
	get_tree().quit()


func _write_demo_saves() -> void:
	# L'emplacement 3 est écrit en premier : l'emplacement 1 est le plus récent.
	for s in [3, 1]:
		if SaveSystem.has_save(s):
			continue
		var f := FileAccess.open(SaveSystem.slot_path(s), FileAccess.WRITE)
		f.store_string(JSON.stringify({"version": SaveSystem.VERSION, "meta": DEMO[s], "game": {}}))
		f.close()
		_created.append(s)
		OS.delay_msec(1100)


func _shot(out: String, label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/%s.png" % [out, label])
