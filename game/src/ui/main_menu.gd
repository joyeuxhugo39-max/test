extends Node3D
## Menu principal : décor 3D vivant (lisière de forêt au crépuscule, feu de
## camp, survivant, silhouettes d'infectés dans la brume) et interface :
## continuer, nouvelle partie (nom, mode, emplacement), charger / supprimer
## une sauvegarde, rejoindre la partie d'un ami, paramètres, quitter.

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
var _title_box: VBoxContainer
var _side_tween: Tween
var _busy := false

# Nouvelle partie
var _new_mode := "survival"
var _new_slot := 1
var _name_edit: LineEdit
var _mode_cards: Dictionary = {}
var _slot_buttons: Array = []
var _new_warning: Label

# Rejoindre
var _join_name: LineEdit
var _join_invite: TextEdit
var _join_answer: TextEdit
var _join_ip: LineEdit
var _join_status: Label
var _join_busy := false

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
	_intro()


## Entrée en scène : titre, puis boutons qui glissent l'un après l'autre.
func _intro() -> void:
	var items: Array = [_title_box]
	for b in _menu.get_children():
		items.append(b)
	var tw := create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	for i in items.size():
		var c: Control = items[i]
		c.modulate.a = 0.0
		var delay := 0.35 + i * 0.07 + (0.25 if i > 0 else 0.0)
		tw.tween_property(c, "modulate:a", 1.0, 0.5).set_delay(delay)
	# Les boutons sont placés par leur conteneur : on anime un décalage de marge.
	for i in range(1, items.size()):
		var b: Button = items[i]
		var sb := (b.get_theme_stylebox("normal") as StyleBoxFlat).duplicate() as StyleBoxFlat
		b.add_theme_stylebox_override("normal", sb)
		var base := sb.content_margin_left
		sb.content_margin_left = base + 40.0
		tw.tween_property(sb, "content_margin_left", base, 0.55).set_delay(0.6 + i * 0.07)


## Cendres qui dérivent devant le décor.
func _build_ash() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 90
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(1100, 650)
	p.position = Vector2(900, 700)
	p.direction = Vector2(0.35, -1.0)
	p.spread = 25.0
	p.gravity = Vector2(14, -6)
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 95.0
	p.angular_velocity_min = -60.0
	p.angular_velocity_max = 60.0
	p.scale_amount_min = 2.0
	p.scale_amount_max = 5.0
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.45, 0.0))
	g.add_point(0.15, Color(1.0, 0.72, 0.42, 0.8))
	g.add_point(0.6, Color(0.85, 0.82, 0.78, 0.5))
	g.set_color(g.get_point_count() - 1, Color(0.8, 0.8, 0.8, 0.0))
	p.color_ramp = g
	return p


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
	_fire_light.shadow_enabled = Settings.graphics("shadows") >= 2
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
	_ui.add_child(_build_ash())
	_ui.move_child(_ui.get_child(_ui.get_child_count() - 1), 1)
	_title_box = VBoxContainer.new()
	_title_box.add_theme_constant_override("separation", 6)
	left.add_child(_title_box)
	var title := UITheme.label("CENDRES", "TitleLabel")
	title.add_theme_font_size_override("font_size", 112)
	title.add_theme_constant_override("outline_size", 14)
	title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.35))
	_title_box.add_child(title)
	var rule := HBoxContainer.new()
	rule.add_theme_constant_override("separation", 12)
	_title_box.add_child(rule)
	var line := ColorRect.new()
	line.color = UITheme.ACCENT
	line.custom_minimum_size = Vector2(64, 3)
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	rule.add_child(line)
	var tag := UITheme.label("SURVIE  ·  COOPÉRATION  ·  RECONSTRUCTION", "SmallLabel")
	tag.add_theme_color_override("font_color", UITheme.ACCENT)
	tag.add_theme_font_override("font", UITheme.font_bold)
	rule.add_child(tag)
	var subtitle := UITheme.label("Ce qui reste du monde vous appartient… si vous survivez.", "NoteLabel")
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_box.add_child(subtitle)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 60)
	left.add_child(gap)
	_menu = VBoxContainer.new()
	_menu.add_theme_constant_override("separation", 8)
	left.add_child(_menu)
	_continue_button = _menu_button("Continuer", _on_continue)
	_menu_button("Nouvelle partie", _show_new_game)
	_menu_button("Charger une partie", _show_load)
	_menu_button("Rejoindre une partie", _show_join)
	_menu_button("Paramètres", _show_settings)
	if not OS.has_feature("web"):
		_menu_button("Quitter", _on_quit)
	var filler := Control.new()
	filler.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(filler)
	var version := UITheme.label("Version 0.1%s  ·  Godot %s  ·  Fait de code, de bruit et de cendres" % [_build_label(), Engine.get_version_info()["string"]], "SmallLabel")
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
	# Contenu plus large que prévu (paramètres) : le panneau s'élargit vers la gauche.
	_side.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_side.offset_top = -400
	_side.offset_bottom = 400
	UITheme.add_corner_frame(_side, UITheme.ACCENT_DIM, 18.0, 3.0)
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
	var esc := UITheme.keycap(Settings.action_label("pause"), 14)
	esc.modulate.a = 0.75
	head.add_child(esc)
	var close := UITheme.button("Fermer")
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
	Net.join_result.connect(_on_join_result)
	# Retour au menu après une session interrompue (hôte parti, connexion perdue).
	if Net.last_message != "":
		_show_join()
		_set_join_status(Net.last_message, "bad")
		Net.last_message = ""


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
	if not _side.visible:
		if _side_tween:
			_side_tween.kill()
		_side.modulate.a = 0.0
		var base := -110.0
		_side.offset_right = base + 40.0
		_side.offset_left = -860.0 + 40.0
		_side_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_side_tween.tween_property(_side, "modulate:a", 1.0, 0.2)
		_side_tween.tween_property(_side, "offset_right", base, 0.25)
		_side_tween.tween_property(_side, "offset_left", -860.0, 0.25)
	_side.visible = true
	Audio.ui("ui_open")


