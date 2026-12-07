class_name Hud
extends Control
## Interface en jeu : jauges de survie, effets actifs, ceinture, expérience,
## horloge, file de fabrication, invite d'interaction, barre d'action,
## notifications et bandeaux (niveau, zone).

const NEEDS := [
	["hunger", "stat_hunger", "Faim", UITheme.HUNGER],
	["thirst", "stat_thirst", "Soif", UITheme.THIRST],
	["energy", "stat_energy", "Énergie", UITheme.ENERGY],
]
const MAX_NOTES := 6
const BAR_WIDTH := 310.0


## Barre de vitalité en lame biseautée : remplissage en dégradé, graduations obliques,
## et « traîne » claire qui montre la perte récente avant de se résorber.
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

	## Parallélogramme de x0 à x1 (bord droit en biais), dans le rectangle r.
	func _blade(r: Rect2, x0: float, x1: float) -> PackedVector2Array:
		var s := r.size.y * 0.7
		var top := r.position.y
		var bot := r.end.y
		return PackedVector2Array([Vector2(r.position.x + x0, top), Vector2(r.position.x + x1, top),
			Vector2(maxf(r.position.x + x1 - s, r.position.x), bot), Vector2(maxf(r.position.x + x0 - s, r.position.x), bot)])

	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var s := size.y * 0.7
		var shell := PackedVector2Array([Vector2(0, 0), Vector2(size.x, 0), Vector2(size.x - s, size.y), Vector2(0, size.y)])
		draw_colored_polygon(shell, Color(0.0, 0.0, 0.0, 0.58))
		var inner := r.grow(-2.0)
		var w := inner.size.x
		if ghost > ratio:
			draw_colored_polygon(_blade(inner, w * ratio, w * ghost), Color(1.0, 0.88, 0.72, 0.6))
		if ratio > 0.0:
			var pts := _blade(inner, 0.0, w * ratio)
			var top := color.lightened(0.2)
			var bot := color.darkened(0.25)
			draw_polygon(pts, PackedColorArray([top, top, bot, bot]))
			if inner.size.y >= 8.0:
				draw_line(pts[0] + Vector2(0, 1), pts[1] + Vector2(0, 1), Color(1, 1, 1, 0.25))
		for i in range(1, segments):
			var x := inner.position.x + w * float(i) / segments
			draw_line(Vector2(x, inner.position.y), Vector2(x - inner.size.y * 0.7, inner.end.y), Color(0, 0, 0, 0.55), 1.0)
		var border := Color(0, 0, 0, 0.85)
		if low:
			border = Color(UITheme.BAD, 0.45 + 0.55 * absf(sin(Time.get_ticks_msec() * 0.005)))
		var outline := shell.duplicate()
		outline.append(shell[0])
		draw_polyline(outline, border, 1.0)


