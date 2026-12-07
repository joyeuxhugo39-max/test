class_name UIScreen
extends Control
## Base des écrans plein cadre (inventaire, fabrication, carte...) : fond
## assombri, panneau central avec barre de titre et bouton de fermeture.
##
## Les écrans ne mettent pas le jeu en pause (sauf `pauses = true`) : le monde
## continue de vivre pendant qu'on fouille son sac.

signal closed

var screen_id := ""
var title := ""
var pauses := false
var panel: PanelContainer
var body: VBoxContainer
var header: HBoxContainer
var _title_label: Label
## Glisser un objet sur le fond le dépose au sol.
var accepts_ground_drop := false
## Bloc animé : onglets + panneau.
var _frame: VBoxContainer
var _dim: Control
var _nav_buttons: Dictionary = {}
var _tween: Tween
var _closing := false
## Allonge l'animation d'ouverture (écran de mort : apparition lente).
var open_time_scale := 1.0
## Mise en page : "panel" (panneau centré), "left" (colonne à gauche façon menu
## principal, sans cadre) ou "center" (plein écran centré, sans cadre : écran de mort).
var layout := "panel"

const OPEN_TIME := 0.18
const CLOSE_TIME := 0.11


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	_dim = _make_dim()
	add_child(_dim)
	_frame = VBoxContainer.new()
	_frame.add_theme_constant_override("separation", 0)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_frame.resized.connect(func() -> void: _frame.pivot_offset = _frame.size * 0.5)
	var framed := layout == "panel"
	if framed:
		var center := CenterContainer.new()
		center.set_anchors_preset(Control.PRESET_FULL_RECT)
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(center)
		center.add_child(_frame)
	else:
		add_child(_frame)
		_frame.anchor_top = 0.5
		_frame.anchor_bottom = 0.5
		_frame.grow_vertical = Control.GROW_DIRECTION_BOTH
		if layout == "left":
			_frame.offset_left = 120
			_frame.offset_right = 120
			_frame.grow_horizontal = Control.GROW_DIRECTION_END
		else:
			_frame.anchor_left = 0.5
			_frame.anchor_right = 0.5
			_frame.grow_horizontal = Control.GROW_DIRECTION_BOTH
	if _in_nav():
		_frame.add_child(_build_nav())
	panel = PanelContainer.new()
	if framed:
		panel.add_theme_stylebox_override("panel", UITheme.panel_box())
		UITheme.add_corner_frame(panel, UITheme.ACCENT_DIM, 18.0, 3.0)
	else:
		panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	_frame.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12 if framed else 18)
	panel.add_child(outer)
	header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 10)
	outer.add_child(header)
	_title_label = UITheme.label(title.to_upper(), "ScreenTitleLabel" if framed else "TitleLabel")
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if not framed:
		_title_label.add_theme_font_size_override("font_size", 92)
		_title_label.add_theme_constant_override("outline_size", 0)
		if layout == "center":
			_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_child(_title_label)
	var esc := UITheme.keycap(Settings.action_label("pause"), 14)
	esc.modulate.a = 0.75
	header.add_child(esc)
	var close := UITheme.button("Fermer")
	close.tooltip_text = "Fermer (%s)" % Settings.action_label("pause")
	close.pressed.connect(request_close)
	header.add_child(close)
	if not framed:
		# Sans cadre, Échap ferme toujours : pas de bouton à côté du titre.
		esc.visible = false
		close.visible = false
	var sep := UITheme.separator()
	sep.color = UITheme.BORDER_LIGHT.darkened(0.3)
	if not framed:
		sep.color = Color(UITheme.BRASS, 0.55)
		sep.custom_minimum_size = Vector2(160, 1)
		sep.size_flags_horizontal = Control.SIZE_SHRINK_CENTER if layout == "center" else Control.SIZE_SHRINK_BEGIN
	outer.add_child(sep)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	outer.add_child(body)
	build()


## Fond assombri avec vignettage : le monde reste visible mais s'efface derrière l'écran.
func _make_dim() -> Control:
	var tex := GradientTexture2D.new()
	var g := Gradient.new()
	match layout:
		"left":
			# Colonne sombre à gauche, le monde reste visible à droite.
			g.set_color(0, Color(0.01, 0.012, 0.012, 0.92))
			g.add_point(0.45, Color(0.01, 0.012, 0.012, 0.72))
			g.set_color(g.get_point_count() - 1, Color(0.0, 0.0, 0.0, 0.4))
			tex.fill_from = Vector2(0, 0)
			tex.fill_to = Vector2(1, 0)
		"center":
			# Voile rouge sombre qui se referme sur les bords.
			g.set_color(0, Color(0.1, 0.015, 0.012, 0.62))
			g.set_color(1, Color(0.0, 0.0, 0.0, 0.95))
			tex.fill = GradientTexture2D.FILL_RADIAL
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(1.1, 1.1)
		_:
			g.set_color(0, Color(0.02, 0.025, 0.02, 0.5))
			g.set_color(1, Color(0.0, 0.0, 0.0, 0.86))
			tex.fill = GradientTexture2D.FILL_RADIAL
			tex.fill_from = Vector2(0.5, 0.5)
			tex.fill_to = Vector2(1.15, 1.15)
	tex.gradient = g
	tex.width = 128
	tex.height = 128
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_SCALE
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _in_nav() -> bool:
	for n in UITheme.NAV_SCREENS:
		if n[0] == screen_id:
			return true
	return false


