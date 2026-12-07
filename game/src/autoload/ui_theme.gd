extends Node
## Thème graphique global de l'interface.
##
## Construit un Theme Godot (polices, couleurs, styles de boutons, barres,
## panneaux...) et l'applique à la fenêtre racine : tous les Control du jeu
## en héritent. Fournit aussi la palette et des fabriques de widgets stylés.

# Palette (docs/DIRECTION_ARTISTIQUE.md) : acier bruni, graphite, os ; la braise est
# l'unique accent, réservée à ce qui compte (sélection, action principale).
const BG := Color("0b0d0c")
const PANEL := Color(0.082, 0.098, 0.092, 0.93)
const PANEL_SOFT := Color(0.07, 0.082, 0.078, 0.9)
const SLOT := Color(0.06, 0.07, 0.066, 0.9)
const SLOT_HOVER := Color(0.13, 0.13, 0.11, 0.95)
const BORDER := Color("343a37")
const BORDER_LIGHT := Color("525a55")
const ACCENT := Color("e0913a")
const ACCENT_LIGHT := Color("f4b764")
const ACCENT_DIM := Color("7e4c1c")
## Laiton : en-têtes de section (hiérarchie sans voler la vedette à la braise).
const BRASS := Color("b9a57e")
const TEXT := Color("e6dfcf")
const TEXT_DIM := Color("9c9a8e")
const TEXT_DARK := Color("64675f")
const GOOD := Color("86ad5c")
const BAD := Color("c8463a")
const WARN := Color("e0a63e")
const HEALTH := Color("b8392f")
const HUNGER := Color("c98032")
const THIRST := Color("4f93bf")
const ENERGY := Color("c9b552")
const STAMINA := Color("9cbf72")
const XP := Color("d9b25e")
const TOXIC := Color("a7c23e")
const SLOT_TOP := Color(0.05, 0.058, 0.055, 0.92)
const SLOT_BOTTOM := Color(0.09, 0.1, 0.095, 0.92)
const SLOT_TOP_HOVER := Color(0.15, 0.145, 0.12, 0.96)
## Matières générées par tools/gen_ui_textures.py.
const TEX_DIR := "res://assets/ui/tex/"
## Coin coupé des panneaux (pixels) : signature de forme de l'interface.
const CHAMFER := 16.0

## Écrans reliés par la barre d'onglets (ordre d'affichage) : id, nom, action clavier.
const NAV_SCREENS := [
	["inventory", "Inventaire", "inventory"],
	["crafting", "Fabrication", "crafting"],
	["build", "Construction", "build"],
	["map", "Carte", "map"],
	["character", "Personnage", "character"],
]

var font_regular: Font
var font_semibold: Font
var font_bold: Font
## Titres d'écran : Big Shoulders Display, capitales espacées.
var font_title: Font
## Grands titres (bannières de zone, écran de mort).
var font_display: Font
## Logo : Big Shoulders Stencil.
var font_logo: Font
## Descriptions et récits : Barlow Condensed italique.
var font_note: Font
## En-têtes de section : Barlow SemiBold espacé.
var font_caps: Font
var theme: Theme
var _textures: Dictionary = {}


func _ready() -> void:
	font_regular = load("res://assets/fonts/BarlowCondensed-Medium.ttf")
	font_semibold = load("res://assets/fonts/BarlowCondensed-SemiBold.ttf")
	font_bold = load("res://assets/fonts/BarlowCondensed-Bold.ttf")
	var display: Font = load("res://assets/fonts/BigShouldersDisplay-Variable.ttf")
	font_title = _variation(display, 800, 3)
	font_display = _variation(display, 800, 8)
	font_logo = _variation(load("res://assets/fonts/BigShouldersStencilDisplay-Variable.ttf"), 900, 14)
	font_note = load("res://assets/fonts/BarlowCondensed-MediumItalic.ttf")
	font_caps = _variation(font_semibold, 0, 2)
	theme = _build_theme()
	get_tree().root.theme = theme


## Variante d'une police : graisse (axe « wght », 0 = inchangée) et interlettrage (pixels).
static func _variation(base: Font, weight: int, spacing: int) -> FontVariation:
	var fv := FontVariation.new()
	fv.base_font = base
	if weight > 0:
		fv.variation_opentype = {TextServerManager.get_primary_interface().name_to_tag("wght"): weight}
	fv.spacing_glyph = spacing
	return fv