## Jauge de besoin (faim, soif, énergie) : icône et rangée de cellules obliques,
## discrète tant que tout va bien, rouge et pulsante quand la valeur devient critique.
class NeedGauge extends Control:
	const CELLS := 8
	const CELL := Vector2(9, 12)
	const GAP := 3.0
	const ICON := 24.0
	var color := Color.WHITE
	var icon: Texture2D
	var ratio := 1.0
	var low := false
	var _shown := -1.0

	func _init() -> void:
		custom_minimum_size = Vector2(ICON + 7.0 + CELLS * (CELL.x + GAP) + CELL.y * 0.4, ICON)

	func update_ratio(r: float) -> void:
		r = clampf(r, 0.0, 1.0)
		if absf(r - _shown) > 0.004 or low:
			ratio = r
			_shown = r
			modulate.a = 1.0 if low or r < 0.5 else 0.82
			queue_redraw()

	func _draw() -> void:
		if icon:
			draw_texture_rect(icon, Rect2(Vector2(0, (size.y - ICON) * 0.5), Vector2(ICON, ICON)), false)
		var col := color
		if low:
			col = UITheme.BAD.lerp(Color("ffd0c0"), 0.35 * absf(sin(Time.get_ticks_msec() * 0.006)))
		var x0 := ICON + 7.0
		var y0 := (size.y - CELL.y) * 0.5
		var sl := CELL.y * 0.4
		var filled := ratio * CELLS
		for i in CELLS:
			var x := x0 + i * (CELL.x + GAP)
			var pts := PackedVector2Array([Vector2(x + sl, y0), Vector2(x + sl + CELL.x, y0), Vector2(x + CELL.x, y0 + CELL.y), Vector2(x, y0 + CELL.y)])
			draw_colored_polygon(pts, Color(0, 0, 0, 0.55))
			var f := clampf(filled - i, 0.0, 1.0)
			if f > 0.0:
				var c := Color(col, 0.35 + 0.65 * f)
				draw_polygon(pts, PackedColorArray([c.lightened(0.15), c.lightened(0.15), c.darkened(0.2), c.darkened(0.2)]))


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
		var y := hgt - 5.0
		var night := Color(0.2, 0.27, 0.42, 0.9)
		var day := Color(0.82, 0.64, 0.32, 0.8)
		draw_rect(Rect2(0, y, w, 3), Color(0, 0, 0, 0.6))
		draw_rect(Rect2(0, y, w * 5.5 / 24.0, 3), night)
		UITheme.draw_hgradient(self, Rect2(w * 5.5 / 24.0, y, w * 1.5 / 24.0, 3), night, day)
		draw_rect(Rect2(w * 7.0 / 24.0, y, w * 12.0 / 24.0, 3), day)
		UITheme.draw_hgradient(self, Rect2(w * 19.0 / 24.0, y, w * 1.5 / 24.0, 3), day, night)
		draw_rect(Rect2(w * 20.5 / 24.0, y, w * 3.5 / 24.0, 3), night)
		# Graduations toutes les six heures.
		for i in range(1, 4):
			var gx := w * i / 4.0
			draw_line(Vector2(gx, y - 3), Vector2(gx, y), Color(1, 1, 1, 0.25), 1.0)
		var x := w * hour / 24.0
		draw_line(Vector2(x, y - 4), Vector2(x, y + 5), Color("f2e6c4"), 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(x - 4, y - 9), Vector2(x + 4, y - 9), Vector2(x, y - 4)]), Color("f2e6c4"))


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
		show_banner("HORDE" if kind == "horde" else "RAVITAILLEMENT", text, "bad" if kind == "horde" else "")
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


## Ombre douce dans un coin de l'écran : lisibilité du HUD sur un sol clair, sans cadre.
func _shade(preset: Control.LayoutPreset, from: Vector2, extent: Vector2, alpha: float) -> void:
	var grad := Gradient.new()
	grad.set_color(0, Color(0, 0, 0, alpha))
	grad.add_point(0.45, Color(0, 0, 0, alpha * 0.45))
	grad.set_color(grad.get_point_count() - 1, Color(0, 0, 0, 0))
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = from
	gt.fill_to = from + Vector2(1.0 - from.x * 2.0, 0.0)
	gt.width = 128
	gt.height = 128
	var r := TextureRect.new()
	r.texture = gt
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(r)
	r.set_anchors_preset(preset)
	var sx := -extent.x if from.x > 0.5 else 0.0
	var sy := -extent.y if from.y > 0.5 else 0.0
	r.offset_left = sx
	r.offset_top = sy
	r.offset_right = sx + extent.x
	r.offset_bottom = sy + extent.y


## Santé, endurance et besoins (en bas à gauche), effets actifs au-dessus.
func _build_vitals() -> void:
	_shade(Control.PRESET_BOTTOM_LEFT, Vector2(0, 1), Vector2(620, 260), 0.5)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 9)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_anchor(box, Control.PRESET_BOTTOM_LEFT, Vector2(30, -28), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_BEGIN)
	_effects_row = HBoxContainer.new()
	_effects_row.add_theme_constant_override("separation", 6)
	_effects_row.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_child(_effects_row)
	var needs := HBoxContainer.new()
	needs.add_theme_constant_override("separation", 16)
	needs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(needs)
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(2, 0)
	needs.add_child(pad)
	for st in NEEDS:
		var g := NeedGauge.new()
		g.color = st[3]
		g.icon = UITheme.ui_icon(st[1])
		g.mouse_filter = Control.MOUSE_FILTER_PASS
		g.tooltip_text = st[2]
		needs.add_child(g)
		_rings[st[0]] = g
	var hrow := HBoxContainer.new()
	hrow.add_theme_constant_override("separation", 10)
	hrow.mouse_filter = Control.MOUSE_FILTER_PASS
	hrow.tooltip_text = "Santé"
	box.add_child(hrow)
	var heart := UITheme.icon_rect(UITheme.ui_icon("stat_health"), 26)
	heart.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(heart)
	_health_value = UITheme.label("100", "", HORIZONTAL_ALIGNMENT_RIGHT)
	_health_value.add_theme_font_override("font", UITheme.font_title)
	_health_value.add_theme_font_size_override("font_size", 34)
	_health_value.add_theme_constant_override("outline_size", 5)
	_health_value.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	_health_value.custom_minimum_size = Vector2(48, 0)
	_health_value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hrow.add_child(_health_value)
	var bars := VBoxContainer.new()
	bars.add_theme_constant_override("separation", 5)
	bars.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bars.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hrow.add_child(bars)
	_health_bar = VitalBar.new()
	_health_bar.color = UITheme.HEALTH
	_health_bar.custom_minimum_size = Vector2(BAR_WIDTH, 16)
	_health_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_child(_health_bar)
	_stamina_bar = VitalBar.new()
	_stamina_bar.color = UITheme.STAMINA
	_stamina_bar.segments = 1
	_stamina_bar.custom_minimum_size = Vector2(BAR_WIDTH - 12, 5)
	_stamina_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bars.add_child(_stamina_bar)
	_stamina_row = _stamina_bar


