class_name Hud
extends Control
## Interface en jeu : jauges de survie, effets actifs, ceinture, expérience,
## horloge, file de fabrication, invite d'interaction, barre d'action,
## notifications et bandeaux (niveau, zone).

const RINGS := [
	["hunger", "stat_hunger", "Faim", UITheme.HUNGER],
	["thirst", "stat_thirst", "Soif", UITheme.THIRST],
	["energy", "stat_energy", "Énergie", UITheme.ENERGY],
]
const MAX_NOTES := 6
const BAR_WIDTH := 300.0


## Barre de vitalité : remplissage en dégradé, graduations, et « traîne » claire
## qui montre la perte récente avant de se résorber.
class VitalBar extends Control:
	var color := Color.WHITE
	var ratio := 1.0
	var ghost := 1.0
	var low := false
	var segments := 4
	var _hold := 0.0

	func update_ratio(r: float, delta: float) -> void:
		r = clampf(r, 0.0, 1.0)
		var dirty := absf(r - ratio) > 0.0008 or low
		if r < ratio - 0.001:
			ghost = maxf(ghost, ratio)
			_hold = 0.6
		ratio = r
		if ghost > ratio:
			if _hold > 0.0:
				_hold -= delta
			else:
				ghost = maxf(ratio, ghost - delta * 0.5)
			dirty = true
		else:
			ghost = ratio
		if dirty:
			queue_redraw()

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_rect(r, Color(0.0, 0.0, 0.0, 0.62))
		var inner := r.grow(-2.0)
		if ghost > ratio:
			draw_rect(Rect2(inner.position.x + inner.size.x * ratio, inner.position.y, inner.size.x * (ghost - ratio), inner.size.y), Color(1.0, 0.88, 0.72, 0.7))
		if ratio > 0.0:
			var f := Rect2(inner.position, Vector2(inner.size.x * ratio, inner.size.y))
			UITheme.draw_vgradient(self, f, color.lightened(0.22), color.darkened(0.18))
			if inner.size.y >= 8.0:
				draw_line(f.position + Vector2(0, 1), Vector2(f.end.x, f.position.y + 1), Color(1, 1, 1, 0.22))
		for i in range(1, segments):
			var x := inner.position.x + inner.size.x * float(i) / segments
			draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(0, 0, 0, 0.5), 1.0)
		var border := Color(0, 0, 0, 0.9)
		if low:
			border = Color(UITheme.BAD, 0.45 + 0.55 * absf(sin(Time.get_ticks_msec() * 0.005)))
		draw_rect(r.grow(-0.5), border, false, 1.0)


## Jauge circulaire (faim, soif, énergie) : discrète tant que tout va bien,
## rouge et pulsante quand la valeur devient critique.
class RingGauge extends Control:
	var color := Color.WHITE
	var icon: Texture2D
	var ratio := 1.0
	var low := false
	var _shown := -1.0

	func update_ratio(r: float) -> void:
		r = clampf(r, 0.0, 1.0)
		if absf(r - _shown) > 0.004 or low:
			ratio = r
			_shown = r
			modulate.a = 1.0 if low or r < 0.5 else 0.78
			queue_redraw()

	func _draw() -> void:
		var c := size * 0.5
		var rad := minf(size.x, size.y) * 0.5 - 3.0
		draw_circle(c, rad + 2.5, Color(0.0, 0.0, 0.0, 0.6))
		draw_arc(c, rad - 1.0, 0.0, TAU, 48, Color(1, 1, 1, 0.08), 4.0, true)
		var col := color
		if low:
			col = UITheme.BAD.lerp(Color("ffd0c0"), 0.35 * absf(sin(Time.get_ticks_msec() * 0.006)))
		if ratio > 0.002:
			draw_arc(c, rad - 1.0, -PI * 0.5, -PI * 0.5 + TAU * ratio, maxi(6, int(48 * ratio)), col, 4.0, true)
		if icon:
			var s := rad * 1.08
			draw_texture_rect(icon, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false)


