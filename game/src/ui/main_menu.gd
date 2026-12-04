extends Node3D
## Menu principal : décor 3D vivant (lisière de forêt au crépuscule, feu de
## camp, survivant, silhouettes d'infectés dans la brume) et interface :
## continuer, nouvelle partie (nom, mode, emplacement), charger / supprimer
## une sauvegarde, paramètres, quitter.

const GAME_SCENE := "res://scenes/game.tscn"
const MODES := {
	"survival": {
		"name": "Survie",
		"desc": "À la mort, vous vous relevez au refuge ou à votre lit. Vos affaires restent dans un sac sur le lieu de la mort : allez les récupérer.",
	},
	"hardcore": {
		"name": "Extrême",
		"desc": "Une seule vie. La mort est définitive : la sauvegarde est effacée. Les ennemis ne pardonnent aucune erreur.",
	},
}

var _ui: Control
var _menu: VBoxContainer
var _side: PanelContainer
var _side_body: VBoxContainer
var _side_title: Label
var _fade: ColorRect
var _continue_button: Button
var _busy := false

# Nouvelle partie
var _new_mode := "survival"
var _new_slot := 1
var _name_edit: LineEdit
var _mode_cards: Dictionary = {}
var _slot_buttons: Array = []
var _new_warning: Label

# Décor
var _camera: Camera3D
var _fire_light: OmniLight3D
var _walkers: Array = []
var _center := Vector3.ZERO
var _time := 0.0
var _ember_t := 0.0
var _zone: Zone


func _ready() -> void:
	get_tree().paused = false
	Input.set_custom_mouse_cursor(null)
	_build_backdrop()
	_build_ui()
	Audio.play_music("music_menu", 2.5)
	Audio.play_ambience("amb_wind", 2.5)
	_fade_to(0.0, 1.2)


# --- Décor 3D ----------------------------------------------------------------------------

func _build_backdrop() -> void:
	var dn := DayNight.new()
	dn.forced_hour = 19.7
	add_child(dn)
	# Zone de forêt générée à partir d'une graine fixe : le décor est toujours le même.
	var saved_states := Game.zone_states
	var saved_seed := Game.world_seed
	Game.world_seed = 20261204
	Game.zone_states = {}
	_zone = ZoneBuilder.build("forest")
	Game.zone_states = saved_states
	Game.world_seed = saved_seed
	add_child(_zone)
	dn.zone_fog_density = 0.01
	_center = _zone.spawn_point + Vector3(0, 0, -4)
	# Feu de camp et survivant.
	var fire := ModelFactory.instantiate("campfire")
	fire.position = _center
	add_child(fire)
	_fire_light = OmniLight3D.new()
	_fire_light.light_color = Color("ff9a48")
	_fire_light.omni_range = 9.0
	_fire_light.light_energy = 2.4
	_fire_light.shadow_enabled = true
	_fire_light.position = _center + Vector3(0, 0.8, 0)
	add_child(_fire_light)
	var flames := Effects.make_fire(1.1)
	flames.position = _center + Vector3(0, 0.2, 0)
	add_child(flames)
	var survivor := HumanoidModel.new()
	survivor.shirt_color = Color("5a4a36")
	survivor.pants_color = Color("3a3a36")
	survivor.sneaking = true
	add_child(survivor)
	survivor.position = _center + Vector3(-1.4, 0, 0.6)
	survivor.rotation.y = atan2(1.4, -0.6) + PI
	var tent := ModelFactory.instantiate("tent")
	tent.position = _center + Vector3(2.6, 0, -1.8)
	tent.rotation.y = -0.5
	add_child(tent)
	var crate := ModelFactory.instantiate("crate")
	crate.position = _center + Vector3(1.6, 0, 1.0)
	add_child(crate)
	# Silhouettes d'infectés qui errent dans la brume.
	for i in 4:
		var z := HumanoidModel.new()
		z.style = HumanoidModel.Style.ZOMBIE
		z.skin_color = Color("6f7a62")
		z.shirt_color = Color(["4d4a3f", "5e2f2a", "3e4a32", "4a4a48"][i])
		z.hunch = 16.0
		z.limp = 0.4
		add_child(z)
		var angle := -0.9 + i * 0.55
		var radius := 15.0 + i * 2.5
		z.position = _center + Vector3(sin(angle) * radius, 0, -cos(angle) * radius)
		_walkers.append([z, angle, radius, 0.012 + i * 0.004])
	_camera = Camera3D.new()
	_camera.fov = 42
	_camera.far = 300
	add_child(_camera)
	_update_camera(0.0)