## Plaque en haut à droite : jour, heure, frise du jour, lieu, file de fabrication.
func _build_clock() -> void:
	_shade(Control.PRESET_TOP_RIGHT, Vector2(1, 0), Vector2(520, 220), 0.35)
	var p := PanelContainer.new()
	var sb := UITheme.tex_box("tooltip", 10.0, 16.0)
	sb.content_margin_top = 10.0
	sb.content_margin_bottom = 11.0
	p.add_theme_stylebox_override("panel", sb)
	p.self_modulate.a = 0.88
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.custom_minimum_size = Vector2(262, 0)
	add_child(p)
	_anchor(p, Control.PRESET_TOP_RIGHT, Vector2(-26, 24), Control.GROW_DIRECTION_BEGIN, Control.GROW_DIRECTION_END)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 3)
	p.add_child(box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	_day_label = UITheme.label("JOUR 1", "CapsLabel")
	_day_label.add_theme_color_override("font_color", UITheme.BRASS)
	_day_label.add_theme_font_size_override("font_size", 16)
	_day_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_day_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_day_label)
	_clock_icon = UITheme.icon_rect(UITheme.ui_icon("sun"), 24)
	_clock_icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(_clock_icon)
	_time_label = UITheme.label("08:00")
	_time_label.add_theme_font_override("font", UITheme.font_title)
	_time_label.add_theme_font_size_override("font_size", 32)
	row.add_child(_time_label)
	_day_track = DayTrack.new()
	_day_track.custom_minimum_size = Vector2(0, 14)
	_day_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_day_track)
	_zone_label = UITheme.label("", "CapsLabel")
	_zone_label.add_theme_font_size_override("font_size", 14)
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
	_weapon_label = UITheme.label("", "CapsLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_weapon_label.add_theme_font_size_override("font_size", 17)
	_weapon_label.add_theme_color_override("font_color", UITheme.ACCENT_LIGHT)
	_weapon_label.add_theme_constant_override("outline_size", 5)
	_weapon_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.6))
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
	_ammo_label.add_theme_font_override("font", UITheme.font_title)
	_ammo_label.add_theme_font_size_override("font_size", 46)
	_ammo_label.add_theme_constant_override("outline_size", 6)
	_ammo_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.55))
	_ammo_box.add_child(_ammo_label)
	_ammo_reserve = UITheme.label("", "CapsLabel")
	_ammo_reserve.add_theme_font_size_override("font_size", 13)
	_ammo_box.add_child(_ammo_reserve)
	_ammo_box.modulate.a = 0.0
	var xp_row := HBoxContainer.new()
	xp_row.add_theme_constant_override("separation", 8)
	xp_row.mouse_filter = Control.MOUSE_FILTER_PASS
	holder.add_child(xp_row)
	_level_label = UITheme.label("NIV. 1", "CapsLabel")
	_level_label.add_theme_font_size_override("font_size", 13)
	_level_label.add_theme_color_override("font_color", UITheme.XP)
	xp_row.add_child(_level_label)
	_xp_bar = UITheme.progress_bar(UITheme.XP, 4.0)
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
	var sb := UITheme.flat_box(Color(0.035, 0.04, 0.04, 0.88), Color(0, 0, 0, 0), 0, 0, 10.0)
	sb.border_width_left = 3
	sb.border_color = UITheme.ACCENT
	sb.content_margin_left = 10.0
	sb.content_margin_right = 14.0
	sb.content_margin_top = 7.0
	sb.content_margin_bottom = 7.0
	sb.shadow_color = Color(0, 0, 0, 0.35)
	sb.shadow_size = 8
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
	_prompt_title = UITheme.label("", "CapsLabel")
	_prompt_title.add_theme_font_size_override("font_size", 13)
	_prompt_title.add_theme_color_override("font_color", UITheme.BRASS)
	col.add_child(_prompt_title)
	_prompt_text = UITheme.label("")
	_prompt_text.add_theme_font_override("font", UITheme.font_semibold)
	_prompt_text.add_theme_font_size_override("font_size", 21)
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
	left.color = Color(UITheme.BRASS, 0.6)
	left.custom_minimum_size = Vector2(90, 1)
	left.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(left)
	_banner = UITheme.label("", "TitleLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_banner.add_theme_font_size_override("font_size", 60)
	_banner.add_theme_constant_override("outline_size", 10)
	_banner.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.4))
	row.add_child(_banner)
	var right := left.duplicate() as ColorRect
	row.add_child(right)
	_banner_sub = UITheme.label("", "NoteLabel", HORIZONTAL_ALIGNMENT_CENTER)
	_banner_sub.add_theme_font_size_override("font_size", 22)
	_banner_sub.add_theme_color_override("font_color", Color("d8cfb8"))
	_banner_sub.add_theme_constant_override("outline_size", 5)
	_banner_sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	box.add_child(_banner_sub)
	box.modulate.a = 0.0
	_banner.set_meta("box", box)


