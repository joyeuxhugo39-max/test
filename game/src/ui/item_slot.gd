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
## Silhouette affichée quand l'emplacement est vide (équipement).
var placeholder_icon: Texture2D = null
## Numéro de ceinture affiché en coin (0 = aucun).
var hotkey := 0
var active := false
## Info-bulle au survol (désactivée là où un panneau de détails la remplace).
var rich_tooltip := true
var _hover := false
var _drop_ok := false
var _known := false
var _last_id := ""
var _last_count := 0
var _anim: Tween
## Survol (0 -> 1) : l'icône grossit légèrement.
var lift := 0.0:
	set(v):
		lift = v
		queue_redraw()
## Éclat bref quand le contenu change (objet reçu, déposé).
var flash := 0.0:
	set(v):
		flash = v
		queue_redraw()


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
		_animate("lift", 1.0, 0.09))
	mouse_exited.connect(func() -> void:
		_hover = false
		_drop_ok = false
		hovered.emit(self, false)
		_animate("lift", 0.0, 0.14))


func _animate(prop: String, to: float, t: float) -> void:
	if not is_inside_tree():
		set(prop, to)
		return
	if _anim and _anim.is_valid():
		_anim.kill()
	_anim = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_anim.tween_property(self, prop, to, t)


func stack() -> ItemStack:
	return inventory.get_slot(index) if inventory else null


func refresh() -> void:
	var s := stack()
	tooltip_text = " " if s and rich_tooltip else ""
	var id := s.id if s else ""
	var count := s.count if s else 0
	if _known and id != "" and (id != _last_id or count > _last_count) and is_visible_in_tree():
		pulse()
	_known = true
	_last_id = id
	_last_count = count
	queue_redraw()


## Fait briller brièvement l'emplacement.
func pulse() -> void:
	if not is_inside_tree():
		return
	var tw := create_tween()
	flash = 1.0
	tw.tween_property(self, "flash", 0.0, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _draw() -> void:
	var r := Rect2(Vector2.ZERO, size)
	var s := stack()
	var def: ItemDef = s.def() if s else null
	var top := UITheme.SLOT_TOP.lerp(UITheme.SLOT_TOP_HOVER, lift)
	UITheme.draw_vgradient(self, r, top, UITheme.SLOT_BOTTOM)
	if def:
		# Teinte de catégorie montant du bas de la case.
		var cat := def.category_color()
		UITheme.draw_vgradient(self, Rect2(1, size.y * 0.5, size.x - 2, size.y * 0.5 - 1), Color(cat, 0.0), Color(cat, 0.16 + 0.06 * lift))
		# Rareté : coin coloré en haut à gauche (rien pour les objets communs).
		var rar := def.rarity()
		if rar > 0:
			var rc := def.rarity_color()
			var k := 9.0 + 3.0 * rar
			draw_colored_polygon(PackedVector2Array([Vector2(1, 1), Vector2(k, 1), Vector2(1, k)]), Color(rc, 0.85))
	draw_line(Vector2(1, 1.5), Vector2(size.x - 1, 1.5), Color(1, 1, 1, 0.05 + 0.04 * lift))
	var border := UITheme.BORDER.lerp(UITheme.BORDER_LIGHT, lift)
	if active:
		border = UITheme.ACCENT
	draw_rect(r.grow(-0.5), border, false, 1.0)
	if active:
		draw_rect(r.grow(-1.5), Color(UITheme.ACCENT, 0.45), false, 1.0)
		var k := minf(14.0, size.x * 0.2)
		for c in [[Vector2(0, 0), 1, 1], [Vector2(size.x, 0), -1, 1], [Vector2(0, size.y), 1, -1], [Vector2(size.x, size.y), -1, -1]]:
			var p: Vector2 = c[0]
			draw_line(p, p + Vector2(k * c[1], 0), Color("f2c46e"), 3.0)
			draw_line(p, p + Vector2(0, k * c[2]), Color("f2c46e"), 3.0)
	if _drop_ok:
		draw_rect(r.grow(-2), Color(UITheme.ACCENT, 0.16))
		draw_rect(r.grow(-2), Color(UITheme.ACCENT, 0.8), false, 2.0)
	if flash > 0.0:
		draw_rect(r.grow(-1), Color(1.0, 0.85, 0.55, 0.22 * flash))
		draw_rect(r.grow(-0.5), Color(1.0, 0.85, 0.55, 0.9 * flash), false, 2.0)
	if s == null:
		if placeholder_icon:
			var pad := size.x * 0.22
			draw_texture_rect(placeholder_icon, Rect2(pad, pad, size.x - pad * 2, size.y - pad * 2), false, Color(1, 1, 1, 0.1 + 0.06 * lift))
		elif placeholder != "":
			var f := UITheme.font_semibold
			var fs := 15
			var w := f.get_string_size(placeholder, HORIZONTAL_ALIGNMENT_CENTER, -1, fs).x
			draw_string(f, Vector2((size.x - w) * 0.5, size.y * 0.5 + 5), placeholder, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.TEXT_DARK)
		_draw_hotkey()
		return
	var tex := def.get_icon()
	if tex:
		var pad := size.x * (0.12 - 0.025 * lift)
		var ir := Rect2(pad, pad * 0.75, size.x - pad * 2, size.y - pad * 2)
		draw_texture_rect(tex, Rect2(ir.position + Vector2(2, 3), ir.size), false, Color(0, 0, 0, 0.45))
		draw_texture_rect(tex, ir, false)
	var font := UITheme.font_bold
	if s.count > 1:
		var txt := str(s.count)
		var fs := 19 if size.x >= 70 else 17
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(size.x - w - 6, size.y - 8)
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 5, Color(0, 0, 0, 0.9))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color("f2ead2"))
	if s.durability >= 0.0 and def.has_durability():
		var ratio := s.durability_ratio()
		var bw := size.x - 12
		draw_rect(Rect2(6, size.y - 7, bw, 3), Color(0, 0, 0, 0.75))
		draw_rect(Rect2(6, size.y - 7, bw * ratio, 3), ItemTooltip.durability_color(ratio))
	if def.is_firearm():
		var txt := "%d/%d" % [s.ammo, int(def.weapon.get("mag", 0))]
		var fs := 15
		var w := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var pos := Vector2(size.x - w - 5, 17)
		draw_string_outline(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.85))
		draw_string(font, pos, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, UITheme.WARN if s.ammo == 0 else UITheme.TEXT)
	_draw_hotkey()


func _draw_hotkey() -> void:
	if hotkey <= 0:
		return
	var font := UITheme.font_bold
	var txt := str(hotkey)
	var col := UITheme.ACCENT if active else UITheme.TEXT_DIM
	draw_rect(Rect2(1, 1, 17, 18), Color(0, 0, 0, 0.55))
	draw_string(font, Vector2(5, 16), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, col)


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
	if s == null or not rich_tooltip:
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
