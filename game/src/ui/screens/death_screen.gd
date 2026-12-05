class_name DeathScreen
extends UIScreen
## Écran de mort. En mode Survie, le personnage se relève au refuge (ou à son
## lit) et ses affaires restent dans un sac à l'endroit de sa mort. En mode
## Extrême, la sauvegarde est effacée.

var cause := ""
var _info: VBoxContainer


func _init() -> void:
	super._init()
	open_time_scale = 4.0
	screen_id = "death"
	title = "Vous êtes mort"


func build() -> void:
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 10)
	_info.custom_minimum_size = Vector2(620, 0)
	body.add_child(_info)
	# Pas de fermeture : il faut choisir une issue (touche et bouton masqués).
	for i in range(1, header.get_child_count()):
		header.get_child(i).visible = false


func on_open() -> void:
	for c in _info.get_children():
		c.queue_free()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 16)
	head.add_child(UITheme.icon_rect(UITheme.ui_icon("skull"), 72))
	var hv := VBoxContainer.new()
	hv.add_child(UITheme.label(cause if cause != "" else "Mort", "HeaderLabel"))
	hv.add_child(UITheme.label("Jour %d  ·  %s" % [Game.day(), str(Database.get_zone(Game.current_zone).get("name", ""))], "SmallLabel"))
	head.add_child(hv)
	_info.add_child(head)
	_info.add_child(UITheme.separator())
	var c := Game.player.counters
	var lines := "Niveau %d  ·  %d ennemis abattus  ·  %d objets fabriqués  ·  %.1f km parcourus" % [
		Game.player.progression.level, int(c.get("kills", 0)), int(c.get("crafted", 0)), float(c.get("distance", 0.0)) / 1000.0]
	_info.add_child(UITheme.label(lines))
	if Game.mode == "hardcore":
		var t := UITheme.label("Mode Extrême : cette partie est terminée et sa sauvegarde a été effacée.", "NoteLabel")
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_info.add_child(t)
		var b := UITheme.button("Retour au menu principal", "AccentButton")
		b.custom_minimum_size = Vector2(0, 52)
		b.pressed.connect(_to_menu)
		_info.add_child(b)
	else:
		var t := UITheme.label("Votre inventaire est resté dans un sac à l'endroit de votre mort. Votre équipement porté et votre progression sont conservés. Retournez le chercher avant qu'il ne disparaisse (2 jours).", "NoteLabel")
		t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_info.add_child(t)
		var respawn_where := "au refuge"
		if not Game.respawn_point.is_empty():
			respawn_where = "à votre lit"
		var b := UITheme.button("Se relever %s" % respawn_where, "AccentButton")
		b.custom_minimum_size = Vector2(0, 52)
		b.pressed.connect(func() -> void:
			request_close()
			if Game.world:
				Game.world.respawn())
		_info.add_child(b)
		var m := UITheme.button("Quitter vers le menu principal")
		m.pressed.connect(_to_menu)
		_info.add_child(m)


func _to_menu() -> void:
	get_tree().paused = false
	Game.end_session()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
