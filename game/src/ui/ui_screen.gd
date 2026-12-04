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


func _init() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false


func _ready() -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.025, 0.02, 0.62)
	dim.set_anchors_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	panel = PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UITheme.panel_box())
	center.add_child(panel)
	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 12)
	panel.add_child(outer)
	header = HBoxContainer.new()
	outer.add_child(header)
	_title_label = UITheme.label(title.to_upper(), "ScreenTitleLabel")
	_title_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_title_label)
	var close := UITheme.button("×  Fermer")
	close.tooltip_text = "Échap"
	close.pressed.connect(request_close)
	header.add_child(close)
	outer.add_child(UITheme.separator())
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	outer.add_child(body)
	build()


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


func open() -> void:
	visible = true
	on_open()


## Touche Échap : renvoie true si l'écran l'a gérée lui-même (sous-page...).
func handle_back() -> bool:
	return false


func request_close() -> void:
	if not visible:
		return
	visible = false
	on_close()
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
