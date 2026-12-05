class_name SettingsPanel
extends VBoxContainer
## Paramètres (affichage, graphismes, audio, jeu, commandes), partagés par le
## menu principal et le menu pause. Chaque modification est appliquée et
## enregistrée immédiatement (user://settings.cfg).

var _pages: Dictionary = {}
var _content: PanelContainer
var _waiting_action := ""
var _bind_buttons: Dictionary = {}


func _ready() -> void:
	add_theme_constant_override("separation", 10)
	custom_minimum_size = Vector2(820, 560)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	add_child(tabs)
	_content = PanelContainer.new()
	_content.theme_type_variation = "InsetPanel"
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(_content)
	var group := ButtonGroup.new()
	var first := true
	for page in [["display", "Affichage"], ["graphics", "Graphismes"], ["audio", "Audio"], ["game", "Jeu"], ["controls", "Commandes"]]:
		var b := UITheme.button(page[1], "TabToggle")
		b.toggle_mode = true
		b.button_group = group
		b.button_pressed = first
		b.pressed.connect(_show_page.bind(page[0]))
		tabs.add_child(b)
		first = false
	var footer := HBoxContainer.new()
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(spacer)
	var reset := UITheme.button("Rétablir les valeurs par défaut")
	reset.pressed.connect(func() -> void:
		Settings.reset_to_defaults()
		Settings.save_settings()
		Audio.apply_volumes()
		_pages.clear()
		_show_page("display"))
	footer.add_child(reset)
	add_child(footer)
	_show_page("display")


func _show_page(id: String) -> void:
	for c in _content.get_children():
		_content.remove_child(c)
	if not _pages.has(id):
		_pages[id] = _build_page(id)
	_content.add_child(_pages[id])


func _build_page(id: String) -> Control:
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	match id:
		"display":
			if OS.has_feature("web"):
				var note := UITheme.label("Version navigateur : la taille de l'image suit celle de la page. Plein écran avec la touche F11 du navigateur.", "SmallLabel")
				note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				v.add_child(note)
			else:
				_option(v, "Mode d'affichage", Settings.WINDOW_MODES, "display", "window_mode", true)
				var res_names: Array = []
				for r in Settings.RESOLUTIONS:
					res_names.append("%d × %d" % [r.x, r.y])
				_option(v, "Résolution (fenêtré)", res_names, "display", "resolution", true)
				_check(v, "Synchronisation verticale", "display", "vsync", true)
			var fps_names: Array = []
			for f in Settings.FPS_LIMITS:
				fps_names.append("Illimitée" if f == 0 else "%d i/s" % f)
			_option(v, "Images par seconde max.", fps_names, "display", "max_fps", true)
			v.add_child(UITheme.label("F11 bascule rapidement entre fenêtré et plein écran.", "SmallLabel"))
		"graphics":
			_build_graphics(v)
		"audio":
			for k in [["master", "Volume général"], ["music", "Musique"], ["sfx", "Effets sonores"], ["ambience", "Ambiance"]]:
				_slider(v, k[1], "audio", k[0], 0.0, 1.0, 0.05, false, "%d %%", 100.0, true)
		"game":
			_check(v, "Tremblements de caméra", "game", "camera_shake", false)
			_check(v, "Afficher les gains et les dégâts", "game", "damage_numbers", false)
			_check(v, "Aide-mémoire des touches à l'écran", "game", "show_tutorial", false)
		"controls":
			v.add_child(UITheme.label("Cliquez sur une touche puis appuyez sur la nouvelle touche (Échap pour annuler). Les touches sont physiques : ZQSD sur un clavier AZERTY.", "SmallLabel"))
			(v.get_child(0) as Label).autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			for action in Settings.REBINDABLE:
				var row := HBoxContainer.new()
				var l := UITheme.label(Settings.ACTION_NAMES.get(action, action))
				l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				row.add_child(l)
				var b := UITheme.button(Settings.action_label(action))
				b.custom_minimum_size = Vector2(220, 0)
				b.pressed.connect(func() -> void:
					_waiting_action = action
					b.text = "…appuyez sur une touche…")
				row.add_child(b)
				_bind_buttons[action] = b
				v.add_child(row)
			v.add_child(UITheme.label("Fixes : clic gauche attaquer/récolter, clic droit viser, 1-6 ceinture, molette zoom, Échap pause, F12 capture.", "SmallLabel"))
	return scroll


