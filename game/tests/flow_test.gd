extends Node
## Parcours complet de l'interface : menu principal -> nouvelle partie ->
## jeu -> menu pause « Sauvegarder et quitter vers le menu » -> « Continuer ».
## Usage : xvfb-run godot --path . res://tests/flow_test.tscn

const SLOT := 3
var results: Array = []


func _ready() -> void:
	for s in range(1, SaveSystem.SLOT_COUNT + 1):
		SaveSystem.delete_save(s)
	var menu: Node = load("res://scenes/main_menu.tscn").instantiate()
	get_tree().root.add_child.call_deferred(menu)
	await get_tree().process_frame
	get_tree().current_scene = menu
	await _wait(1.5)
	_check("Menu : « Continuer » masqué sans sauvegarde", not menu._continue_button.visible, "")
	menu._show_new_game()
	menu._name_edit.text = "Mara"
	menu._select_mode("survival")
	menu._select_slot(SLOT)
	menu._start_new_game()
	await _wait_for_world()
	var world := get_tree().current_scene as GameWorld
	_check("Nouvelle partie : scène de jeu chargée", world != null, str(get_tree().current_scene))
	if world == null:
		return _finish()
	_check("Nouvelle partie : nom et emplacement", Game.player.name == "Mara" and Game.slot == SLOT, "%s / %d" % [Game.player.name, Game.slot])
	world.player.global_position = Vector3(3, 0, 12)
	await _wait(0.3)
	world.ui.open_screen("pause")
	await _wait(0.3)
	_check("Pause : le jeu est suspendu", get_tree().paused, "")
	var pause: PauseScreen = world.ui.screens["pause"]
	var quit_button: Button = null
	for b in pause._menu.get_children():
		if b is Button and (b as Button).text.begins_with("Sauvegarder et quitter vers"):
			quit_button = b
	quit_button.pressed.emit()
	await _wait(1.8)
	_check("Retour au menu principal", get_tree().current_scene != null and get_tree().current_scene.scene_file_path.ends_with("main_menu.tscn"), str(get_tree().current_scene))
	_check("Sauvegarde créée en quittant", SaveSystem.has_save(SLOT), "")
	menu = get_tree().current_scene
	_check("Menu : « Continuer » proposé", menu._continue_button.visible, menu._continue_button.text)
	menu._on_continue()
	await _wait_for_world()
	world = get_tree().current_scene as GameWorld
	_check("Continuer : partie rechargée", world != null and Game.player.name == "Mara", "")
	if world:
		_check("Continuer : position restaurée", world.player.global_position.distance_to(Vector3(3, 0, 12)) < 0.6, str(world.player.global_position))
	SaveSystem.delete_save(SLOT)
	_finish()


func _finish() -> void:
	var failed := results.filter(func(r: Array) -> bool: return not r[1]).size()
	print("%d / %d vérifications réussies" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


## Attend la scène de jeu (chargement plus ou moins long selon la machine), 10 s au plus.
func _wait_for_world() -> void:
	await _wait(2.5)
	var t := 2.5
	while not (get_tree().current_scene is GameWorld) and t < 10.0:
		await _wait(0.25)
		t += 0.25
	await _wait(0.5)


func _check(label: String, ok: bool, detail: String) -> void:
	results.append([label, ok, detail])
	print(("  ✓ " if ok else "  ✗ ") + label + ("  (" + detail + ")" if detail != "" else ""))