## Frise des 24 heures : nuit, aube, jour, crépuscule, et l'heure courante.
class DayTrack extends Control:
	var hour := 12.0
	var _shown := -1.0

	func update_hour(h: float) -> void:
		if absf(h - _shown) > 0.02:
			hour = h
			_shown = h
			queue_redraw()

	func _draw() -> void:
		var w := size.x
		var hgt := size.y
		var y := hgt - 6.0
		var night := Color(0.16, 0.22, 0.38, 0.85)
		var day := Color(0.78, 0.6, 0.28, 0.7)
		draw_rect(Rect2(0, y, w, 4), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(0, y, w * 5.5 / 24.0, 4), night)
		UITheme.draw_hgradient(self, Rect2(w * 5.5 / 24.0, y, w * 1.5 / 24.0, 4), night, day)
		draw_rect(Rect2(w * 7.0 / 24.0, y, w * 12.0 / 24.0, 4), day)
		UITheme.draw_hgradient(self, Rect2(w * 19.0 / 24.0, y, w * 1.5 / 24.0, 4), day, night)
		draw_rect(Rect2(w * 20.5 / 24.0, y, w * 3.5 / 24.0, 4), night)
		var x := w * hour / 24.0
		draw_line(Vector2(x, y - 3), Vector2(x, y + 5), Color("f2e6c4"), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 5, y - 9), Vector2(x + 5, y - 9), Vector2(x, y - 3)]), Color("f2e6c4"))


var _health_bar: VitalBar
var _health_value: Label
var _stamina_bar: VitalBar
var _stamina_row: Control
var _stamina_seen := 0.0
var _rings: Dictionary = {}
var _effects_row: HBoxContainer
var _effect_ids: Array = []
var _effect_cache := ""
var _hotbar: InventoryGrid
var _weapon_label: Label
var _weapon_tween: Tween
var _ammo_box: VBoxContainer
var _ammo_label: Label
var _ammo_reserve: Label
var _xp_bar: ProgressBar
var _level_label: Label
var _clock_icon: TextureRect
var _day_label: Label
var _time_label: Label
var _day_track: DayTrack
var _zone_label: Label
var _craft_box: VBoxContainer
var _notes: VBoxContainer
var _prompt: PanelContainer
var _prompt_key: Label
var _prompt_title: Label
var _prompt_text: Label
var _prompt_target: Object = null
var _action_box: VBoxContainer
var _action_bar: ProgressBar
var _action_label: Label
var _banner: Label
var _banner_sub: Label
var _save_label: Label
var _hints: Control
var _player: Player


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_vitals()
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
	Events.item_crafted.connect(func(id: String, n: int) -> void: _on_notify("Fabriqué : %s%s" % [Database.item_name(id), " x%d" % n if n > 1 else ""], "good", Database.get_item(id).get_icon() if Database.get_item(id) else null))
	Events.new_day.connect(func(d: int) -> void: show_banner("JOUR %d" % d, "Un jour de plus à survivre"))
	Events.poi_discovered.connect(func(title: String, sub: String) -> void: show_banner(title, sub))
	Events.world_event.connect(func(kind: String, text: String, _pos: Vector3) -> void:
		show_banner("HORDE" if kind == "horde" else "RAVITAILLEMENT", text)
		_on_notify(text, "bad" if kind == "horde" else "info"))
	SaveSystem.saved.connect(func(_slot: int) -> void: _flash_save())
	Game.player.inventory.changed.connect(_update_weapon_label)
	Settings.changed.connect(func() -> void: _hints.visible = bool(Settings.get_value("game", "show_tutorial")))


func bind_player(p: Player) -> void:
	_player = p
	p.action_progress.connect(_on_action_progress)
	p.held_item_changed.connect(_on_held_changed)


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


