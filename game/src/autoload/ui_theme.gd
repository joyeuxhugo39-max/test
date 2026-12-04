extends Node
## Thème graphique global de l'interface.
##
## Construit un Theme Godot (polices, couleurs, styles de boutons, barres,
## panneaux...) et l'applique à la fenêtre racine : tous les Control du jeu
## en héritent. Fournit aussi la palette et des fabriques de widgets stylés.

# Palette (tons sombres, désaturés, accents rouille / ambre).
const BG := Color("0c0e0c")
const PANEL := Color(0.068, 0.074, 0.066, 0.95)
const PANEL_SOFT := Color(0.09, 0.098, 0.088, 0.92)
const SLOT := Color(0.11, 0.115, 0.1, 0.95)
const SLOT_HOVER := Color(0.17, 0.165, 0.13, 0.98)
const BORDER := Color("3b3829")
const BORDER_LIGHT := Color("5e573f")
const ACCENT := Color("d49a3a")
const ACCENT_DIM := Color("7d5a24")
const TEXT := Color("ddd6c1")
const TEXT_DIM := Color("8f8a76")
const TEXT_DARK := Color("5f5b4d")
const GOOD := Color("86b356")
const BAD := Color("cf4a3c")
const WARN := Color("e0a63e")
const HEALTH := Color("b9372e")
const HUNGER := Color("c97b2b")
const THIRST := Color("3c8cc0")
const ENERGY := Color("c4b24a")
const STAMINA := Color("8db36a")
const XP := Color("d8b25a")

var font_regular: Font
var font_semibold: Font
var font_bold: Font
var font_title: Font
var font_note: Font
var theme: Theme


func _ready() -> void:
	font_regular = load("res://assets/fonts/BarlowCondensed-Medium.ttf")
	font_semibold = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	font_bold = load("res://assets/fonts/BarlowCondensed-Bold.ttf")
	font_title = load("res://assets/fonts/BlackOpsOne-Regular.ttf")
	font_note = load("res://assets/fonts/SpecialElite-Regular.ttf")
	theme = _build_theme()
	get_tree().root.theme = theme


static func flat_box(bg: Color, border: Color = Color.TRANSPARENT, border_width: int = 0, radius: int = 2, margin: float = 8.0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_width)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = margin
	sb.content_margin_right = margin
	sb.content_margin_top = margin * 0.6
	sb.content_margin_bottom = margin * 0.6
	sb.anti_aliasing = true
	return sb


