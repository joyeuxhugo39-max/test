class_name Hud
extends Control
## Interface en jeu : jauges de survie, effets actifs, ceinture, expérience,
## horloge, file de fabrication, invite d'interaction, barre d'action,
## notifications et bandeaux (niveau, zone).

const STATS := [
	["health", "stat_health", "Santé", UITheme.HEALTH],
	["hunger", "stat_hunger", "Faim", UITheme.HUNGER],
	["thirst", "stat_thirst", "Soif", UITheme.THIRST],
	["energy", "stat_energy", "Énergie", UITheme.ENERGY],
	["stamina", "stat_stamina", "Endurance", UITheme.STAMINA],
]
const MAX_NOTES := 7

var _bars: Dictionary = {}
var _values: Dictionary = {}
var _effects_row: HBoxContainer
var _effect_cache := ""
var _hotbar: InventoryGrid
var _weapon_label: Label
var _xp_bar: ProgressBar
var _level_label: Label
var _clock_icon: TextureRect
var _day_label: Label
var _time_label: Label
var _zone_label: Label
var _craft_box: VBoxContainer
var _notes: VBoxContainer
var _prompt: PanelContainer
var _prompt_key: Label
var _prompt_title: Label
var _prompt_text: Label
var _action_box: VBoxContainer
var _action_bar: ProgressBar
var _action_label: Label
var _banner: Label
var _banner_sub: Label
var _save_label: Label
var _hints: Label
var _player: Player


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_stats()
	_build_clock()
	_build_hotbar()
	_build_notes()
	_build_prompt()
	_build_action()
	_build_banner()
	_build_hints()
	Events.notify.connect(_on_notify)
	Events.item_received.connect(_on_item_received)
	Events.xp_gained.connect(_on_xp)
	Events.level_up.connect(_on_level_up)
	Events.zone_entered.connect(_on_zone_entered)
	Events.zone_discovered.connect(func(id: String) -> void: show_banner(str(Database.get_zone(id).get("name", id)), "Nouvelle zone découverte"))
	Events.item_crafted.connect(func(id: String, n: int) -> void: _on_notify("Fabriqué : %s%s" % [Database.item_name(id), " x%d" % n if n > 1 else ""], "good"))
	Events.new_day.connect(func(d: int) -> void: show_banner("JOUR %d" % d, "Un jour de plus à survivre"))
	SaveSystem.saved.connect(func(_slot: int) -> void: _flash_save())
	Game.player.inventory.changed.connect(_update_weapon_label)
	Settings.changed.connect(func() -> void: _hints.visible = bool(Settings.get_value("game", "show_tutorial")))


func bind_player(p: Player) -> void:
	_player = p
	p.action_progress.connect(_on_action_progress)
	p.held_item_changed.connect(_update_weapon_label)


# --- Construction ---------------------------------------------------------------------

## Ancre un contrôle sur un bord/coin de l'écran ; il grandit vers l'intérieur
## selon sa taille minimale.
func _anchor(c: Control, preset: Control.LayoutPreset, offset: Vector2, grow_h: Control.GrowDirection, grow_v: Control.GrowDirection) -> void:
	c.set_anchors_preset(preset)
	c.grow_horizontal = grow_h
	c.grow_vertical = grow_v
	c.offset_left = offset.x
	c.offset_right = offset.x
	c.offset_top = offset.y
	c.offset_bottom = offset.y


func _panel(variation: String = "SoftPanel") -> PanelContainer:
	var p := PanelContainer.new()
	p.theme_type_variation = variation
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _build_stats() -> void:
	var p := _panel()
	p.position = Vector2(22, 22)
	add_child(p)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	p.add_child(box)
	for st in STATS:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_PASS
		row.tooltip_text = st[2]
		var icon := UITheme.icon_rect(UITheme.ui_icon(st[1]), 26)
		row.add_child(icon)
		var bar := UITheme.progress_bar(st[3], 15.0)
		bar.custom_minimum_size = Vector2(230, 15)
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(bar)
		var val := UITheme.label("100", "SmallLabel")
		val.custom_minimum_size = Vector2(40, 0)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(val)
		box.add_child(row)
		_bars[st[0]] = bar
		_values[st[0]] = val
	_effects_row = HBoxContainer.new()
	_effects_row.add_theme_constant_override("separation", 6)
	_effects_row.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(_effects_row)