func _process(delta: float) -> void:
	_time += delta
	_update_camera(delta)
	if _fire_light:
		_fire_light.light_energy = 2.2 + sin(_time * 11.0) * 0.25 + sin(_time * 23.0) * 0.15
	_ember_t -= delta
	if _ember_t <= 0.0 and _zone:
		_ember_t = 0.35
		Effects.burst(_zone.effects_root, _center + Vector3(0, 0.5, 0), "embers", 3)
	for w in _walkers:
		var z: HumanoidModel = w[0]
		w[1] += w[3] * delta
		var p := _center + Vector3(sin(w[1]) * w[2], 0, -cos(w[1]) * w[2])
		var v := (p - z.position) / maxf(delta, 0.001)
		z.position = p
		z.move_velocity = v
		if v.length() > 0.01:
			z.rotation.y = atan2(-v.x, -v.z)


func _update_camera(_delta: float) -> void:
	if _camera == null:
		return
	var a := 0.35 + sin(_time * 0.05) * 0.25
	var pos := _center + Vector3(sin(a) * 9.0, 3.2 + sin(_time * 0.11) * 0.3, cos(a) * 9.0)
	_camera.position = pos
	_camera.look_at(_center + Vector3(-1.5, 1.2, 0))


# --- Interface ---------------------------------------------------------------------------

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	_ui = Control.new()
	_ui.theme = UITheme.theme
	layer.add_child(_ui)
	_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Assombrissement à gauche pour la lisibilité.
	var shade := TextureRect.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, 0.82))
	grad.set_color(1, Color(0, 0, 0, 0.0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill_to = Vector2(1, 0)
	gt.width = 256
	gt.height = 4
	shade.texture = gt
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(shade)
	shade.anchor_bottom = 1.0
	shade.anchor_right = 0.55
	shade.offset_right = 0
	shade.offset_bottom = 0

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 6)
	_ui.add_child(left)
	left.anchor_top = 0.0
	left.anchor_bottom = 1.0
	left.offset_left = 110
	left.offset_top = 120
	left.offset_right = 110 + 520
	left.offset_bottom = -60
	var title := UITheme.label("CENDRES", "TitleLabel")
	title.add_theme_font_size_override("font_size", 112)
	left.add_child(title)
	var subtitle := UITheme.label("Ce qui reste du monde vous appartient… si vous survivez.", "NoteLabel")
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(subtitle)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 60)
	left.add_child(gap)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 8)
	left.add_child(_menu)
	_continue_button = _menu_button("Continuer", _on_continue)
	_menu_button("Nouvelle partie", _show_new_game)
	_menu_button("Charger une partie", _show_load)
	_menu_button("Paramètres", _show_settings)
	_menu_button("Quitter", _on_quit)
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(filler)
	var version := UITheme.label("Version 0.1  ·  Godot %s  ·  Fait de code, de bruit et de cendres" % Engine.get_version_info()["string"], "SmallLabel")
	version.modulate = Color(1, 1, 1, 0.55)
	left.add_child(version)
	_refresh_continue()

	_side = PanelContainer.new()
	_side.visible = false
	_ui.add_child(_side)
	_side.anchor_left = 1.0
	_side.anchor_right = 1.0
	_side.anchor_top = 0.5
	_side.anchor_bottom = 0.5
	_side.offset_left = -860
	_side.offset_right = -110
	_side.offset_top = -400
	_side.offset_bottom = 400
	var margin := MarginContainer.new()
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 22)
	_side.add_child(margin)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	margin.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	_side_title = UITheme.label("", "ScreenTitleLabel")
	_side_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(_side_title)
	var close := UITheme.button("✕  Fermer")
	close.pressed.connect(_close_side)
	head.add_child(close)
	v.add_child(UITheme.separator())
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	_side_body = VBoxContainer.new()
	_side_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_side_body.add_theme_constant_override("separation", 12)
	scroll.add_child(_side_body)

	_fade = ColorRect.new()
	_fade.color = Color.BLACK
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(_fade)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func _menu_button(text: String, cb: Callable) -> Button:
	var b := UITheme.button(text, "MenuButtonLarge")
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(420, 0)
	b.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	b.pressed.connect(cb)
	_menu.add_child(b)
	return b


