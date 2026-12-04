class_name ItemSlot
extends Control
## Emplacement d'inventaire affichant une pile d'objets.
##
## - glisser-déposer vers un autre emplacement (Ctrl : la moitié de la pile) ;
## - Maj + clic : transfert rapide vers l'autre inventaire ouvert ;
## - clic droit : utiliser / équiper ;
## - info-bulle détaillée au survol.

signal clicked(slot: ItemSlot, button: int, shift: bool)
signal hovered(slot: ItemSlot, on: bool)

const SIZE := 82.0

var inventory: Inventory
var index := 0
## Texte affiché quand l'emplacement est vide (ex. « Tête » pour l'équipement).
var placeholder := ""
## Numéro de ceinture affiché en coin (0 = aucun).
var hotkey := 0
var active := false
var _hover := false
var _drop_ok := false


func setup(inv: Inventory, i: int, slot_size: float = SIZE) -> ItemSlot:
	inventory = inv
	index = i
	custom_minimum_size = Vector2(slot_size, slot_size)
	mouse_filter = Control.MOUSE_FILTER_STOP
	return self


func _ready() -> void:
	mouse_entered.connect(func() -> void:
		_hover = true
		hovered.emit(self, true)
		queue_redraw())
	mouse_exited.connect(func() -> void:
		_hover = false
		_drop_ok = false
		hovered.emit(self, false)
		queue_redraw())


func stack() -> ItemStack:
	return inventory.get_slot(index) if inventory else null


func refresh() -> void:
	var s := stack()
	tooltip_text = " " if s else ""
	queue_redraw()


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var s := stack()
	var bg := UITheme.SLOT_HOVER if _hover else UITheme.SLOT
	draw_style_box(UITheme.flat_box(bg, UITheme.ACCENT if active else (UITheme.BORDER_LIGHT if _hover else UITheme.BORDER), 2 if active else 1, 3), r)
	# Léger dégradé intérieur
	draw_rect(Rect2(2, 2, size.x - 4, size.y * 0.45), Color(1, 1, 1, 0.025))
	if _drop_ok:
		draw_rect(r.grow(-2), Color(UITheme.ACCENT, 0.18))
	if s == null:
		if placeholder != "":
			var f := UITheme.font_semibold
			var fs := 15
			var w := f.get_string_size(placeholder, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			draw_string(f, Vector2((size.x - w) * 0.5, size.y * 0.5 + 5), placeholder, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.TEXT_DARK)
		_draw_hotkey()
		return
	var def := s.def()
	# Liseré de catégorie
	draw_rect(Rect2(3, size.y - 5, size.x - 6, 2), Color(def.category_color(), 0.55))
	var tex := def.get_icon()
	if tex:
		var pad := size.x * 0.1
		draw_texture_rect(tex, Rect2(pad, pad * 0.8, size.x - pad * 2, size.y - pad * 2), false)
	var font := UITheme.font_bold
	if s.count > 1:
		var txt := str(s.count)
		var fs := 20
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(size.x - w - 6, size.y - 9)
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.85))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.TEXT)
	if s.durability >= 0.0 and def.has_durability():
		var ratio := s.durability_ratio()
		var bw := size.x - 14
		draw_rect(Rect2(7, size.y - 12, bw, 4), Color(0, 0, 0, 0.7))
		draw_rect(Rect2(7, size.y - 12, bw * ratio, 4), ItemTooltip.durability_color(ratio))
	if def.is_firearm():
		var txt := "%d/%d" % [s.ammo, int(def.weapon.get("mag", 0))]
		var pos := Vector2(6, 20)
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.85))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UITheme.WARN if s.ammo == 0 else UITheme.TEXT)
	_draw_hotkey()


func _draw_hotkey() -> void:
	if hotkey <= 0:
		return
	var font := UITheme.font_bold
	var pos := Vector2(size.x - 16, 19)
	draw_string_outline(font, pos, str(hotkey), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 4, Color(0, 0, 0, 0.8))
	draw_string(font, pos, str(hotkey), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, UITheme.ACCENT if active else UITheme.TEXT_DIM)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed:
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.double_click:
			clicked.emit(self, MOUSE_BUTTON_RIGHT, false)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT and mb.shift_pressed:
			clicked.emit(self, MOUSE_BUTTON_LEFT, true)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			clicked.emit(self, MOUSE_BUTTON_RIGHT, mb.shift_pressed)
			accept_event()
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			clicked.emit(self, MOUSE_BUTTON_LEFT, false)


func _make_custom_tooltip(_for_text: String) -> Object:
	var s := stack()
	if s == null:
		return null
	return ItemTooltip.build(s)


# --- Glisser-déposer ------------------------------------------------------------------

func _get_drag_data(_at_position: Vector2) -> Variant:
	var s := stack()
	if s == null:
		return null
	var amount := s.count
	if Input.is_key_pressed(KEY_CTRL) and s.count > 1:
		amount = ceili(s.count / 2.0)
	var preview := Control.new()
	var icon := TextureRect.new()
	icon.texture = s.def().get_icon()
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.size = Vector2(size.x, size.y) * 0.9
	icon.position = -icon.size * 0.5
	icon.modulate = Color(1, 1, 1, 0.85)
	preview.add_child(icon)
	if amount > 1:
		var l := UITheme.label(str(amount), "HeaderLabel")
		l.position = icon.position + Vector2(icon.size.x - 26, icon.size.y - 30)
		preview.add_child(l)
	set_drag_preview(preview)
	Audio.ui("ui_pick")
	return {"type": "item", "inventory": inventory, "index": index, "amount": amount}


func _can_drop_data(_at_position: Vector2, data: Variant) -> bool:
	var ok := _accepts_drop(data)
	if ok != _drop_ok:
		_drop_ok = ok
		queue_redraw()
	return ok


func _accepts_drop(data: Variant) -> bool:
	if not (data is Dictionary) or data.get("type", "") != "item" or inventory == null:
		return false
	var src: Inventory = data["inventory"]
	var s := src.get_slot(int(data["index"]))
	if s == null:
		return false
	if src == inventory and int(data["index"]) == index:
		return false
	return inventory.accepts(index, s)


func _drop_data(_at_position: Vector2, data: Variant) -> void:
	_drop_ok = false
	var src: Inventory = data["inventory"]
	var si := int(data["index"])
	if not _backpack_change_allowed(src, si):
		Events.notify.emit("Videz d'abord les emplacements du sac", "warn")
		Audio.ui("ui_error")
		return
	if Inventory.transfer(src, si, inventory, index, int(data["amount"])):
		Audio.ui("ui_drop")
	else:
		Audio.ui("ui_error")
	queue_redraw()


## Changer de sac à dos ne doit pas faire disparaître des objets : on vérifie
## que les emplacements supprimés sont vides.
func _backpack_change_allowed(src: Inventory, si: int) -> bool:
	var data := Game.player
	var eq := data.equipment
	var back := PlayerData.BACK_SLOT
	if inventory == eq and index == back:
		return data.can_change_backpack(src.get_slot(si))
	if src == eq and si == back:
		var target := inventory.get_slot(index)
		if target != null and target.def().is_wearable() and str(target.def().wear.get("slot", "")) == "back":
			return data.can_change_backpack(target)
		return data.can_change_backpack(null)
	return true
