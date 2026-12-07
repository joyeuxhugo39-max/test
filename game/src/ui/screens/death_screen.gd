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
	layout = "center"


func build() -> void:
	_title_label.add_theme_color_override("font_color", Color("d45a47"))
	_title_label.add_theme_font_size_override("font_size", 104)
	_info = VBoxContainer.new()
	_info.add_theme_constant_override("separation", 14)
	_info.custom_minimum_size = Vector2(720, 0)
	body.add_child(_info)
	# Pas de fermeture : il faut choisir une issue (touche et bouton masqués).
	for i in range(1, header.get_child_count()):
		header.get_child(i).visible = false


func on_open() -> void:
	for c in _info.get_children():
		c.queue_free()
	var cause_l := UITheme.label(cause if cause != "" else "Mort", "NoteLabel", HORIZONTAL_ALIGNMENT_CENTER)
	cause_l.add_theme_font_size_override("font_size", 28)
	cause_l.add_theme_color_override("font_color", UITheme.TEXT)
	_info.add_child(cause_l)
	var where := UITheme.label("%s  ·  %s" % [Game.time_string().to_upper(), str(Database.get_zone(Game.current_zone).get("name", "")).to_upper()], "CapsLabel", HORIZONTAL_ALIGNMENT_CENTER)
	where.add_theme_color_override("font_color", UITheme.BRASS)
	_info.add_child(where)
	# Bilan de la vie écoulée : quatre chiffres.
	var c := Game.player.counters
	var stats := HBoxContainer.new()
	stats.alignment = BoxContainer.ALIGNMENT_CENTER
	stats.add_theme_constant_override("separation", 0)
	_info.add_child(stats)
	var entries := [
		[str(Game.player.progression.level), "NIVEAU"],
		[str(int(c.get("kills", 0))), "ENNEMIS ABATTUS"],
		[str(int(c.get("crafted", 0))), "OBJETS FABRIQUÉS"],
		["%.1f" % (float(c.get("distance", 0.0)) / 1000.0), "KM PARCOURUS"],
	]
	for i in entries.size():
		if i > 0:
			var bar := ColorRect.new()
			bar.color = Color(UITheme.BORDER_LIGHT, 0.5)
			bar.custom_minimum_size = Vector2(1, 0)
			stats.add_child(bar)
		var cell := VBoxContainer.new()
		cell.custom_minimum_size = Vector2(170, 0)
		cell.add_theme_constant_override("separation", -4)
		stats.add_child(cell)
		var n := UITheme.label(entries[i][0], "", HORIZONTAL_ALIGNMENT_CENTER)
		n.add_theme_font_override("font", UITheme.font_title)
		n.add_theme_font_size_override("font_size", 48)
		cell.add_child(n)
		var l := UITheme.label(entries[i][1], "CapsLabel", HORIZONTAL_ALIGNMENT_CENTER)
		l.add_theme_font_size_override("font_size", 13)
		cell.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	_info.add_child(gap)
	var note_text := "Mode Extrême : cette partie est terminée et sa sauvegarde a été effacée." if Game.mode == "hardcore" else \
		"Votre inventaire est resté dans un sac à l'endroit de votre mort. Votre équipement porté et votre progression sont conservés. Retournez le chercher avant qu'il ne disparaisse (2 jours)."
	var t := UITheme.label(note_text, "NoteLabel", HORIZONTAL_ALIGNMENT_CENTER)
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	_info.add_child(t)
	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 8)
	buttons.custom_minimum_size = Vector2(420, 0)
	buttons.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_info.add_child(buttons)
	if Game.mode == "hardcore":
		var b := UITheme.button("Retour au menu principal", "AccentButton")
		b.custom_minimum_size = Vector2(0, 54)
		b.pressed.connect(_to_menu)
		buttons.add_child(b)
	else:
		var respawn_where := "au refuge"
		if not Game.respawn_point.is_empty():
			respawn_where = "à votre lit"
		var b := UITheme.button("Se relever %s" % respawn_where, "AccentButton")
		b.custom_minimum_size = Vector2(0, 54)
		b.pressed.connect(func() -> void:
			request_close()
			if Game.world:
				Game.world.respawn())
		buttons.add_child(b)
		var m := UITheme.button("Quitter vers le menu principal")
		m.custom_minimum_size = Vector2(0, 44)
		m.pressed.connect(_to_menu)
		buttons.add_child(m)


func _to_menu() -> void:
	get_tree().paused = false
	Game.end_session()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