func _build_clock() -> void:
	var p := _panel()
	p.custom_minimum_size = Vector2(270, 0)
	add_child(p)
	_anchor(p, Control.PRESET_TOP_RIGHT, Vector2(-22, 22), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	p.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_clock_icon = UITheme.icon_rect(UITheme.ui_icon("sun"), 40)
	row.add_child(_clock_icon)
	var tb := VBoxContainer.new()
	tb.add_theme_constant_override("separation", -4)
	row.add_child(tb)
	_day_label = UITheme.label("JOUR 1", "AccentLabel")
	tb.add_child(_day_label)
	_time_label = UITheme.label("08:00", "HeaderLabel")
	tb.add_child(_time_label)
	_zone_label = UITheme.label("", "SmallLabel")
	box.add_child(_zone_label)
	_craft_box = VBoxContainer.new()
	_craft_box.add_theme_constant_override("separation", 3)
	box.add_child(_craft_box)


func _build_hotbar() -> void:
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 6)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	_anchor(holder, Control.PRESET_CENTER_BOTTOM, Vector2(0, -18), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_BEGIN)
	_action_box = VBoxContainer.new()
	_action_box.add_theme_constant_override("separation", 2)
	_action_box.modulate.a = 0.0
	holder.add_child(_action_box)
	_weapon_label = UITheme.label("", "AccentLabel", HORIZONTAL_ALIGNMENT_CENTER)
	holder.add_child(_weapon_label)
	_hotbar = InventoryGrid.new()
	_hotbar.show_hotkeys = true
	_hotbar.bind(Game.player.inventory, 0, PlayerData.HOTBAR_SIZE, 6, 76.0)
	_hotbar.slot_clicked.connect(func(slot: ItemSlot, button: int, _shift: bool) -> void:
		if _player and button == MOUSE_BUTTON_LEFT:
			_player.select_hotbar(slot.index)
		elif _player and button == MOUSE_BUTTON_RIGHT and slot.stack():
			_player.select_hotbar(slot.index))
	holder.add_child(_hotbar)
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	xp_row.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_child(xp_row)
	_level_label = UITheme.label("NIV. 1", "AccentLabel")
	xp_row.add_child(_level_label)
	_xp_bar = UITheme.progress_bar(UITheme.XP, 8.0)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_xp_bar.max_value = 1.0
	xp_row.add_child(_xp_bar)