func _close_side() -> void:
	# Fermer « Rejoindre » abandonne une connexion en préparation.
	if Net.is_guest() and not Game.active:
		Net.leave()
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


# --- Rejoindre une partie (multijoueur) ------------------------------------------------------------

func _join_text(t: String, variation: String = "") -> Label:
	var l := UITheme.label(t, variation)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side_body.add_child(l)
	return l


func _show_join() -> void:
	if Net.is_active():
		Net.leave()
	_join_busy = false
	_open_side("Rejoindre une partie")
	_join_text("Rejoignez la partie d'un ami avec votre survivant coop. Votre ami ouvre sa partie depuis le menu Pause > Multijoueur (touche %s) et vous envoie un code d'invitation." % Settings.action_label("multiplayer"), "SmallLabel")
	_side_body.add_child(UITheme.label("VOTRE SURVIVANT COOP", "SubHeaderLabel"))
	var saved := SaveSystem.load_coop_character()
	_join_name = LineEdit.new()
	_join_name.max_length = 16
	_join_name.custom_minimum_size = Vector2(0, 46)
	_join_name.text = str(saved.get("name", "Survivant"))
	_side_body.add_child(_join_name)
	if saved.is_empty():
		_join_text("Nouveau survivant : il commence avec l'équipement de départ et sera enregistré sur cet appareil.", "SmallLabel")
	else:
		_join_text("Niveau %d  ·  enregistré le %s. Il garde son inventaire et sa progression d'une partie à l'autre." % [int(saved.get("level", 1)), str(saved.get("saved_at", "")).replace("T", " à ")], "SmallLabel")

	_side_body.add_child(UITheme.label("PAR CODE D'INVITATION", "SubHeaderLabel"))
	if Net.webrtc_available():
		_join_text("1. Collez le code d'invitation reçu de l'hôte :", "SmallLabel")
		_join_invite = TextEdit.new()
		_join_invite.custom_minimum_size = Vector2(0, 90)
		_join_invite.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		_join_invite.placeholder_text = "CENDRES-…"
		_side_body.add_child(_join_invite)
		var prep := UITheme.button("Préparer mon code de réponse", "AccentButton")
		prep.custom_minimum_size = Vector2(0, 50)
		prep.pressed.connect(_prepare_answer.bind(prep))
		_side_body.add_child(prep)
		_join_text("2. Renvoyez ce code de réponse à l'hôte ; la partie se lance dès qu'il l'a validé :", "SmallLabel")
		_join_answer = TextEdit.new()
		_join_answer.custom_minimum_size = Vector2(0, 90)
		_join_answer.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
		_join_answer.editable = false
		_join_answer.placeholder_text = "Le code de réponse apparaîtra ici."
		_side_body.add_child(_join_answer)
		var copy := UITheme.button("Copier le code de réponse")
		copy.pressed.connect(func() -> void:
			if _join_answer.text != "":
				DisplayServer.clipboard_set(_join_answer.text)
				_set_join_status("Code de réponse copié. Envoyez-le à l'hôte, puis patientez ici.", "good"))
		_side_body.add_child(copy)
	else:
		_join_text("Les codes d'invitation fonctionnent dans la version navigateur du jeu (lien sur la page GitHub du projet). Sur PC, rejoignez par adresse IP.", "NoteLabel")

	if Net.enet_available():
		_side_body.add_child(UITheme.label("PAR ADRESSE IP", "SubHeaderLabel"))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_side_body.add_child(row)
		_join_ip = LineEdit.new()
		_join_ip.placeholder_text = "ex. 192.168.1.20  (port %d par défaut)" % Net.PORT
		_join_ip.custom_minimum_size = Vector2(0, 46)
		_join_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_join_ip.text_submitted.connect(func(_t: String) -> void: _join_by_ip())
		row.add_child(_join_ip)
		var go := UITheme.button("Se connecter", "AccentButton")
		go.pressed.connect(_join_by_ip)
		row.add_child(go)
	_join_status = UITheme.label("", "SmallLabel")
	_join_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_side_body.add_child(_join_status)