## Santé, endurance (en bas à gauche) et jauges circulaires faim / soif / énergie.
func _build_vitals() -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 7)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_anchor(box, Control.PRESET_BOTTOM_LEFT, Vector2(26, -26), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	_effects_row = HBoxContainer.new()
	_effects_row.add_theme_constant_override("separation", 6)
	_effects_row.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(_effects_row)
	var rings := HBoxContainer.new()
	rings.add_theme_constant_override("separation", 10)
	rings.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(rings)
	for st in RINGS:
		var g := RingGauge.new()
		g.color = st[3]
		g.icon = UITheme.ui_icon(st[1])
		g.custom_minimum_size = Vector2(50, 50)
		g.mouse_filter = Control.MOUSE_FILTER_PASS
		g.tooltip_text = st[2]
		rings.add_child(g)
		_rings[st[0]] = g
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 8)
	hrow.mouse_filter = Control.MOUSE_FILTER_PASS
	hrow.tooltip_text = "Santé"
	box.add_child(hrow)
	hrow.add_child(UITheme.icon_rect(UITheme.ui_icon("stat_health"), 24))
	_health_bar = VitalBar.new()
	_health_bar.color = UITheme.HEALTH
	_health_bar.custom_minimum_size = Vector2(BAR_WIDTH, 16)
	_health_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(_health_bar)
	_health_value = UITheme.label("100")
	_health_value.add_theme_font_override("font", UITheme.font_bold)
	_health_value.add_theme_font_size_override("font_size", 20)
	_health_value.custom_minimum_size = Vector2(36, 0)
	hrow.add_child(_health_value)
	var srow := HBoxContainer.new()
	srow.add_theme_constant_override("separation", 8)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(srow)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(24, 0)
	srow.add_child(spacer)
	_stamina_bar = VitalBar.new()
	_stamina_bar.color = UITheme.STAMINA
	_stamina_bar.segments = 1
	_stamina_bar.custom_minimum_size = Vector2(BAR_WIDTH, 7)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	srow.add_child(_stamina_bar)
	_stamina_row = srow


func _build_clock() -> void:
	var p := PanelContainer.new()
	var sb := UITheme.flat_box(Color(0.03, 0.035, 0.03, 0.62), Color(0, 0, 0, 0), 0, 2, 12.0)
	sb.border_width_left = 3
	sb.border_color = UITheme.ACCENT_DIM
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(250, 0)
	add_child(p)
	_anchor(p, Control.PRESET_TOP_RIGHT, Vector2(-24, 22), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	p.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	box.add_child(row)
	_clock_icon = UITheme.icon_rect(UITheme.ui_icon("sun"), 34)
	row.add_child(_clock_icon)
	_time_label = UITheme.label("08:00", "HeaderLabel")
	_time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(_time_label)
	_day_label = UITheme.label("JOUR 1", "AccentLabel")
	_day_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_day_label)
	_day_track = DayTrack.new()
	_day_track.custom_minimum_size = Vector2(0, 14)
	_day_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_day_track)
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
	_action_box.add_theme_constant_override("separation", 3)
	_action_box.modulate.a = 0.0
	holder.add_child(_action_box)
	_weapon_label = UITheme.label("", "AccentLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_weapon_label.modulate.a = 0.0
	holder.add_child(_weapon_label)
	# La ceinture reste centrée : l'espace réservé aux munitions est compensé à gauche.
	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 12)
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(mid)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(96, 0)
	pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(pad)
	_hotbar = InventoryGrid.new()
	_hotbar.show_hotkeys = true
	_hotbar.bind(Game.player.inventory, 0, PlayerData.HOTBAR_SIZE, 6, 70.0)
	_hotbar.slot_clicked.connect(func(slot: ItemSlot, button: int, _shift: bool) -> void:
		if _player and button == MOUSE_BUTTON_LEFT:
			_player.select_hotbar(slot.index)
		elif _player and button == MOUSE_BUTTON_RIGHT and slot.stack():
			_player.select_hotbar(slot.index))
	mid.add_child(_hotbar)
	_ammo_box = VBoxContainer.new()
	_ammo_box.custom_minimum_size = Vector2(96, 0)
	_ammo_box.add_theme_constant_override("separation", -6)
	_ammo_box.alignment = BoxContainer.ALIGNMENT_END
	_ammo_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid.add_child(_ammo_box)
	_ammo_label = UITheme.label("0")
	_ammo_label.add_theme_font_override("font", UITheme.font_bold)
	_ammo_label.add_theme_font_size_override("font_size", 40)
	_ammo_box.add_child(_ammo_label)
	_ammo_reserve = UITheme.label("", "SmallLabel")
	_ammo_box.add_child(_ammo_reserve)
	_ammo_box.modulate.a = 0.0
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	xp_row.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_child(xp_row)
	_level_label = UITheme.label("NIV. 1", "SmallLabel")
	_level_label.add_theme_color_override("font_color", UITheme.XP)
	xp_row.add_child(_level_label)
	_xp_bar = UITheme.progress_bar(UITheme.XP, 5.0)
	_xp_bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_xp_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_xp_bar.max_value = 1.0
	xp_row.add_child(_xp_bar)