func _build_notes() -> void:
	_notes = VBoxContainer.new()
	_notes.custom_minimum_size = Vector2(420, 0)
	_notes.alignment = BoxContainer.ALIGNMENT_END
	_notes.add_theme_constant_override("separation", 4)
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notes)
	_anchor(_notes, Control.PRESET_CENTER_RIGHT, Vector2(-24, 60), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	_save_label = UITheme.label("Partie sauvegardée", "SmallLabel")
	_save_label.modulate.a = 0.0
	add_child(_save_label)
	_anchor(_save_label, Control.PRESET_BOTTOM_RIGHT, Vector2(-24, -24), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)


func _build_prompt() -> void:
	_prompt = _panel("SoftPanel")
	_prompt.visible = false
	add_child(_prompt)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_prompt.add_child(row)
	var key := PanelContainer.new()
	key.add_theme_stylebox_override("panel", UITheme.flat_box(Color("2a2719"), UITheme.ACCENT, 2, 4, 8.0))
	key.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(key)
	_prompt_key = UITheme.label("E", "AccentLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_prompt_key.custom_minimum_size = Vector2(18, 0)
	key.add_child(_prompt_key)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -2)
	row.add_child(col)
	_prompt_title = UITheme.label("", "SmallLabel")
	col.add_child(_prompt_title)
	_prompt_text = UITheme.label("")
	col.add_child(_prompt_text)


func _build_action() -> void:
	_action_label = UITheme.label("", "", HORIZONTAL_ALIGNMENT_CENTER)
	_action_box.add_child(_action_label)
	_action_bar = UITheme.progress_bar(UITheme.ACCENT, 9.0)
	_action_bar.max_value = 1.0
	_action_bar.custom_minimum_size = Vector2(340, 9)
	_action_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action_box.add_child(_action_bar)


func _build_banner() -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_anchor(box, Control.PRESET_CENTER_TOP, Vector2(0, 150), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	_banner = UITheme.label("", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_banner)
	_banner_sub = UITheme.label("", "NoteLabel", HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_banner_sub)
	box.modulate.a = 0.0
	_banner.set_meta("box", box)


func _build_hints() -> void:
	_hints = UITheme.label("", "SmallLabel")
	_hints.modulate.a = 0.75
	add_child(_hints)
	_anchor(_hints, Control.PRESET_BOTTOM_LEFT, Vector2(24, -24), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	_hints.visible = bool(Settings.get_value("game", "show_tutorial"))
	_hints.text = "%s Inventaire   %s Fabrication   %s Construire\n%s Carte   %s Personnage   %s Pause" % [
		_key("inventory"), _key("crafting"), _key("build"), _key("map"), _key("character"), _key("pause")]


func _key(action: String) -> String:
	return "[%s]" % Settings.action_label(action)


# --- Mise à jour ------------------------------------------------------------------------

func _process(_delta: float) -> void:
	var data := Game.player
	var st := data.stats
	_set_stat("health", st.health, st.max_health)
	_set_stat("hunger", st.hunger, 100.0)
	_set_stat("thirst", st.thirst, 100.0)
	_set_stat("energy", st.energy, 100.0)
	_set_stat("stamina", st.stamina, st.max_stamina())
	_update_effects()
	var prog := data.progression
	_level_label.text = "NIV. %d" % prog.level
	_xp_bar.value = prog.xp_ratio()
	_xp_bar.tooltip_text = "Expérience : %d / %d" % [prog.xp, prog.xp_to_next()] if prog.level < Progression.MAX_LEVEL else "Niveau maximal"
	_day_label.text = "JOUR %d" % Game.day()
	var h := Game.hour()
	_time_label.text = "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]
	_clock_icon.texture = UITheme.ui_icon("moon" if Game.is_night() else "sun")
	_update_crafting()
	_update_prompt()


func _set_stat(key: String, value: float, max_value: float) -> void:
	var bar: ProgressBar = _bars[key]
	bar.max_value = max_value
	bar.value = value
	var low := value / maxf(max_value, 1.0) < 0.2 and key != "stamina"
	bar.modulate = Color(1, 1, 1, 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() * 0.006))) if low else Color.WHITE
	(_values[key] as Label).text = str(ceili(value))
	(_values[key] as Label).add_theme_color_override("font_color", UITheme.BAD if low else UITheme.TEXT_DIM)


func _update_effects() -> void:
	var st := Game.player.stats
	var ids: Array = []
	for k in st.effects:
		ids.append(k)
	for k in st.derived:
		ids.append(k)
	var key := ",".join(ids)
	if key == _effect_cache:
		return
	_effect_cache = key
	for c in _effects_row.get_children():
		c.queue_free()
	for id in ids:
		var tex := UITheme.ui_icon("fx_" + str(id))
		var holder := PanelContainer.new()
		var kind := str(StatusEffects.get_def(str(id)).get("kind", "bad"))
		var col := UITheme.GOOD if kind == "good" else (UITheme.WARN if kind == "warn" else UITheme.BAD)
		holder.add_theme_stylebox_override("panel", UITheme.flat_box(Color(0, 0, 0, 0.55), col.darkened(0.2), 1, 3, 3.0))
		holder.tooltip_text = "%s\n%s" % [StatusEffects.display_name(str(id)), str(StatusEffects.get_def(str(id)).get("desc", ""))]
		holder.mouse_filter = Control.MOUSE_FILTER_PASS
		holder.add_child(UITheme.icon_rect(tex, 30))
		_effects_row.add_child(holder)


func _update_crafting() -> void:
	var q: Array = Game.crafting_queue
	if _craft_box.get_child_count() != q.size():
		for c in _craft_box.get_children():
			c.queue_free()
		for i in q.size():
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation", 6)
			var r := Database.get_recipe(str(q[i]["recipe"]))
			var def := Database.get_item(str(r.get("result", "")))
			row.add_child(UITheme.icon_rect(def.get_icon() if def else null, 26))
			var bar := UITheme.progress_bar(UITheme.ACCENT, 6.0)
			bar.max_value = 1.0
			bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			row.add_child(bar)
			_craft_box.add_child(row)
	for i in q.size():
		var row := _craft_box.get_child(i)
		if row.get_child_count() > 1:
			var e: Dictionary = q[i]
			(row.get_child(1) as ProgressBar).value = 1.0 - float(e["left"]) / maxf(float(e["time"]), 0.01)


func _update_prompt() -> void:
	var it: Interactable = _player.focus if _player and is_instance_valid(_player.focus) else null
	if it == null or _player.is_dead() or _player.input_blocked:
		_prompt.visible = false
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var p := it.interaction_point() + Vector3.UP * 1.2
	if cam.is_position_behind(p):
		_prompt.visible = false
		return
	var reason := it.get_block_reason(_player)
	_prompt_title.text = it.get_title().to_upper()
	_prompt_key.text = Settings.action_label("interact")
	if reason != "":
		_prompt_text.text = reason
		_prompt_text.add_theme_color_override("font_color", UITheme.BAD)
	else:
		var near := _player._in_range(it)
		_prompt_text.text = it.get_prompt(_player) if near else "Approchez-vous"
		_prompt_text.add_theme_color_override("font_color", UITheme.TEXT if near else UITheme.TEXT_DIM)
	_prompt.visible = true
	_prompt.reset_size()
	var screen := cam.unproject_position(p)
	_prompt.position = (screen - Vector2(_prompt.size.x * 0.5, _prompt.size.y + 10)).round()


func _update_weapon_label() -> void:
	var held := Game.player.held_stack()
	if held == null:
		_weapon_label.text = ""
		return
	var def := held.def()
	if def.is_firearm():
		var reserve := Game.player.inventory.count_item(str(def.weapon.get("ammo", "")))
		_weapon_label.text = "%s   %d / %d   ·   réserve %d" % [def.name, held.ammo, int(def.weapon.get("mag", 0)), reserve]
	else:
		_weapon_label.text = def.name


# --- Événements ---------------------------------------------------------------------------

func _on_action_progress(ratio: float, text: String) -> void:
	if ratio < 0.0:
		_action_box.modulate.a = 0.0
		return
	_action_box.modulate.a = 1.0
	_action_bar.value = ratio
	_action_label.text = text


func _on_notify(text: String, kind: String = "info", icon: Texture2D = null, merge_key: String = "") -> void:
	# Un message identique (ou du même objet reçu) déjà affiché est remplacé :
	# pas de doublons empilés.
	var key := merge_key if merge_key != "" else text
	for old in _notes.get_children():
		if old.get_meta("key", "") == key and not old.is_queued_for_deletion():
			_notes.remove_child(old)
			old.queue_free()
	var col := UITheme.TEXT
	match kind:
		"good": col = UITheme.GOOD
		"bad": col = UITheme.BAD
		"warn": col = UITheme.WARN
		"xp": col = UITheme.XP
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UITheme.flat_box(Color(0.03, 0.035, 0.03, 0.78), col.darkened(0.35), 0, 2, 10.0))
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.size_flags_horizontal = Control.SIZE_SHRINK_END
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	row.add_child(hb)
	var bar := ColorRect.new()
	bar.color = col
	bar.custom_minimum_size = Vector2(3, 0)
	hb.add_child(bar)
	if icon:
		hb.add_child(UITheme.icon_rect(icon, 30))
	var l := UITheme.label(text)
	l.add_theme_color_override("font_color", col)
	hb.add_child(l)
	row.set_meta("key", key)
	_notes.add_child(row)
	while _notes.get_child_count() > MAX_NOTES:
		var old := _notes.get_child(0)
		_notes.remove_child(old)
		old.queue_free()
	var tw := row.create_tween()
	row.modulate.a = 0.0
	tw.tween_property(row, "modulate:a", 1.0, 0.15)
	tw.tween_interval(4.0 if kind != "bad" else 6.0)
	tw.tween_property(row, "modulate:a", 0.0, 0.6)
	tw.tween_callback(row.queue_free)