func panel_box() -> StyleBoxFlat:
	var sb := flat_box(PANEL, BORDER, 1, 3, 16.0)
	sb.shadow_color = Color(0, 0, 0, 0.55)
	sb.shadow_size = 10
	sb.border_width_top = 2
	sb.border_color = BORDER_LIGHT.darkened(0.15)
	return sb


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_regular
	t.default_font_size = 22

	# Libellés
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.6))
	t.set_constant("shadow_offset_x", "Label", 1)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_constant("line_spacing", "Label", 0)

	_add_label_variant(t, "TitleLabel", font_title, 64, TEXT)
	_add_label_variant(t, "ScreenTitleLabel", font_title, 38, TEXT)
	_add_label_variant(t, "HeaderLabel", font_bold, 30, TEXT)
	_add_label_variant(t, "SubHeaderLabel", font_semibold, 24, ACCENT)
	_add_label_variant(t, "SmallLabel", font_regular, 18, TEXT_DIM)
	_add_label_variant(t, "NoteLabel", font_note, 19, Color("c9c0a4"))
	_add_label_variant(t, "AccentLabel", font_semibold, 22, ACCENT)

	# Panneaux
	t.set_stylebox("panel", "Panel", panel_box())
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_type_variation("SoftPanel", "PanelContainer")
	t.set_stylebox("panel", "SoftPanel", flat_box(PANEL_SOFT, BORDER, 1, 3, 10.0))
	t.set_type_variation("InsetPanel", "PanelContainer")
	t.set_stylebox("panel", "InsetPanel", flat_box(Color(0.04, 0.045, 0.04, 0.85), BORDER.darkened(0.3), 1, 2, 10.0))

	# Boutons
	var normal := flat_box(Color("1a1c17"), BORDER_LIGHT, 1, 2, 14.0)
	var hover := flat_box(Color("2a2719"), ACCENT, 1, 2, 14.0)
	var pressed := flat_box(Color("3a321c"), ACCENT, 2, 2, 14.0)
	var disabled := flat_box(Color("141512"), BORDER.darkened(0.2), 1, 2, 14.0)
	var focus := flat_box(Color.TRANSPARENT, ACCENT.darkened(0.2), 1, 2, 14.0)
	for type_name in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type_name, normal)
		t.set_stylebox("hover", type_name, hover)
		t.set_stylebox("pressed", type_name, pressed)
		t.set_stylebox("hover_pressed", type_name, pressed)
		t.set_stylebox("disabled", type_name, disabled)
		t.set_stylebox("focus", type_name, focus)
		t.set_color("font_color", type_name, TEXT)
		t.set_color("font_hover_color", type_name, Color("f2e6c4"))
		t.set_color("font_pressed_color", type_name, ACCENT)
		t.set_color("font_hover_pressed_color", type_name, ACCENT)
		t.set_color("font_disabled_color", type_name, TEXT_DARK)
		t.set_color("font_focus_color", type_name, TEXT)
		t.set_font("font", type_name, font_semibold)
		t.set_font_size("font_size", type_name, 22)

	# Gros boutons de menu
	t.set_type_variation("MenuButtonLarge", "Button")
	var big_normal := flat_box(Color(0.08, 0.085, 0.075, 0.75), Color(0, 0, 0, 0), 0, 0, 22.0)
	big_normal.border_width_left = 3
	big_normal.border_color = BORDER_LIGHT
	var big_hover := flat_box(Color(0.2, 0.16, 0.08, 0.85), ACCENT, 0, 0, 22.0)
	big_hover.border_width_left = 5
	var big_disabled := big_normal.duplicate()
	big_disabled.bg_color = Color(0.06, 0.06, 0.055, 0.5)
	t.set_stylebox("normal", "MenuButtonLarge", big_normal)
	t.set_stylebox("hover", "MenuButtonLarge", big_hover)
	t.set_stylebox("pressed", "MenuButtonLarge", big_hover)
	t.set_stylebox("focus", "MenuButtonLarge", big_hover)
	t.set_stylebox("disabled", "MenuButtonLarge", big_disabled)
	t.set_font("font", "MenuButtonLarge", font_bold)
	t.set_font_size("font_size", "MenuButtonLarge", 30)

	# Bouton d'action principal (ambre)
	t.set_type_variation("AccentButton", "Button")
	t.set_stylebox("normal", "AccentButton", flat_box(ACCENT_DIM, ACCENT, 1, 2, 16.0))
	t.set_stylebox("hover", "AccentButton", flat_box(ACCENT.darkened(0.25), Color("f0c070"), 1, 2, 16.0))
	t.set_stylebox("pressed", "AccentButton", flat_box(ACCENT.darkened(0.4), Color("f0c070"), 2, 2, 16.0))
	t.set_stylebox("disabled", "AccentButton", flat_box(Color("221f16"), BORDER, 1, 2, 16.0))
	t.set_color("font_color", "AccentButton", Color("fff3d6"))
	t.set_color("font_hover_color", "AccentButton", Color.WHITE)
	t.set_color("font_disabled_color", "AccentButton", TEXT_DARK)

	# Onglets (boutons à bascule)
	t.set_type_variation("TabToggle", "Button")
	t.set_stylebox("normal", "TabToggle", flat_box(Color(0.07, 0.075, 0.065, 0.9), BORDER, 1, 0, 12.0))
	t.set_stylebox("hover", "TabToggle", flat_box(Color("24221a"), BORDER_LIGHT, 1, 0, 12.0))
	var tab_on := flat_box(Color("2f2818"), ACCENT, 0, 0, 12.0)
	tab_on.border_width_bottom = 3
	t.set_stylebox("pressed", "TabToggle", tab_on)
	t.set_stylebox("hover_pressed", "TabToggle", tab_on)
	t.set_font_size("font_size", "TabToggle", 20)

	# Barres de progression
	t.set_stylebox("background", "ProgressBar", flat_box(Color(0.03, 0.03, 0.03, 0.85), Color(0, 0, 0, 0.9), 1, 1, 0.0))
	t.set_stylebox("fill", "ProgressBar", flat_box(ACCENT, Color.TRANSPARENT, 0, 1, 0.0))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_font_size("font_size", "ProgressBar", 16)

	# Curseurs
	t.set_stylebox("slider", "HSlider", flat_box(Color("1a1b17"), BORDER, 1, 2, 3.0))
	var grab_area := flat_box(ACCENT_DIM, Color.TRANSPARENT, 0, 2, 3.0)
	t.set_stylebox("grabber_area", "HSlider", grab_area)
	t.set_stylebox("grabber_area_highlight", "HSlider", flat_box(ACCENT, Color.TRANSPARENT, 0, 2, 3.0))
	t.set_icon("grabber", "HSlider", _make_grabber(ACCENT))
	t.set_icon("grabber_highlight", "HSlider", _make_grabber(Color("f2c46e")))

	# Cases à cocher
	t.set_icon("checked", "CheckBox", _make_check(true))
	t.set_icon("unchecked", "CheckBox", _make_check(false))
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", ACCENT)
	t.set_stylebox("normal", "CheckBox", flat_box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 4.0))
	t.set_stylebox("hover", "CheckBox", flat_box(Color(1, 1, 1, 0.04), Color.TRANSPARENT, 0, 0, 4.0))
	t.set_stylebox("pressed", "CheckBox", flat_box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 4.0))
	t.set_stylebox("hover_pressed", "CheckBox", flat_box(Color(1, 1, 1, 0.04), Color.TRANSPARENT, 0, 0, 4.0))
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())

	# Barres de défilement fines
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, flat_box(Color(0, 0, 0, 0.3), Color.TRANSPARENT, 0, 3, 2.0))
		t.set_stylebox("grabber", sb_type, flat_box(BORDER_LIGHT, Color.TRANSPARENT, 0, 3, 2.0))
		t.set_stylebox("grabber_highlight", sb_type, flat_box(ACCENT_DIM, Color.TRANSPARENT, 0, 3, 2.0))
		t.set_stylebox("grabber_pressed", sb_type, flat_box(ACCENT, Color.TRANSPARENT, 0, 3, 2.0))

	# Info-bulles
	var tip := flat_box(Color(0.05, 0.055, 0.05, 0.97), BORDER_LIGHT, 1, 3, 12.0)
	tip.shadow_color = Color(0, 0, 0, 0.6)
	tip.shadow_size = 8
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 19)

	# Menus déroulants
	t.set_stylebox("panel", "PopupMenu", flat_box(Color(0.06, 0.065, 0.058, 0.98), BORDER_LIGHT, 1, 2, 6.0))
	t.set_stylebox("hover", "PopupMenu", flat_box(Color("2f2818"), ACCENT_DIM, 0, 2, 6.0))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", ACCENT)
	t.set_font_size("font_size", "PopupMenu", 20)

	# Texte riche
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", font_regular)
	t.set_font("bold_font", "RichTextLabel", font_bold)
	t.set_font_size("normal_font_size", "RichTextLabel", 20)
	t.set_font_size("bold_font_size", "RichTextLabel", 20)

	# Champs de saisie
	t.set_stylebox("normal", "LineEdit", flat_box(Color(0.04, 0.045, 0.04, 0.9), BORDER_LIGHT, 1, 2, 8.0))
	t.set_stylebox("focus", "LineEdit", flat_box(Color(0.04, 0.045, 0.04, 0.9), ACCENT, 1, 2, 8.0))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	return t