func _set_join_status(t: String, kind: String) -> void:
	if not is_instance_valid(_join_status):
		return
	_join_status.text = t
	match kind:
		"good":
			_join_status.add_theme_color_override("font_color", UITheme.GOOD)
		"bad":
			_join_status.add_theme_color_override("font_color", UITheme.BAD)
		_:
			_join_status.remove_theme_color_override("font_color")


func _prepare_answer(button: Button) -> void:
	if _join_busy:
		return
	_join_busy = true
	button.disabled = true
	_set_join_status("Lecture de l'invitation et recherche des adresses réseau…", "")
	var res: Dictionary = await Net.join_webrtc(_join_invite.text, _join_name.text)
	_join_busy = false
	if not is_instance_valid(button):
		return
	button.disabled = false
	if res.has("error"):
		_set_join_status(str(res["error"]), "bad")
		Audio.ui("ui_error")
		return
	_join_answer.text = str(res["code"])
	DisplayServer.clipboard_set(_join_answer.text)
	var host_name := str(res.get("host", ""))
	_set_join_status("Code de réponse copié dans le presse-papiers. Envoyez-le à %s, puis patientez : la partie se lancera automatiquement." % (host_name if host_name != "" else "l'hôte"), "good")


func _join_by_ip() -> void:
	if _join_ip == null or _join_busy:
		return
	var err := Net.join_enet(_join_ip.text, _join_name.text)
	if err != "":
		_set_join_status(err, "bad")
		Audio.ui("ui_error")
		return
	_set_join_status("Connexion à %s…" % _join_ip.text.strip_edges(), "")


func _on_join_result(ok: bool, message: String) -> void:
	if ok:
		_set_join_status("Connecté ! Chargement de la partie…", "good")
		_busy = true
		Audio.stop_music(0.6)
	else:
		_set_join_status(message, "bad")
		Audio.ui("ui_error")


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


## Version en ligne : date et identifiant de la mise à jour, inscrits dans la page
## par tools/web_release.py (vide ailleurs).
func _build_label() -> String:
	if not OS.has_feature("web"):
		return ""
	var b: Variant = JavaScriptBridge.eval("window.CENDRES_BUILD || ''", true)
	return "  ·  %s" % str(b) if b is String and str(b) != "" else ""