## Onglets reliant inventaire, fabrication, construction, carte et personnage.
func _build_nav() -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for n in UITheme.NAV_SCREENS:
		var id: String = n[0]
		var key := Settings.action_label(str(n[2]))
		var b := UITheme.button(str(n[1]), "NavTab")
		b.toggle_mode = true
		b.tooltip_text = "%s (%s)" % [n[1], key]
		# La touche est dessinée dans la marge droite du bouton.
		var kw := UITheme.font_bold.get_string_size(key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14).x
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb := (b.get_theme_stylebox(st, "NavTab") as StyleBoxFlat).duplicate() as StyleBoxFlat
			sb.content_margin_right = 26.0 + kw
			b.add_theme_stylebox_override(st, sb)
		b.draw.connect(func() -> void:
			var x := b.size.x - 14.0 - kw
			var col := UITheme.ACCENT if b.button_pressed else UITheme.TEXT_DARK
			b.draw_rect(Rect2(x - 4, b.size.y * 0.5 - 10, kw + 8, 19), Color(col, 0.6), false, 1.0)
			b.draw_string(UITheme.font_bold, Vector2(x, b.size.y * 0.5 + 5), key, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col))
		b.pressed.connect(func() -> void:
			b.set_pressed_no_signal(true)
			if id != screen_id:
				Events.ui_request.emit(id))
		row.add_child(b)
		_nav_buttons[id] = b
	return row


## À surcharger : construit le contenu dans `body`.
func build() -> void:
	pass


## À surcharger : met à jour le contenu à l'ouverture.
func on_open() -> void:
	pass


func on_close() -> void:
	pass


func set_title(t: String) -> void:
	title = t
	if _title_label:
		_title_label.text = t.to_upper()


## Ouvre l'écran. `switching` : on vient d'un autre écran (le fond est déjà assombri).
func open(switching: bool = false) -> void:
	if _tween:
		_tween.kill()
	_closing = false
	visible = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	for id in _nav_buttons:
		(_nav_buttons[id] as Button).set_pressed_no_signal(id == screen_id)
	on_open()
	_frame.modulate.a = 0.0
	_frame.scale = Vector2(0.97, 0.97)
	_dim.modulate.a = 1.0 if switching else 0.0
	var t := OPEN_TIME * open_time_scale
	_tween = create_tween().set_parallel().set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_frame, "modulate:a", 1.0, t * (0.6 if switching else 1.0))
	_tween.tween_property(_frame, "scale", Vector2.ONE, t)
	if not switching:
		_tween.tween_property(_dim, "modulate:a", 1.0, t * 1.2)


## Ouvert et pas en train de se fermer.
func is_open() -> bool:
	return visible and not _closing


## Touche Échap : renvoie true si l'écran l'a gérée lui-même (sous-page...).
func handle_back() -> bool:
	return false


## Ferme l'écran. La logique (signal `closed`) est immédiate ; seul le fondu
## visuel dure quelques centièmes de seconde, sans bloquer la souris.
func request_close(animated: bool = true) -> void:
	if not visible or _closing:
		return
	on_close()
	if _tween:
		_tween.kill()
	if animated and is_inside_tree():
		_closing = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_tween = create_tween().set_parallel().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		_tween.tween_property(_frame, "modulate:a", 0.0, CLOSE_TIME)
		_tween.tween_property(_frame, "scale", Vector2(0.985, 0.985), CLOSE_TIME)
		_tween.tween_property(_dim, "modulate:a", 0.0, CLOSE_TIME * 1.3)
		_tween.chain().tween_callback(func() -> void:
			visible = false
			_closing = false)
	else:
		visible = false
	closed.emit()


# --- Dépôt au sol ---------------------------------------------------------------------

func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	return accepts_ground_drop and data is Dictionary and data.get("type", "") == "item"


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	var src: Inventory = data["inventory"]
	var si := int(data["index"])
	var s := src.get_slot(si)
	if s == null:
		return
	if src == Game.player.equipment and si == PlayerData.BACK_SLOT and not Game.player.can_change_backpack(null):
		Events.notify.emit("Videz d'abord les emplacements du sac", "warn")
		return
	var taken := src.take_from_slot(si, int(data["amount"]))
	if taken:
		Game.drop_items_near_player([taken])
		Audio.ui("ui_drop")
		Events.notify.emit("%s déposé au sol" % taken.def().name, "info")
