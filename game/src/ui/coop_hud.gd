class_name CoopHud
extends Control
## HUD multijoueur : liste des joueurs connectés (avec leur santé) et discussion.
## Invisible en solo. Touche T (ou Entrée) pour écrire, Entrée pour envoyer, Échap pour annuler.

const MAX_LINES := 7
const LINE_TIME := 14.0

var _players_panel: PanelContainer
var _players_box: VBoxContainer
var _chat_panel: VBoxContainer
var _lines: Array = []   ## [Label, temps restant]
var _input: LineEdit
var _refresh_t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_players_panel = PanelContainer.new()
	_players_panel.theme_type_variation = "SoftPanel"
	_players_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_players_panel)
	_players_panel.set_anchors_preset(Control.PRESET_CENTER_LEFT)
	_players_panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	_players_panel.offset_left = 22
	_players_panel.offset_top = -60
	_players_panel.offset_bottom = -60
	_players_box = VBoxContainer.new()
	_players_box.add_theme_constant_override("separation", 4)
	_players_panel.add_child(_players_box)

	_chat_panel = VBoxContainer.new()
	_chat_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chat_panel.add_theme_constant_override("separation", 2)
	add_child(_chat_panel)
	_chat_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_chat_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_chat_panel.offset_left = 24
	_chat_panel.offset_right = 24 + 620
	_chat_panel.offset_top = -200
	_chat_panel.offset_bottom = -200
	_input = LineEdit.new()
	_input.max_length = 160
	_input.placeholder_text = "Message aux autres joueurs (Entrée pour envoyer, Échap pour annuler)"
	_input.custom_minimum_size = Vector2(620, 44)
	_input.visible = false
	_input.text_submitted.connect(_on_submit)
	_input.gui_input.connect(_on_input_gui)
	_chat_panel.add_child(_input)

	Net.players_changed.connect(_refresh_players)
	Events.chat_message.connect(_on_chat)
	Net.peer_joined.connect(func(_id: int, n: String) -> void: _system_line("%s a rejoint la partie." % n))
	Net.peer_left.connect(func(_id: int, n: String) -> void: _system_line("%s a quitté la partie." % n))
	_refresh_players()


func is_typing() -> bool:
	return _input.visible


func _process(delta: float) -> void:
	visible = Net.is_active()
	if not visible:
		return
	_refresh_t -= delta
	if _refresh_t <= 0.0:
		_refresh_t = 0.5
		_refresh_players()
	for entry in _lines.duplicate():
		entry[1] -= delta
		var label: Control = entry[0]
		if _input.visible:
			label.modulate.a = 1.0
		else:
			label.modulate.a = clampf(entry[1] / 1.5, 0.0, 1.0)
		if entry[1] <= -60.0:
			_lines.erase(entry)
			label.queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if not Net.is_active() or _input.visible or not event.is_pressed() or event.is_echo():
		return
	if not event.is_action_pressed("chat"):
		return
	var ui: GameUI = get_parent().get_parent() as GameUI if get_parent() else null
	if ui and ui.current != null:
		return
	open_chat()
	get_viewport().set_input_as_handled()


func open_chat() -> void:
	_input.visible = true
	_input.text = ""
	_input.grab_focus()
	_set_player_blocked(true)


func _close_chat() -> void:
	_input.visible = false
	_input.release_focus()
	_set_player_blocked(false)


func _on_input_gui(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
		_close_chat()
		accept_event()


func _on_submit(text: String) -> void:
	Net.sync.send_chat(text)
	_close_chat()


func _set_player_blocked(on: bool) -> void:
	if Game.world is GameWorld and is_instance_valid(Game.world.player):
		var ui: GameUI = Game.world.ui
		if on or ui == null or ui.current == null:
			Game.world.player.input_blocked = on


func _on_chat(author: String, text: String) -> void:
	_add_line("[b]%s[/b] : %s" % [author.xml_escape(), text.xml_escape()])
	Audio.ui("ui_open")


func _system_line(text: String) -> void:
	_add_line("[color=#%s]%s[/color]" % [UITheme.color_hex(UITheme.TEXT_DIM), text.xml_escape()])


func _add_line(bbcode: String) -> void:
	var l := RichTextLabel.new()
	l.bbcode_enabled = true
	l.fit_content = true
	l.scroll_active = false
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.custom_minimum_size = Vector2(620, 0)
	l.add_theme_font_size_override("normal_font_size", 19)
	l.add_theme_font_size_override("bold_font_size", 19)
	l.add_theme_constant_override("outline_size", 6)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	l.text = bbcode
	_chat_panel.add_child(l)
	_chat_panel.move_child(_input, _chat_panel.get_child_count() - 1)
	_lines.append([l, LINE_TIME])
	while _lines.size() > MAX_LINES:
		var old: Array = _lines.pop_front()
		(old[0] as Node).queue_free()


func _refresh_players() -> void:
	_players_panel.visible = Net.is_active()
	if not Net.is_active():
		return
	for c in _players_box.get_children():
		c.queue_free()
	var head := UITheme.label("GROUPE  %d / %d" % [Net.players.size(), Net.MAX_PLAYERS], "SmallLabel")
	head.modulate = Color(1, 1, 1, 0.7)
	_players_box.add_child(head)
	var ids := Net.players.keys()
	ids.sort()
	for id in ids:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var name_l := UITheme.label(Net.player_name(int(id)) + ("  (hôte)" if int(id) == 1 else ""), "SmallLabel")
		name_l.custom_minimum_size = Vector2(150, 0)
		row.add_child(name_l)
		var ratio := 1.0
		var away := false
		if int(id) == Net.my_id():
			var st := Game.player.stats
			ratio = st.health / maxf(st.max_health, 1.0)
		else:
			var a: Variant = Net.sync.avatars.get(int(id))
			if a and is_instance_valid(a):
				ratio = a.health_ratio
				away = not a.visible
				if a.dead:
					ratio = 0.0
		var bar := UITheme.progress_bar(UITheme.HEALTH, 10.0)
		bar.custom_minimum_size = Vector2(110, 10)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.max_value = 1.0
		bar.value = ratio
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
		if away:
			var z := UITheme.label("ailleurs", "SmallLabel")
			z.modulate = Color(1, 1, 1, 0.6)
			row.add_child(z)
		_players_box.add_child(row)