func texture(tex_name: String) -> Texture2D:
	if not _textures.has(tex_name):
		_textures[tex_name] = load(TEX_DIR + tex_name + ".png")
	return _textures[tex_name]


## Style découpé en neuf à partir d'une matière (marge de découpe, marge de contenu).
## `tile` : le centre est répété (grain) au lieu d'être étiré.
func tex_box(tex_name: String, cut: float, content: float, tile: bool = false) -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = texture(tex_name)
	sb.texture_margin_left = cut
	sb.texture_margin_top = cut
	sb.texture_margin_right = cut
	sb.texture_margin_bottom = cut
	sb.content_margin_left = content
	sb.content_margin_right = content
	sb.content_margin_top = content * 0.7
	sb.content_margin_bottom = content * 0.7
	if tile:
		sb.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
		sb.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_TILE
	return sb


## Case d'objet (creusée) ; `hover` : bordure éclairée.
func slot_box(hover: bool = false) -> StyleBoxTexture:
	return tex_box("slot_hover" if hover else "slot", 8.0, 4.0)


## En-tête de section : petites capitales espacées couleur laiton, suivies d'un filet.
## `right` (facultatif) se place au bout du filet (bouton, compteur).
func section(text: String, right: Control = null) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := label(text.to_upper(), "SubHeaderLabel")
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(l)
	var dot := ColorRect.new()
	dot.color = Color(BRASS, 0.8)
	dot.custom_minimum_size = Vector2(3, 3)
	dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rule := HBoxContainer.new()
	rule.add_theme_constant_override("separation", 4)
	rule.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(rule)
	rule.add_child(dot)
	var line := ColorRect.new()
	line.color = Color(BORDER_LIGHT, 0.5)
	line.custom_minimum_size = Vector2(12, 1)
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rule.add_child(line)
	if right:
		right.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(right)
	return row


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


## Panneau principal : acier bruni au grain brossé, coins coupés.
func panel_box() -> StyleBoxTexture:
	var sb := tex_box("panel", 18.0, 24.0, true)
	sb.content_margin_top = 18.0
	sb.content_margin_bottom = 20.0
	return sb


## Voyant de braise sur les coins coupés d'un panneau (haut-gauche et bas-droit) :
## un trait le long du chanfrein et un court filet qui le prolonge.
func add_corner_frame(c: Control, col: Color = ACCENT_DIM, length: float = 16.0, inset: float = 0.0, width: float = 2.0) -> void:
	c.draw.connect(func() -> void:
		var s := c.size
		var k := CHAMFER + inset
		var run := length * 1.6
		c.draw_line(Vector2(inset, k), Vector2(k, inset), col, width, true)
		c.draw_line(Vector2(k, inset + 0.5), Vector2(k + run, inset + 0.5), col, width)
		c.draw_line(Vector2(s.x - inset, s.y - k), Vector2(s.x - k, s.y - inset), col, width, true)
		c.draw_line(Vector2(s.x - k, s.y - inset - 0.5), Vector2(s.x - k - run, s.y - inset - 0.5), col, width))


## Touche de clavier stylisée (« E », « Tab »...).
func keycap(text: String, font_size: int = 15) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := flat_box(Color(0.1, 0.1, 0.085, 0.92), BORDER_LIGHT, 1, 3, 5.0)
	sb.border_width_bottom = 2
	sb.content_margin_top = 0
	sb.content_margin_bottom = 1
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var l := label(text, "", HORIZONTAL_ALIGNMENT_CENTER)
	l.add_theme_font_override("font", font_bold)
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", TEXT)
	l.custom_minimum_size = Vector2(font_size * 0.75, 0)
	p.add_child(l)
	return p


## Dégradé vertical (rectangle) : sert aux fonds de cases et de jauges.
static func draw_vgradient(ci: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))


## Dégradé horizontal.
static func draw_hgradient(ci: CanvasItem, r: Rect2, left: Color, right: Color) -> void:
	ci.draw_polygon(PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]),
		PackedColorArray([left, right, right, left]))