## Rappel des touches (en haut à gauche, discret).
func _build_hints() -> void:
	_shade(Control.PRESET_TOP_LEFT, Vector2(0, 0), Vector2(820, 130), 0.38)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.modulate.a = 0.62
	add_child(row)
	_anchor(row, Control.PRESET_TOP_LEFT, Vector2(26, 24), Control.GROW_DIRECTION_END, Control.GROW_DIRECTION_END)
	for pair in [["inventory", "Inventaire"], ["crafting", "Fabrication"], ["build", "Construire"], ["map", "Carte"], ["character", "Personnage"], ["pause", "Pause"]]:
		row.add_child(UITheme.keycap(Settings.action_label(pair[0]), 12))
		var l := UITheme.label(pair[1].to_upper(), "CapsLabel")
		l.add_theme_font_size_override("font_size", 13)
		l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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
		var g: NeedGauge = _rings[key]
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
	var sb := UITheme.flat_box(Color(0.03, 0.035, 0.035, 0.84), col.darkened(0.1), 0, 0, 12.0)
	sb.border_width_left = 2
	sb.content_margin_left = 10
	sb.content_margin_right = 14
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	row.add_theme_stylebox_override("panel", sb)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	row.add_child(hb)
	if icon:
		hb.add_child(UITheme.icon_rect(icon, 28))
	var l := UITheme.label(text)
	l.add_theme_font_override("font", UITheme.font_semibold)
	l.add_theme_font_size_override("font_size", 19)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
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


func show_banner(text: String, sub: String = "", kind: String = "") -> void:
	_banner.text = text
	_banner_sub.text = sub
	_banner.add_theme_color_override("font_color", Color("e8836f") if kind == "bad" else UITheme.TEXT)
	var box: Control = _banner.get_meta("box")
	var tw := box.create_tween()
	tw.tween_property(box, "modulate:a", 1.0, 0.5)
	tw.tween_interval(2.6)
	tw.tween_property(box, "modulate:a", 0.0, 1.0)


## Un écran (inventaire, carte...) s'ouvre ou se ferme : le bandeau et l'invite
## d'interaction s'effacent pour ne pas apparaître au-dessus de lui.
func set_screen_open(open: bool) -> void:
	var box: Control = _banner.get_meta("box")
	box.visible = not open
	_hints.visible = not open and bool(Settings.get_value("game", "show_tutorial"))
	if open:
		_prompt.visible = false


func _flash_save() -> void:
	var tw := _save_label.create_tween()
	_save_label.modulate.a = 1.0
	tw.tween_interval(1.5)
	tw.tween_property(_save_label, "modulate:a", 0.0, 0.8)