func _build_notes() -> void:
	_notes = VBoxContainer.new()
	_notes.custom_minimum_size = Vector2(420, 0)
	_notes.alignment = BoxContainer.ALIGNMENT_END
	_notes.add_theme_constant_override("separation", 5)
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_notes)
	_anchor(_notes, Control.PRESET_CENTER_RIGHT, Vector2(-24, 90), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)
	_save_label = UITheme.label("Partie sauvegardée", "SmallLabel")
	_save_label.add_theme_color_override("font_color", UITheme.GOOD)
	_save_label.modulate.a = 0.0
	add_child(_save_label)
	_anchor(_save_label, Control.PRESET_BOTTOM_RIGHT, Vector2(-24, -24), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_BEGIN)


func _build_prompt() -> void:
	_prompt = PanelContainer.new()
	var sb := UITheme.flat_box(Color(0.03, 0.035, 0.03, 0.84), Color(0, 0, 0, 0), 0, 2, 10.0)
	sb.border_width_left = 3
	sb.border_color = UITheme.ACCENT
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 6
	_prompt.add_theme_stylebox_override("panel", sb)
	_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prompt.visible = false
	add_child(_prompt)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	_prompt.add_child(row)
	var key := UITheme.keycap("E", 18)
	row.add_child(key)
	_prompt_key = key.get_child(0) as Label
	_prompt_key.add_theme_color_override("font_color", UITheme.ACCENT)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", -3)
	row.add_child(col)
	_prompt_title = UITheme.label("", "SmallLabel")
	col.add_child(_prompt_title)
	_prompt_text = UITheme.label("")
	_prompt_text.add_theme_font_override("font", UITheme.font_semibold)
	col.add_child(_prompt_text)


func _build_action() -> void:
	_action_label = UITheme.label("", "", HORIZONTAL_ALIGNMENT_CENTER)
	_action_label.add_theme_font_override("font", UITheme.font_semibold)
	_action_box.add_child(_action_label)
	_action_bar = UITheme.progress_bar(UITheme.ACCENT, 7.0)
	_action_bar.max_value = 1.0
	_action_bar.custom_minimum_size = Vector2(340, 7)
	_action_bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_action_box.add_child(_action_bar)


func _build_banner() -> void:
	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 2)
	add_child(box)
	_anchor(box, Control.PRESET_CENTER_TOP, Vector2(0, 140), Control.GROW_DIRECTION_BOTH, Control.GROW_DIRECTION_END)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(row)
	var left := ColorRect.new()
	left.color = Color(UITheme.ACCENT, 0.7)
	left.custom_minimum_size = Vector2(70, 2)
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(left)
	_banner = UITheme.label("", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.45))
	row.add_child(_banner)
	var right := left.duplicate() as ColorRect
	row.add_child(right)
	_banner_sub = UITheme.label("", "NoteLabel", HORIZONTAL_ALIGNMENT_CENTER)
	box.add_child(_banner_sub)
	box.modulate.a = 0.0
	_banner.set_meta("box", box)