func _build_theme() -> Theme:
	var t := Theme.new()
	t.default_font = font_regular
	t.default_font_size = 22

	# Libellés
	t.set_color("font_color", "Label", TEXT)
	t.set_color("font_shadow_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("shadow_offset_x", "Label", 0)
	t.set_constant("shadow_offset_y", "Label", 1)
	t.set_constant("line_spacing", "Label", 1)

	_add_label_variant(t, "TitleLabel", font_display, 64, TEXT)
	_add_label_variant(t, "ScreenTitleLabel", font_title, 40, TEXT)
	_add_label_variant(t, "HeaderLabel", font_bold, 29, TEXT)
	_add_label_variant(t, "SubHeaderLabel", font_caps, 18, BRASS)
	_add_label_variant(t, "SmallLabel", font_regular, 18, TEXT_DIM)
	_add_label_variant(t, "NoteLabel", font_note, 20, Color("c8c1ae"))
	_add_label_variant(t, "AccentLabel", font_semibold, 22, ACCENT)
	_add_label_variant(t, "CapsLabel", font_caps, 16, TEXT_DIM)

	# Panneaux
	t.set_stylebox("panel", "Panel", panel_box())
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_type_variation("SoftPanel", "PanelContainer")
	t.set_stylebox("panel", "SoftPanel", tex_box("inset", 8.0, 12.0))
	t.set_type_variation("InsetPanel", "PanelContainer")
	t.set_stylebox("panel", "InsetPanel", tex_box("inset", 8.0, 12.0))

	# Boutons secondaires : contour graphite ; survol = barre de braise à gauche.
	var normal := tex_box("button", 9.0, 16.0)
	var hover := tex_box("button_hover", 9.0, 16.0)
	var pressed := tex_box("button_pressed", 9.0, 16.0)
	var disabled := tex_box("button_disabled", 9.0, 16.0)
	for sb in [normal, hover, pressed, disabled]:
		sb.content_margin_top = 7.0
		sb.content_margin_bottom = 7.0
	for type_name in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", type_name, normal)
		t.set_stylebox("hover", type_name, hover)
		t.set_stylebox("pressed", type_name, pressed)
		t.set_stylebox("hover_pressed", type_name, pressed)
		t.set_stylebox("disabled", type_name, disabled)
		t.set_stylebox("focus", type_name, StyleBoxEmpty.new())
		t.set_color("font_color", type_name, TEXT)
		t.set_color("font_hover_color", type_name, Color("fff4dc"))
		t.set_color("font_pressed_color", type_name, ACCENT_LIGHT)
		t.set_color("font_hover_pressed_color", type_name, ACCENT_LIGHT)
		t.set_color("font_disabled_color", type_name, TEXT_DARK)
		t.set_color("font_focus_color", type_name, TEXT)
		t.set_font("font", type_name, font_semibold)
		t.set_font_size("font_size", type_name, 21)

	# Grands choix de menu (menu principal, pause) : texte seul, la braise apparaît au survol.
	t.set_type_variation("MenuButtonLarge", "Button")
	var big_normal := StyleBoxFlat.new()
	big_normal.bg_color = Color(0, 0, 0, 0)
	big_normal.content_margin_left = 26.0
	big_normal.content_margin_right = 20.0
	big_normal.content_margin_top = 8.0
	big_normal.content_margin_bottom = 8.0
	var big_hover := big_normal.duplicate() as StyleBoxFlat
	big_hover.bg_color = Color(0.88, 0.57, 0.23, 0.07)
	big_hover.border_width_left = 3
	big_hover.border_color = ACCENT
	big_hover.content_margin_left = 34.0
	var big_disabled := big_normal.duplicate() as StyleBoxFlat
	t.set_stylebox("normal", "MenuButtonLarge", big_normal)
	t.set_stylebox("hover", "MenuButtonLarge", big_hover)
	t.set_stylebox("pressed", "MenuButtonLarge", big_hover)
	t.set_stylebox("hover_pressed", "MenuButtonLarge", big_hover)
	t.set_stylebox("focus", "MenuButtonLarge", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "MenuButtonLarge", big_disabled)
	t.set_font("font", "MenuButtonLarge", _variation(font_semibold, 0, 3))
	t.set_font_size("font_size", "MenuButtonLarge", 30)
	t.set_color("font_color", "MenuButtonLarge", Color("d9d2c0"))
	t.set_color("font_hover_color", "MenuButtonLarge", Color("fff4dc"))
	t.set_color("font_pressed_color", "MenuButtonLarge", ACCENT_LIGHT)
	t.set_color("font_hover_pressed_color", "MenuButtonLarge", ACCENT_LIGHT)
	t.set_color("font_disabled_color", "MenuButtonLarge", TEXT_DARK)
	t.set_color("font_outline_color", "MenuButtonLarge", Color(0, 0, 0, 0.6))
	t.set_constant("outline_size", "MenuButtonLarge", 4)

	# Bouton d'action principal (braise) : un seul par écran.
	t.set_type_variation("AccentButton", "Button")
	for st in [["normal", "primary"], ["hover", "primary_hover"], ["pressed", "primary_pressed"], ["hover_pressed", "primary_pressed"]]:
		var sb := tex_box(st[1], 9.0, 18.0)
		sb.content_margin_top = 9.0
		sb.content_margin_bottom = 9.0
		t.set_stylebox(st[0], "AccentButton", sb)
	var acc_dis := tex_box("button_disabled", 9.0, 18.0)
	acc_dis.content_margin_top = 9.0
	acc_dis.content_margin_bottom = 9.0
	t.set_stylebox("disabled", "AccentButton", acc_dis)
	t.set_font("font", "AccentButton", _variation(font_bold, 0, 1))
	t.set_color("font_color", "AccentButton", Color("fff3dc"))
	t.set_color("font_hover_color", "AccentButton", Color.WHITE)
	t.set_color("font_pressed_color", "AccentButton", Color("ffe7c0"))
	t.set_color("font_hover_pressed_color", "AccentButton", Color("ffe7c0"))
	t.set_color("font_disabled_color", "AccentButton", TEXT_DARK)

	# Lignes de liste (recettes, plans, compétences) : sobres, braise quand sélectionnées.
	t.set_type_variation("ListRow", "Button")
	var row_n := flat_box(Color(0.05, 0.058, 0.056, 0.78), Color(BORDER, 0.9), 0, 0, 10.0)
	row_n.border_width_bottom = 1
	var row_h := row_n.duplicate() as StyleBoxFlat
	row_h.bg_color = Color(0.095, 0.1, 0.09, 0.92)
	row_h.border_color = Color(BORDER_LIGHT, 0.9)
	var row_p := row_n.duplicate() as StyleBoxFlat
	row_p.bg_color = Color(0.14, 0.105, 0.065, 0.94)
	row_p.border_color = ACCENT_DIM
	row_p.set_border_width_all(1)
	t.set_stylebox("normal", "ListRow", row_n)
	t.set_stylebox("hover", "ListRow", row_h)
	t.set_stylebox("pressed", "ListRow", row_p)
	t.set_stylebox("hover_pressed", "ListRow", row_p)
	t.set_stylebox("focus", "ListRow", StyleBoxEmpty.new())
	t.set_stylebox("disabled", "ListRow", row_n)

	# Onglets (boutons à bascule)
	t.set_type_variation("TabToggle", "Button")
	for st in [["normal", "tab"], ["hover", "tab_hover"], ["pressed", "tab_active"], ["hover_pressed", "tab_active"]]:
		var sb := tex_box(st[1], 7.0, 13.0)
		sb.content_margin_top = 5.0
		sb.content_margin_bottom = 5.0
		t.set_stylebox(st[0], "TabToggle", sb)
	t.set_font("font", "TabToggle", font_semibold)
	t.set_font_size("font_size", "TabToggle", 19)
	t.set_color("font_color", "TabToggle", TEXT_DIM)
	t.set_color("font_hover_color", "TabToggle", TEXT)
	t.set_color("font_pressed_color", "TabToggle", ACCENT_LIGHT)
	t.set_color("font_hover_pressed_color", "TabToggle", ACCENT_LIGHT)

	# Onglets de navigation entre écrans (en-tête du panneau) : texte espacé, filet de
	# braise sous l'onglet actif.
	t.set_type_variation("NavTab", "Button")
	var nav := StyleBoxFlat.new()
	nav.bg_color = Color(0, 0, 0, 0)
	nav.content_margin_left = 14.0
	nav.content_margin_right = 14.0
	nav.content_margin_top = 6.0
	nav.content_margin_bottom = 8.0
	var nav_hover := nav.duplicate() as StyleBoxFlat
	nav_hover.bg_color = Color(1, 1, 1, 0.035)
	var nav_on := nav.duplicate() as StyleBoxFlat
	nav_on.bg_color = Color(0.88, 0.57, 0.23, 0.06)
	nav_on.border_width_bottom = 2
	nav_on.border_color = ACCENT
	t.set_stylebox("normal", "NavTab", nav)
	t.set_stylebox("hover", "NavTab", nav_hover)
	t.set_stylebox("pressed", "NavTab", nav_on)
	t.set_stylebox("hover_pressed", "NavTab", nav_on)
	t.set_stylebox("disabled", "NavTab", nav_on)
	t.set_stylebox("focus", "NavTab", StyleBoxEmpty.new())
	t.set_color("font_color", "NavTab", TEXT_DIM)
	t.set_color("font_hover_color", "NavTab", TEXT)
	t.set_color("font_pressed_color", "NavTab", Color("fff4dc"))
	t.set_color("font_hover_pressed_color", "NavTab", Color("fff4dc"))
	t.set_color("font_disabled_color", "NavTab", Color("fff4dc"))
	t.set_font("font", "NavTab", _variation(font_semibold, 0, 2))
	t.set_font_size("font_size", "NavTab", 19)

	# Barres de progression : fines, fond creusé.
	var bar_bg := flat_box(Color(0.02, 0.024, 0.022, 0.85), Color(0.2, 0.22, 0.21, 0.9), 1, 0, 0.0)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", flat_box(ACCENT, Color.TRANSPARENT, 0, 0, 0.0))
	t.set_color("font_color", "ProgressBar", TEXT)
	t.set_font_size("font_size", "ProgressBar", 16)

	# Curseurs
	t.set_stylebox("slider", "HSlider", flat_box(Color(0.03, 0.035, 0.033, 0.9), BORDER, 1, 0, 2.0))
	t.set_stylebox("grabber_area", "HSlider", flat_box(ACCENT_DIM, Color.TRANSPARENT, 0, 0, 2.0))
	t.set_stylebox("grabber_area_highlight", "HSlider", flat_box(ACCENT, Color.TRANSPARENT, 0, 0, 2.0))
	t.set_icon("grabber", "HSlider", _make_grabber(Color("d9d2c0")))
	t.set_icon("grabber_highlight", "HSlider", _make_grabber(ACCENT_LIGHT))

	# Cases à cocher
	t.set_icon("checked", "CheckBox", _make_check(true))
	t.set_icon("unchecked", "CheckBox", _make_check(false))
	t.set_color("font_color", "CheckBox", TEXT)
	t.set_color("font_hover_color", "CheckBox", Color("fff4dc"))
	t.set_color("font_pressed_color", "CheckBox", TEXT)
	t.set_color("font_hover_pressed_color", "CheckBox", Color("fff4dc"))
	t.set_font("font", "CheckBox", font_semibold)
	t.set_stylebox("normal", "CheckBox", flat_box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 4.0))
	t.set_stylebox("hover", "CheckBox", flat_box(Color(1, 1, 1, 0.035), Color.TRANSPARENT, 0, 0, 4.0))
	t.set_stylebox("pressed", "CheckBox", flat_box(Color.TRANSPARENT, Color.TRANSPARENT, 0, 0, 4.0))
	t.set_stylebox("hover_pressed", "CheckBox", flat_box(Color(1, 1, 1, 0.035), Color.TRANSPARENT, 0, 0, 4.0))
	t.set_stylebox("focus", "CheckBox", StyleBoxEmpty.new())

	# Barres de défilement fines
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, flat_box(Color(0, 0, 0, 0.25), Color.TRANSPARENT, 0, 0, 2.0))
		t.set_stylebox("grabber", sb_type, flat_box(Color(BORDER_LIGHT, 0.8), Color.TRANSPARENT, 0, 0, 2.0))
		t.set_stylebox("grabber_highlight", sb_type, flat_box(BRASS.darkened(0.3), Color.TRANSPARENT, 0, 0, 2.0))
		t.set_stylebox("grabber_pressed", sb_type, flat_box(ACCENT, Color.TRANSPARENT, 0, 0, 2.0))

	# Info-bulles
	var tip := tex_box("tooltip", 12.0, 14.0, true)
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", TEXT)
	t.set_font_size("font_size", "TooltipLabel", 19)

	# Menus déroulants
	t.set_stylebox("panel", "PopupMenu", tex_box("tooltip", 12.0, 8.0, true))
	t.set_stylebox("hover", "PopupMenu", flat_box(Color(0.88, 0.57, 0.23, 0.14), Color.TRANSPARENT, 0, 0, 6.0))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", ACCENT_LIGHT)
	t.set_font_size("font_size", "PopupMenu", 20)
	t.set_constant("v_separation", "PopupMenu", 8)

	# Texte riche
	t.set_color("default_color", "RichTextLabel", TEXT)
	t.set_font("normal_font", "RichTextLabel", font_regular)
	t.set_font("bold_font", "RichTextLabel", font_bold)
	t.set_font("italics_font", "RichTextLabel", font_note)
	t.set_font_size("normal_font_size", "RichTextLabel", 20)
	t.set_font_size("bold_font_size", "RichTextLabel", 20)
	t.set_font_size("italics_font_size", "RichTextLabel", 20)

	# Champs de saisie
	var le := tex_box("inset", 8.0, 12.0)
	le.content_margin_top = 8.0
	le.content_margin_bottom = 8.0
	var le_focus := le.duplicate() as StyleBoxTexture
	le_focus.modulate_color = Color(1.25, 1.15, 1.0)
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", le_focus)
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", Color(ACCENT, 0.35))
	t.set_font("font", "LineEdit", font_semibold)
	return t