func _build_graphics(v: VBoxContainer) -> void:
	var presets := _choice(v, "Préréglage", Settings.QUALITY_NAMES, Settings.quality(), func(i: int) -> void:
		if i < Settings.PRESETS.size():
			Settings.apply_preset(i)
			Settings.save_settings()
			_rebuild.call_deferred("graphics"))
	presets.set_item_disabled(Settings.CUSTOM_QUALITY, true)
	var hint := UITheme.label("Faible : petites configurations. Moyen : conseillé dans le navigateur. Élevé et Ultra : cartes graphiques plus puissantes.", "SmallLabel")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(hint)
	v.add_child(UITheme.separator())
	for key in Settings.GRAPHICS_OPTIONS:
		var opt: Dictionary = Settings.GRAPHICS_OPTIONS[key]
		_choice(v, str(opt["name"]), opt["choices"], Settings.graphics(key), func(i: int) -> void:
			Settings.set_graphics(key, i)
			Settings.save_settings()
			presets.selected = Settings.quality())
	_slider(v, "Échelle de rendu 3D", "graphics", "render_scale", 0.5, 1.0, 0.05, true, "%d %%", 100.0)
	_slider(v, "Luminosité", "graphics", "brightness", 0.7, 1.4, 0.05, false, "%d %%", 100.0)
	var note := UITheme.label("La végétation et la distance d'affichage s'appliquent au prochain chargement de zone.", "SmallLabel")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(note)
	v.add_child(UITheme.separator())
	_check(v, "Afficher les performances (%s)" % Settings.action_label("performance_overlay"), "game", "show_performance", false)
	if Game.active:
		v.add_child(UITheme.label("Le banc d'essai se lance depuis le menu principal.", "SmallLabel"))
	else:
		var bench := UITheme.button("Lancer le banc d'essai (environ 1 minute)")
		bench.tooltip_text = "Parcourt trois zones puis un combat, mesure les images par seconde et affiche un rapport. Vos parties ne sont pas modifiées."
		bench.pressed.connect(func() -> void: Perf.start_benchmark())
		v.add_child(bench)


## Liste déroulante reliée à un rappel (réglages qui ne sont pas une simple valeur).
func _choice(parent: Control, label_text: String, choices: Array, selected: int, on_select: Callable) -> OptionButton:
	var row := _row(parent, label_text)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(320, 0)
	ob.focus_mode = Control.FOCUS_NONE
	for c in choices:
		ob.add_item(str(c))
	ob.selected = selected
	ob.item_selected.connect(func(i: int) -> void:
		on_select.call(i)
		Audio.ui("ui_click"))
	row.add_child(ob)
	return ob


func _rebuild(id: String) -> void:
	if _pages.has(id):
		var old: Control = _pages[id]
		_pages.erase(id)
		if old.get_parent():
			old.get_parent().remove_child(old)
		old.queue_free()
	_show_page(id)


func _input(event: InputEvent) -> void:
	if _waiting_action == "" or not is_visible_in_tree():
		return
	var code := 0
	if event is InputEventKey and event.pressed:
		if event.physical_keycode == KEY_ESCAPE:
			_finish_rebind()
			get_viewport().set_input_as_handled()
			return
		code = event.physical_keycode
	elif event is InputEventMouseButton and event.pressed and event.button_index in [MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_XBUTTON1, MOUSE_BUTTON_XBUTTON2]:
		code = event.button_index
	if code != 0:
		Settings.rebind(_waiting_action, code)
		_finish_rebind()
		get_viewport().set_input_as_handled()


func _finish_rebind() -> void:
	_waiting_action = ""
	for action in _bind_buttons:
		_bind_buttons[action].text = Settings.action_label(action)


func _row(parent: Control, label_text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := UITheme.label(label_text)
	l.custom_minimum_size = Vector2(320, 0)
	row.add_child(l)
	parent.add_child(row)
	return row


func _option(parent: Control, label_text: String, choices: Array, section: String, key: String, display: bool) -> void:
	var row := _row(parent, label_text)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(320, 0)
	ob.focus_mode = Control.FOCUS_NONE
	for c in choices:
		ob.add_item(str(c))
	ob.selected = int(Settings.get_value(section, key))
	ob.item_selected.connect(func(i: int) -> void:
		Settings.set_value(section, key, i)
		if display:
			Settings.apply_display()
		Settings.save_settings()
		Audio.ui("ui_click"))
	row.add_child(ob)


func _check(parent: Control, label_text: String, section: String, key: String, display: bool) -> void:
	var cb := CheckBox.new()
	cb.text = label_text
	cb.focus_mode = Control.FOCUS_NONE
	cb.button_pressed = bool(Settings.get_value(section, key))
	cb.toggled.connect(func(on: bool) -> void:
		Settings.set_value(section, key, on)
		if display:
			Settings.apply_display()
		Settings.save_settings()
		Audio.ui("ui_click"))
	parent.add_child(cb)


func _slider(parent: Control, label_text: String, section: String, key: String, min_v: float, max_v: float, step: float, display: bool, fmt: String, mult: float, audio := false) -> void:
	var row := _row(parent, label_text)
	var s := HSlider.new()
	s.min_value = min_v
	s.max_value = max_v
	s.step = step
	s.value = float(Settings.get_value(section, key))
	s.custom_minimum_size = Vector2(320, 24)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	s.focus_mode = Control.FOCUS_NONE
	row.add_child(s)
	var val := UITheme.label(fmt % int(round(s.value * mult)))
	val.custom_minimum_size = Vector2(70, 0)
	row.add_child(val)
	s.value_changed.connect(func(x: float) -> void:
		val.text = fmt % int(round(x * mult))
		Settings.set_value(section, key, x)
		if display:
			Settings.apply_display()
		if audio:
			Audio.apply_volumes())
	s.drag_ended.connect(func(_changed: bool) -> void:
		Settings.save_settings()
		if audio:
			Audio.ui("ui_click"))