## Rappel des touches (en haut à gauche, discret).
func _build_hints() -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.modulate.a = 0.8
	add_child(row)
	_anchor(row, Control.PRESET_TOP_LEFT, Vector2(24, 22), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	for pair in [["inventory", "Inventaire"], ["crafting", "Fabrication"], ["build", "Construire"], ["map", "Carte"], ["character", "Personnage"], ["pause", "Pause"]]:
		row.add_child(UITheme.keycap(Settings.action_label(pair[0]), 13))
		var l := UITheme.label(pair[1], "SmallLabel")
		l.add_theme_font_size_override("font_size", 16)
		row.add_child(l)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(6, 0)
		row.add_child(gap)
	_hints = row
	_hints.visible = bool(Settings.get_value("game", "show_tutorial"))


func _key(action: String) -> String:
	return "[%s]" % Settings.action_label(action)


# --- Mise à jour ------------------------------------------------------------------------

func _process(delta: float) -> void:
	var data := Game.player
	var st := data.stats
	var hp := st.health / maxf(st.max_health, 1.0)
	_health_bar.low = hp < 0.25
	_health_bar.update_ratio(hp, delta)
	var hv := str(ceili(st.health))
	if _health_value.text != hv:
		_health_value.text = hv
		_health_value.add_theme_color_override("font_color", UITheme.BAD if hp < 0.25 else UITheme.TEXT)
	var sta := st.stamina / maxf(st.max_stamina(), 1.0)
	_stamina_bar.update_ratio(sta, delta)
	# L'endurance s'efface quand elle est pleine depuis un moment.
	_stamina_seen = 0.0 if sta < 0.995 else _stamina_seen + delta
	var target_a := 1.0 if _stamina_seen < 1.5 else 0.0
	_stamina_row.modulate.a = move_toward(_stamina_row.modulate.a, target_a, delta * 3.0)
	for key in _rings:
		var g: RingGauge = _rings[key]
		var v: float = st.get(key)
		g.low = v < 20.0
		g.update_ratio(v / 100.0)
	_update_effects()
	var prog := data.progression
	var lv := "NIV. %d" % prog.level
	if _level_label.text != lv:
		_level_label.text = lv
	_xp_bar.value = prog.xp_ratio()
	_xp_bar.tooltip_text = "Expérience : %d / %d" % [prog.xp, prog.xp_to_next()] if prog.level < Progression.MAX_LEVEL else "Niveau maximal"
	var day := "JOUR %d" % Game.day()
	if _day_label.text != day:
		_day_label.text = day
	var h := Game.hour()
	var tt := "%02d:%02d" % [int(h), int(fmod(h, 1.0) * 60.0)]
	if _time_label.text != tt:
		_time_label.text = tt
		_clock_icon.texture = UITheme.ui_icon("moon" if Game.is_night() else "sun")
	_day_track.update_hour(h)
	_update_crafting()
	_update_prompt()
	_update_ammo()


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
		var sb := UITheme.flat_box(Color(0, 0, 0, 0.6), col.darkened(0.15), 1, 2, 4.0)
		sb.border_width_bottom = 2
		holder.add_theme_stylebox_override("panel", sb)
		holder.tooltip_text = "%s\n%s" % [StatusEffects.display_name(str(id)), str(StatusEffects.get_def(str(id)).get("desc", ""))]
		holder.mouse_filter = Control.MOUSE_FILTER_PASS
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 6)
		holder.add_child(hb)
		hb.add_child(UITheme.icon_rect(tex, 28))
		_effects_row.add_child(holder)
		# Un nouvel effet s'annonce par son nom, puis se réduit à son icône.
		if not _effect_ids.has(id):
			var l := UITheme.label(StatusEffects.display_name(str(id)), "SmallLabel")
			l.add_theme_color_override("font_color", col.lightened(0.2))
			l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			hb.add_child(l)
			var tw := l.create_tween()
			tw.tween_interval(3.5)
			tw.tween_callback(l.queue_free)
	_effect_ids = ids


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
	if not _prompt.visible or it != _prompt_target:
		_prompt_target = it
		_prompt.modulate.a = 0.0
		_prompt.create_tween().tween_property(_prompt, "modulate:a", 1.0, 0.14)
	_prompt.visible = true
	_prompt.reset_size()
	var screen := cam.unproject_position(p)
	_prompt.position = (screen - Vector2(_prompt.size.x * 0.5, _prompt.size.y + 10)).round()


