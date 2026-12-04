class_name PauseScreen
extends UIScreen
## Menu pause : reprendre, sauvegarder, paramètres, quitter vers le menu ou le bureau.

var _menu: VBoxContainer
var _settings: SettingsPanel
var _status: Label


func _init() -> void:
	super._init()
	screen_id = "pause"
	title = "Pause"
	pauses = true


func build() -> void:
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 8)
	_menu.custom_minimum_size = Vector2(480, 0)
	body.add_child(_menu)
	_add("Reprendre", request_close)
	_add("Sauvegarder", func() -> void:
		var ok := SaveSystem.save_game(Game.slot)
		if Game.slot < 0:
			_status.text = "Votre survivant coop est enregistré." if ok else "Sauvegarde impossible pour le moment."
		else:
			_status.text = "Partie sauvegardée (emplacement %d)." % Game.slot if ok else "Sauvegarde impossible pour le moment."
		_status.add_theme_color_override("font_color", UITheme.GOOD if ok else UITheme.BAD))
	_add("Multijoueur  [%s]" % Settings.action_label("multiplayer"), func() -> void:
		Events.ui_request.emit("multiplayer"))
	_add("Paramètres", func() -> void:
		_menu.visible = false
		_settings.visible = true
		set_title("Paramètres"))
	_add("Sauvegarder et quitter vers le menu", func() -> void:
		_save_if_possible()
		Net.leave()
		get_tree().paused = false
		Game.end_session()
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	if not OS.has_feature("web"):
		_add("Sauvegarder et quitter le jeu", func() -> void:
			_save_if_possible()
			Net.leave()
			get_tree().quit())
	_status = UITheme.label("", "SmallLabel")
	_menu.add_child(_status)
	_settings = SettingsPanel.new()
	_settings.visible = false
	body.add_child(_settings)


func _add(text: String, cb: Callable) -> void:
	var b := UITheme.button(text, "MenuButtonLarge")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.pressed.connect(cb)
	_menu.add_child(b)


func _save_if_possible() -> void:
	var p: Player = Game.world.player if Game.world else null
	if p and not p.is_dead():
		SaveSystem.save_game(Game.slot)


func on_open() -> void:
	_menu.visible = true
	_settings.visible = false
	_status.text = "%s  ·  %s" % [str(Database.get_zone(Game.current_zone).get("name", "")), Game.time_string()]
	_status.remove_theme_color_override("font_color")
	set_title("Pause")


func handle_back() -> bool:
	# Échap dans les paramètres : retour au menu pause.
	if visible and _settings.visible:
		_settings.visible = false
		_menu.visible = true
		set_title("Pause")
		return true
	return false