func _on_item_received(item_id: String, count: int) -> void:
	var def := Database.get_item(item_id)
	if def == null:
		return
	# Les gains successifs d'un même objet s'additionnent dans une seule ligne.
	var key := "item:" + item_id
	for old in _notes.get_children():
		if old.get_meta("key", "") == key and not old.is_queued_for_deletion():
			count += int(old.get_meta("count", 0))
	_on_notify("+%d  %s" % [count, def.name], "info", def.get_icon(), key)
	_notes.get_child(_notes.get_child_count() - 1).set_meta("count", count)


func _on_xp(amount: int, reason: String) -> void:
	if amount >= 10:
		_on_notify("+%d XP%s" % [amount, ("  ·  " + reason) if reason != "" else ""], "xp")


func _on_level_up(level: int) -> void:
	show_banner("NIVEAU %d" % level, "+1 point de compétence  ·  [%s] Personnage" % Settings.action_label("character"))
	Audio.ui("level_up")


func _on_zone_entered(zone_id: String) -> void:
	var z := Database.get_zone(zone_id)
	_zone_label.text = str(z.get("name", zone_id))
	_zone_label.add_theme_color_override("font_color", UITheme.TEXT_DIM)
	show_banner(str(z.get("name", zone_id)).to_upper(), str(z.get("subtitle", "")))


func show_banner(text: String, sub: String = "") -> void:
	_banner.text = text
	_banner_sub.text = sub
	var box: Control = _banner.get_meta("box")
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.5)
	tw.tween_interval(2.6)
	tw.tween_property(box, "modulate:a", 0.0, 1.0)


func _flash_save() -> void:
	var tw := _save_label.create_tween()
	_save_label.modulate.a = 1.0
	tw.tween_interval(1.5)
	tw.tween_property(_save_label, "modulate:a", 0.0, 0.8)