func _update_weapon_label() -> void:
	var held := Game.player.held_stack()
	_weapon_label.text = held.def().name if held else ""


## Objet pris en main : son nom s'affiche un instant au-dessus de la ceinture.
func _on_held_changed(_a: Variant = null, _b: Variant = null) -> void:
	_update_weapon_label()
	if _weapon_tween:
		_weapon_tween.kill()
	if _weapon_label.text == "":
		_weapon_label.modulate.a = 0.0
		return
	_weapon_label.modulate.a = 1.0
	_weapon_tween = _weapon_label.create_tween()
	_weapon_tween.tween_interval(1.8)
	_weapon_tween.tween_property(_weapon_label, "modulate:a", 0.0, 0.8)


## Compteur de munitions à droite de la ceinture (arme à feu en main).
func _update_ammo() -> void:
	var held := Game.player.held_stack()
	var fire := held != null and held.def().is_firearm()
	_ammo_box.modulate.a = move_toward(_ammo_box.modulate.a, 1.0 if fire else 0.0, 0.15)
	if not fire:
		return
	var def := held.def()
	var mag := int(def.weapon.get("mag", 0))
	var reserve := Game.player.inventory.count_item(str(def.weapon.get("ammo", "")))
	var t := str(held.ammo)
	if _ammo_label.text != t:
		_ammo_label.text = t
	_ammo_label.add_theme_color_override("font_color", UITheme.BAD if held.ammo == 0 else (UITheme.WARN if held.ammo <= mag / 4 else Color("f2ead2")))
	var r := "/ %d   ·   réserve %d" % [mag, reserve] if held.ammo > 0 or reserve == 0 else "[%s] recharger" % Settings.action_label("reload")
	if _ammo_reserve.text != r:
		_ammo_reserve.text = r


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
		_:
			if kind.begins_with("rarity:"):
				col = ItemDef.RARITY_COLORS[clampi(int(kind.substr(7)), 0, 3)]
	var row := PanelContainer.new()
	var sb := UITheme.flat_box(Color(0.025, 0.03, 0.025, 0.8), col.darkened(0.1), 0, 2, 10.0)
	sb.border_width_left = 3
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	row.add_theme_stylebox_override("panel", sb)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	row.add_child(hb)
	if icon:
		hb.add_child(UITheme.icon_rect(icon, 28))
	var l := UITheme.label(text)
	l.add_theme_font_override("font", UITheme.font_semibold)
	l.add_theme_color_override("font_color", col.lerp(UITheme.TEXT, 0.25) if kind != "info" else UITheme.TEXT)
	hb.add_child(l)
	# Le support garde la place dans la colonne ; la ligne glisse depuis la droite.
	var holder := Control.new()
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.size_flags_horizontal = Control.SIZE_SHRINK_END
	holder.add_child(row)
	holder.set_meta("key", key)
	_notes.add_child(holder)
	var ms := row.get_combined_minimum_size()
	holder.custom_minimum_size = ms
	row.size = ms
	while _notes.get_child_count() > MAX_NOTES:
		var old := _notes.get_child(0)
		_notes.remove_child(old)
		old.queue_free()
	row.position.x = 48.0
	holder.modulate.a = 0.0
	var tw := holder.create_tween()
	tw.set_parallel()
	tw.tween_property(holder, "modulate:a", 1.0, 0.18)
	tw.tween_property(row, "position:x", 0.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.chain().tween_interval(4.0 if kind != "bad" else 6.0)
	tw.chain().tween_property(holder, "modulate:a", 0.0, 0.6)
	tw.chain().tween_callback(holder.queue_free)


func _on_item_received(item_id: String, count: int) -> void:
	var def := Database.get_item(item_id)
	if def == null:
		return
	# Les gains successifs d'un même objet s'additionnent dans une seule ligne.
	var key := "item:" + item_id
	for old in _notes.get_children():
		if old.get_meta("key", "") == key and not old.is_queued_for_deletion():
			count += int(old.get_meta("count", 0))
	_on_notify("+%d  %s" % [count, def.name], "info" if def.rarity() == 0 else "rarity:%d" % def.rarity(), def.get_icon(), key)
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