func _add_label_variant(t: Theme, variation: String, font: Font, size: int, color: Color) -> void:
	t.set_type_variation(variation, "Label")
	t.set_font("font", variation, font)
	t.set_font_size("font_size", variation, size)
	t.set_color("font_color", variation, color)


## Poignée de curseur : losange clair cerclé de sombre.
func _make_grabber(color: Color) -> Texture2D:
	var img := Image.create(20, 20, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for y in 20:
		for x in 20:
			var d := absf(x - 9.5) + absf(y - 9.5)
			if d <= 8.5:
				img.set_pixel(x, y, color if d < 6.5 else Color(0.04, 0.045, 0.042, 1.0))
	return ImageTexture.create_from_image(img)


## Case à cocher : carré creusé, coche pleine couleur braise.
func _make_check(on: bool) -> Texture2D:
	var img := Image.create(22, 22, false, Image.FORMAT_RGBA8)
	img.fill(Color.TRANSPARENT)
	for y in 22:
		for x in 22:
			var edge := x <= 0 or y <= 0 or x >= 21 or y >= 21
			if edge:
				img.set_pixel(x, y, BORDER_LIGHT if not on else ACCENT)
			elif on and x >= 5 and y >= 5 and x <= 16 and y <= 16:
				img.set_pixel(x, y, ACCENT.lerp(ACCENT_LIGHT, 1.0 - y / 22.0))
			else:
				img.set_pixel(x, y, Color(0.03, 0.035, 0.033, 0.95).lerp(Color(0.08, 0.09, 0.085, 0.95), y / 21.0))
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
	c.color = Color(BORDER_LIGHT, 0.45)
	c.custom_minimum_size = Vector2(0, 1)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return c


## Date de sauvegarde lisible : « 2026-12-06T18:32:10 » devient « 06/12/2026 à 18:32 ».
static func format_date(iso: String) -> String:
	var parts := iso.replace(" ", "T").split("T")
	var d := parts[0].split("-")
	if d.size() != 3:
		return iso
	var out := "%s/%s/%s" % [d[2], d[1], d[0]]
	if parts.size() > 1 and parts[1].length() >= 5:
		out += " à " + parts[1].substr(0, 5)
	return out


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