func _refresh_continue() -> void:
	var slot := SaveSystem.latest_slot()
	_continue_button.visible = slot > 0
	if slot > 0:
		var m := SaveSystem.slot_meta(slot)
		_continue_button.text = "Continuer  —  %s, jour %d" % [str(m.get("name", "Survivant")), int(m.get("day", 1))]


func _open_side(title_text: String) -> void:
	for c in _side_body.get_children():
		c.queue_free()
	_side_title.text = title_text
	_side.visible = true
	Audio.ui("ui_open")


func _close_side() -> void:
	if _side.visible:
		_side.visible = false
		Audio.ui("ui_close")
		_refresh_continue()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		_close_side()
		get_viewport().set_input_as_handled()


# --- Nouvelle partie -------------------------------------------------------------------------

func _show_new_game() -> void:
	_open_side("Nouvelle partie")
	_side_body.add_child(UITheme.label("NOM DU SURVIVANT", "SubHeaderLabel"))
	_name_edit = LineEdit.new()
	_name_edit.text = "Survivant"
	_name_edit.max_length = 20
	_name_edit.custom_minimum_size = Vector2(0, 48)
	_side_body.add_child(_name_edit)
	_side_body.add_child(UITheme.label("MODE DE JEU", "SubHeaderLabel"))
	var modes := HBoxContainer.new()
	modes.add_theme_constant_override("separation", 12)
	_side_body.add_child(modes)
	_mode_cards.clear()
	for id in MODES:
		var card := Button.new()
		card.toggle_mode = true
		card.custom_minimum_size = Vector2(0, 150)
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.focus_mode = Control.FOCUS_NONE
		var cv := VBoxContainer.new()
		cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 14)
		card.add_child(cv)
		var ct := UITheme.label(MODES[id]["name"], "HeaderLabel")
		ct.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(ct)
		var cd := UITheme.label(MODES[id]["desc"], "SmallLabel")
		cd.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cd.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cv.add_child(cd)
		card.pressed.connect(_select_mode.bind(id))
		modes.add_child(card)
		_mode_cards[id] = card
	_side_body.add_child(UITheme.label("EMPLACEMENT DE SAUVEGARDE", "SubHeaderLabel"))
	_slot_buttons.clear()
	_new_slot = -1
	for s in range(1, SaveSystem.SLOT_COUNT + 1):
		var b := UITheme.button("")
		b.toggle_mode = true
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 52)
		b.text = "Emplacement %d  —  %s" % [s, _slot_summary(s)]
		b.pressed.connect(_select_slot.bind(s))
		_side_body.add_child(b)
		_slot_buttons.append(b)
		if _new_slot < 0 and not SaveSystem.has_save(s):
			_new_slot = s
	if _new_slot < 0:
		_new_slot = 1
	_new_warning = UITheme.label("", "SmallLabel")
	_new_warning.add_theme_color_override("font_color", UITheme.WARN)
	_new_warning.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side_body.add_child(_new_warning)
	var start := UITheme.button("Commencer la partie", "AccentButton")
	start.custom_minimum_size = Vector2(0, 58)
	start.pressed.connect(_start_new_game)
	_side_body.add_child(start)
	_select_mode(_new_mode)
	_select_slot(_new_slot)


func _select_mode(id: String) -> void:
	_new_mode = id
	for k in _mode_cards:
		(_mode_cards[k] as Button).set_pressed_no_signal(k == id)


func _select_slot(s: int) -> void:
	_new_slot = s
	for i in _slot_buttons.size():
		(_slot_buttons[i] as Button).set_pressed_no_signal(i + 1 == s)
	_new_warning.text = "Attention : la sauvegarde existante de cet emplacement sera remplacée." if SaveSystem.has_save(s) else ""