func _add_label_variant(t: Theme, variation: String, font: Font, size: int, color: Color) -> void:
	t.set_type_variation(variation, "Label")
	t.set_font("font", variation, font)
	t.set_font_size("font_size", variation, size)
	t.set_color("font_color", variation, color)


func _make_grabber(color: Color) -> Texture2D:
	var img := Image.create(18, 18, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for y in 18:
		for x in 18:
			var d := Vector2(x - 8.5, y - 8.5).length()
			if d <= 7.5:
				img.set_pixel(x, y, color if d < 6.0 else color.darkened(0.45))
	return ImageTexture.create_from_image(img)


func _make_check(on: bool) -> Texture2D:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for y in 22:
		for x in 22:
			var edge := x <= 1 or y <= 1 or x >= 20 or y >= 20
			if edge:
				img.set_pixel(x, y, BORDER_LIGHT)
			elif on and x >= 5 and y >= 5 and x <= 16 and y <= 16:
				img.set_pixel(x, y, ACCENT)
			else:
				img.set_pixel(x, y, Color(0.05, 0.05, 0.045, 0.95))
	return ImageTexture.create_from_image(img)


# --- Fabriques de widgets ----------------------------------------------------

func label(text: String, variation: String = "", align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	l.horizontal_alignment = align
	return l


func button(text: String, variation: String = "") -> Button:
	var b := Button.new()
	b.text = text
	if variation != "":
		b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.mouse_entered.connect(func() -> void: Audio.ui("ui_hover"))
	b.pressed.connect(func() -> void: Audio.ui("ui_click"))
	return b


func progress_bar(color: Color, height: float = 12.0) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, height)
	bar.add_theme_stylebox_override("fill", flat_box(color, Color.TRANSPARENT, 0, 1, 0.0))
	return bar


func separator() -> Control:
	var c := ColorRect.new()
	c.color = BORDER
	c.custom_minimum_size = Vector2(0, 1)
	return c


func color_hex(c: Color) -> String:
	return c.to_html(false)


var _ui_icons: Dictionary = {}


## Icône d'interface (assets/ui/<nom>.svg), mise en cache.
func ui_icon(icon_name: String) -> Texture2D:
	if not _ui_icons.has(icon_name):
		var path := "res://assets/ui/%s.svg" % icon_name
		_ui_icons[icon_name] = load(path) if ResourceLoader.exists(path) else null
	return _ui_icons[icon_name]


## Petite icône carrée prête à insérer dans un conteneur.
func icon_rect(tex: Texture2D, px: float) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.custom_minimum_size = Vector2(px, px)
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r