func _slot_summary(s: int) -> String:
	if not SaveSystem.has_save(s):
		return "libre"
	var m := SaveSystem.slot_meta(s)
	if m.is_empty():
		return "sauvegarde illisible"
	return "%s, niv. %d, jour %d (%s)" % [str(m.get("name", "?")), int(m.get("level", 1)), int(m.get("day", 1)), MODES.get(str(m.get("mode", "survival")), MODES["survival"])["name"]]


func _start_new_game() -> void:
	if _busy:
		return
	var player_name := _name_edit.text.strip_edges()
	if player_name == "":
		player_name = "Survivant"
	SaveSystem.delete_save(_new_slot)
	Game.new_game(_new_slot, _new_mode, player_name)
	_launch()


# --- Chargement ------------------------------------------------------------------------------

func _show_load() -> void:
	_open_side("Charger une partie")
	var any := false
	for s in range(1, SaveSystem.SLOT_COUNT + 1):
		var row := PanelContainer.new()
		row.theme_type_variation = "InsetPanel"
		_side_body.add_child(row)
		var h := HBoxContainer.new()
		h.add_theme_constant_override("separation", 14)
		row.add_child(h)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(info)
		if not SaveSystem.has_save(s):
			info.add_child(UITheme.label("Emplacement %d" % s, "HeaderLabel"))
			info.add_child(UITheme.label("Vide", "SmallLabel"))
			continue
		any = true
		var m := SaveSystem.slot_meta(s)
		info.add_child(UITheme.label("%s  ·  niveau %d" % [str(m.get("name", "Survivant")), int(m.get("level", 1))], "HeaderLabel"))
		var mode_name: String = MODES.get(str(m.get("mode", "survival")), MODES["survival"])["name"]
		info.add_child(UITheme.label("%s  ·  %s  ·  mode %s" % [str(m.get("time", "")), str(m.get("zone", "")), mode_name], "SmallLabel"))
		info.add_child(UITheme.label("Temps de jeu %s  ·  enregistrée le %s" % [_format_time(float(m.get("play_time", 0.0))), str(m.get("saved_at", "")).replace("T", " à ")], "SmallLabel"))
		var load_b := UITheme.button("Charger", "AccentButton")
		load_b.custom_minimum_size = Vector2(130, 0)
		load_b.pressed.connect(_load_slot.bind(s))
		h.add_child(load_b)
		var del := UITheme.button("Supprimer")
		del.pressed.connect(_delete_slot.bind(s, del))
		h.add_child(del)
	if not any:
		_side_body.add_child(UITheme.label("Aucune sauvegarde pour l'instant. Commencez une nouvelle partie !", "NoteLabel"))


func _format_time(seconds: float) -> String:
	var minutes := int(seconds / 60.0)
	return "%d h %02d" % [minutes / 60, minutes % 60]


func _load_slot(s: int) -> void:
	if _busy:
		return
	if not SaveSystem.load_game(s):
		Audio.ui("ui_error")
		return
	_launch()


func _delete_slot(s: int, button: Button) -> void:
	if button.text != "Confirmer ?":
		button.text = "Confirmer ?"
		return
	SaveSystem.delete_save(s)
	Audio.ui("ui_drop")
	_show_load()


func _on_continue() -> void:
	var s := SaveSystem.latest_slot()
	if s > 0:
		_load_slot(s)


# --- Paramètres / quitter ----------------------------------------------------------------------

func _show_settings() -> void:
	_open_side("Paramètres")
	_side_body.add_child(SettingsPanel.new())


func _on_quit() -> void:
	if _busy:
		return
	_busy = true
	Audio.stop_music(0.6)
	await _fade_to(1.0, 0.6)
	get_tree().quit()


func _launch() -> void:
	_busy = true
	Audio.ui("ui_click")
	Audio.stop_music(1.0)
	await _fade_to(1.0, 0.7)
	get_tree().change_scene_to_file(GAME_SCENE)


func _fade_to(alpha: float, duration: float) -> void:
	if _fade == null:
		return
	var tw := create_tween()
	tw.tween_property(_fade, "color:a", alpha, duration)
	await tw.finished
