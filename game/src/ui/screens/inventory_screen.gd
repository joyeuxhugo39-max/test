class_name InventoryScreen
extends UIScreen
## Inventaire du joueur : équipement, ceinture, sac, poids transporté, détails
## de l'objet sélectionné et, si un conteneur est ouvert (coffre, sac au sol,
## caisse fouillée), son contenu avec transferts rapides.

var container: Inventory = null
var container_title := ""
var _equip_slots: Array[ItemSlot] = []
var _belt: InventoryGrid
var _bag: InventoryGrid
var _container_grid: InventoryGrid
var _container_box: VBoxContainer
var _container_label: Label
var _weight_bar: ProgressBar
var _weight_label: Label
var _slots_label: Label
var _armor_label: Label
var _details: VBoxContainer
var _hovered: ItemSlot = null
var _doll: Control
var _shown_key := ""

const DOLL_SLOT := 64.0
const DOLL_SIL := Rect2(61, 18, 150, 300)
## Coin haut-gauche de chaque emplacement et point visé sur la silhouette.
const DOLL_POS := {"head": Vector2(4, 14), "body": Vector2(4, 104), "legs": Vector2(4, 206),
	"back": Vector2(204, 74), "feet": Vector2(204, 260)}
const DOLL_TARGET := {"head": Vector2(122, 48), "body": Vector2(116, 130), "legs": Vector2(124, 232),
	"back": Vector2(160, 104), "feet": Vector2(150, 300)}
var _selected_inv: Inventory = null
var _selected_index := -1


func _init() -> void:
	super._init()
	screen_id = "inventory"
	title = "Inventaire"
	accepts_ground_drop = true


func build() -> void:
	var data := Game.player
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 22)
	body.add_child(row)

	# --- Équipement : silhouette entourée des emplacements --------------------------
	var eq_col := VBoxContainer.new()
	eq_col.custom_minimum_size = Vector2(272, 0)
	eq_col.add_theme_constant_override("separation", 8)
	row.add_child(eq_col)
	eq_col.add_child(UITheme.label("ÉQUIPEMENT", "SubHeaderLabel"))
	_doll = Control.new()
	_doll.custom_minimum_size = Vector2(272, 336)
	_doll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_doll.draw.connect(_draw_doll)
	eq_col.add_child(_doll)
	var sil := TextureRect.new()
	sil.texture = UITheme.ui_icon("silhouette")
	sil.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sil.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sil.position = DOLL_SIL.position
	sil.size = DOLL_SIL.size
	sil.modulate = Color(1, 1, 1, 0.075)
	sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_doll.add_child(sil)
	for i in PlayerData.EQUIP_SLOTS.size():
		var slot_name: String = PlayerData.EQUIP_SLOTS[i]
		var slot := ItemSlot.new().setup(data.equipment, i, DOLL_SLOT)
		slot.rich_tooltip = false
		slot.placeholder_icon = UITheme.ui_icon("equip_" + slot_name)
		slot.position = DOLL_POS[slot_name]
		slot.tooltip_text = ""
		slot.clicked.connect(_on_slot_clicked)
		slot.hovered.connect(_on_slot_hovered)
		_doll.add_child(slot)
		_equip_slots.append(slot)
	var stats := HBoxContainer.new()
	stats.add_theme_constant_override("separation", 14)
	eq_col.add_child(stats)
	var armor_box := HBoxContainer.new()
	armor_box.add_theme_constant_override("separation", 6)
	armor_box.add_child(UITheme.icon_rect(UITheme.ui_icon("armor"), 24))
	_armor_label = UITheme.label("")
	armor_box.add_child(_armor_label)
	armor_box.tooltip_text = "Protection : réduit les dégâts subis"
	armor_box.mouse_filter = Control.MOUSE_FILTER_PASS
	stats.add_child(armor_box)
	_slots_label = UITheme.label("", "SmallLabel")
	_slots_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	stats.add_child(_slots_label)
	var wrow := HBoxContainer.new()
	var wl := UITheme.label("CHARGE", "SmallLabel")
	wl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	wrow.add_child(wl)
	_weight_label = UITheme.label("", "SmallLabel")
	wrow.add_child(_weight_label)
	eq_col.add_child(wrow)
	_weight_bar = UITheme.progress_bar(UITheme.ACCENT, 8.0)
	eq_col.add_child(_weight_bar)

	# --- Ceinture et sac --------------------------------------------------------------
	var inv_col := VBoxContainer.new()
	inv_col.add_theme_constant_override("separation", 8)
	row.add_child(inv_col)
	var belt_head := HBoxContainer.new()
	var bl := UITheme.label("CEINTURE", "SubHeaderLabel")
	bl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	belt_head.add_child(bl)
	belt_head.add_child(UITheme.label("touches 1 à 6", "SmallLabel"))
	inv_col.add_child(belt_head)
	_belt = InventoryGrid.new()
	_belt.rich_tooltips = false
	_belt.show_hotkeys = true
	_belt.bind(data.inventory, 0, PlayerData.HOTBAR_SIZE, 6)
	_belt.slot_clicked.connect(_on_slot_clicked)
	_belt.slot_hovered.connect(_on_slot_hovered)
	inv_col.add_child(_belt)
	var bag_head := HBoxContainer.new()
	var bgl := UITheme.label("SAC", "SubHeaderLabel")
	bgl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bag_head.add_child(bgl)
	var sort := UITheme.button("Trier")
	sort.tooltip_text = "Regroupe et range le sac par catégorie"
	sort.pressed.connect(func() -> void: data.inventory.sort(PlayerData.HOTBAR_SIZE))
	bag_head.add_child(sort)
	inv_col.add_child(bag_head)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(6 * (ItemSlot.SIZE + 6) + 8, 4 * (ItemSlot.SIZE + 6) + 4)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	inv_col.add_child(scroll)
	_bag = InventoryGrid.new()
	_bag.rich_tooltips = false
	_bag.bind(data.inventory, PlayerData.HOTBAR_SIZE, -1, 6)
	_bag.slot_clicked.connect(_on_slot_clicked)
	_bag.slot_hovered.connect(_on_slot_hovered)
	scroll.add_child(_bag)
	var hint := UITheme.label("Glisser : déplacer  ·  Ctrl + glisser : la moitié  ·  Maj + clic : transfert rapide  ·  Clic droit : utiliser  ·  Glisser hors du panneau : jeter", "SmallLabel")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.custom_minimum_size = Vector2(540, 0)
	inv_col.add_child(hint)

	# --- Conteneur et détails -----------------------------------------------------
	var right := VBoxContainer.new()
	right.custom_minimum_size = Vector2(420, 0)
	right.add_theme_constant_override("separation", 8)
	row.add_child(right)
	_container_box = VBoxContainer.new()
	_container_box.add_theme_constant_override("separation", 8)
	right.add_child(_container_box)
	var ch := HBoxContainer.new()
	_container_label = UITheme.label("", "SubHeaderLabel")
	_container_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ch.add_child(_container_label)
	var take_all := UITheme.button("Tout prendre", "AccentButton")
	take_all.pressed.connect(_take_all)
	ch.add_child(take_all)
	var store := UITheme.button("Tout ranger")
	store.tooltip_text = "Dépose le contenu du sac (pas la ceinture)"
	store.pressed.connect(_store_all)
	ch.add_child(store)
	_container_box.add_child(ch)
	var cscroll := ScrollContainer.new()
	cscroll.custom_minimum_size = Vector2(4 * (ItemSlot.SIZE + 6) + 12, 3 * (ItemSlot.SIZE + 6) + 4)
	cscroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_container_box.add_child(cscroll)
	_container_grid = InventoryGrid.new()
	_container_grid.rich_tooltips = false
	_container_grid.slot_clicked.connect(_on_slot_clicked)
	_container_grid.slot_hovered.connect(_on_slot_hovered)
	cscroll.add_child(_container_grid)
	_container_box.add_child(UITheme.separator())
	_details = VBoxContainer.new()
	_details.add_theme_constant_override("separation", 6)
	right.add_child(_details)

	data.inventory.changed.connect(_refresh)
	data.equipment.changed.connect(_refresh)


func set_container(inv: Inventory, container_name: String) -> void:
	container = inv
	container_title = container_name
	set_title("Fouille : " + container_name if inv else "Inventaire")
	if inv:
		_container_grid.bind(inv, 0, -1, 4)
	else:
		_container_grid.bind(null)


func on_open() -> void:
	_container_box.visible = container != null
	_container_label.text = container_title.to_upper()
	_selected_inv = null
	_selected_index = -1
	_shown_key = ""
	_refresh()
	_belt.intro(0.02)
	_bag.intro(0.06)
	if container:
		_container_grid.intro(0.04)


func on_close() -> void:
	_hovered = null
	if container:
		container = null
		_container_grid.bind(null)
		set_title("Inventaire")
		Events.container_closed.emit()


func _refresh() -> void:
	if not is_inside_tree():
		return
	var data := Game.player
	for s in _equip_slots:
		s.refresh()
		var st := s.stack()
		var slot_name: String = PlayerData.EQUIP_SLOT_NAMES[PlayerData.EQUIP_SLOTS[s.index]]
		s.tooltip_text = "%s : %s" % [slot_name, st.def().name if st else "vide"]
	_doll.queue_redraw()
	_belt.refresh()
	_bag.refresh()
	var w := data.carried_weight()
	var cap := data.capacity()
	_weight_bar.max_value = cap
	_weight_bar.value = minf(w, cap)
	_weight_bar.add_theme_stylebox_override("fill", UITheme.flat_box(UITheme.BAD if w > cap else (UITheme.WARN if w > cap * 0.85 else UITheme.ACCENT), Color.TRANSPARENT, 0, 1, 0.0))
	_weight_label.text = "%.1f / %.0f kg%s" % [w, cap, "  ·  SURCHARGE" if w > cap else ""]
	_weight_label.add_theme_color_override("font_color", UITheme.BAD if w > cap else (UITheme.WARN if w > cap * 0.85 else UITheme.TEXT))
	var used := 0
	for st in data.inventory.slots:
		if st != null:
			used += 1
	_slots_label.text = "Sac : %d / %d cases" % [used, data.inventory.size()]
	_armor_label.text = "%d %%" % int(data.armor() * 100)
	_shown_key = ""
	_update_details()


# --- Interaction avec les emplacements ------------------------------------------------

func _on_slot_hovered(slot: ItemSlot, on: bool) -> void:
	if on:
		_hovered = slot
		_update_details()
	elif _hovered == slot:
		_hovered = null
		# Différé : passer d'une case à la voisine ne fait pas clignoter le panneau.
		_update_details.call_deferred()


## Traits reliant chaque emplacement à la partie du corps qu'il habille.
func _draw_doll() -> void:
	for i in PlayerData.EQUIP_SLOTS.size():
		var slot_name: String = PlayerData.EQUIP_SLOTS[i]
		var p: Vector2 = DOLL_POS[slot_name]
		var t: Vector2 = DOLL_TARGET[slot_name]
		var filled := Game.player.equipment.get_slot(i) != null
		var from := p + Vector2(DOLL_SLOT if p.x < t.x else 0.0, DOLL_SLOT * 0.5)
		var col := Color(UITheme.ACCENT, 0.55) if filled else Color(UITheme.BORDER_LIGHT, 0.4)
		var knee := Vector2(lerpf(from.x, t.x, 0.35), from.y)
		_doll.draw_line(from, knee, col, 1.0, true)
		_doll.draw_line(knee, t, col, 1.0, true)
		_doll.draw_circle(t, 3.0, col)


func _on_slot_clicked(slot: ItemSlot, button: int, shift: bool) -> void:
	var data := Game.player
	var s := slot.stack()
	if button == MOUSE_BUTTON_LEFT and not shift:
		_selected_inv = slot.inventory
		_selected_index = slot.index
		_update_details()
		return
	if s == null:
		return
	if shift and button == MOUSE_BUTTON_LEFT:
		_quick_move(slot)
		return
	if button == MOUSE_BUTTON_RIGHT:
		if slot.inventory == container:
			_quick_move(slot)
		elif slot.inventory == data.equipment:
			_unequip(slot.index)
		else:
			_use(slot.inventory, slot.index)


func _quick_move(slot: ItemSlot) -> void:
	var data := Game.player
	var s := slot.stack()
	if s == null:
		return
	var moved := 0
	if slot.inventory == container:
		var before := s.count
		var left := _give_stack(s)
		moved = before - left
		if left <= 0:
			container.set_slot(slot.index, null)
		else:
			s.count = left
			container.changed.emit()
	elif slot.inventory == data.equipment:
		_unequip(slot.index)
		return
	elif container:
		moved = slot.inventory.quick_transfer_to(slot.index, container)
	else:
		# Sans conteneur : échange entre ceinture et sac.
		if slot.index < PlayerData.HOTBAR_SIZE:
			moved = _move_within(slot.index, PlayerData.HOTBAR_SIZE)
		else:
			moved = _move_within(slot.index, 0, PlayerData.HOTBAR_SIZE)
	if moved > 0:
		Audio.ui("ui_drop")
	else:
		Audio.ui("ui_error")


## Les objets uniques (durabilité, munitions chargées) sont déplacés tels quels.
func _give_stack(s: ItemStack) -> int:
	var inv := Game.player.inventory
	var copy := s.copy()
	inv.add_stack(copy, PlayerData.HOTBAR_SIZE)
	if copy.count > 0:
		inv.add_stack(copy, 0)
	if copy.count < s.count:
		Events.item_received.emit(s.id, s.count - copy.count)
	return copy.count


func _move_within(index: int, from: int, to: int = -1) -> int:
	var inv := Game.player.inventory
	var end := inv.size() if to < 0 else to
	for i in range(from, end):
		var t := inv.get_slot(i)
		if t != null and t.can_merge_with(inv.get_slot(index)) and t.space_left() > 0:
			var c := inv.get_slot(index).count
			Inventory.transfer(inv, index, inv, i)
			return c
	for i in range(from, end):
		if inv.get_slot(i) == null:
			var c := inv.get_slot(index).count
			Inventory.transfer(inv, index, inv, i)
			return c
	return 0


func _use(inv: Inventory, index: int) -> void:
	var s := inv.get_slot(index)
	if s == null:
		return
	var def := s.def()
	var player: Player = Game.world.player if Game.world else null
	if player == null:
		return
	if def.is_wearable():
		if not player.equip_from(inv, index):
			Audio.ui("ui_error")
	elif def.is_consumable():
		if player.state != Player.State.FREE:
			Events.notify.emit("Action déjà en cours", "warn")
			return
		player.use_item(inv, index)
	elif def.is_placeable():
		if Game.world.has_method("start_placement"):
			request_close()
			Game.world.start_placement(inv, index)
	elif def.is_holdable() and inv == Game.player.inventory:
		if index >= PlayerData.HOTBAR_SIZE:
			_move_within(index, 0, PlayerData.HOTBAR_SIZE)
		else:
			player.select_hotbar(index)


func _unequip(index: int) -> void:
	var data := Game.player
	var s := data.equipment.get_slot(index)
	if s == null:
		return
	if index == PlayerData.BACK_SLOT and not data.can_change_backpack(null):
		Events.notify.emit("Videz d'abord les emplacements du sac", "warn")
		Audio.ui("ui_error")
		return
	# Cherche une place dans le sac (hors emplacements qui vont disparaître).
	var limit := data.slot_count_with(null) if index == PlayerData.BACK_SLOT else data.inventory.size()
	for i in range(PlayerData.HOTBAR_SIZE, limit):
		if data.inventory.get_slot(i) == null:
			Inventory.transfer(data.equipment, index, data.inventory, i)
			Audio.ui("ui_drop")
			return
	for i in PlayerData.HOTBAR_SIZE:
		if data.inventory.get_slot(i) == null:
			Inventory.transfer(data.equipment, index, data.inventory, i)
			return
	Events.notify.emit("Inventaire plein", "warn")


func _take_all() -> void:
	if container == null:
		return
	var took := 0
	for i in container.size():
		var s := container.get_slot(i)
		if s == null:
			continue
		var before := s.count
		var left := _give_stack(s)
		took += before - left
		if left <= 0:
			container.slots[i] = null
		else:
			s.count = left
	container.changed.emit()
	Game.player.inventory.changed.emit()
	if took > 0:
		Audio.ui("ui_drop")
	if not container.is_empty():
		Events.notify.emit("Pas assez de place pour tout prendre", "warn")
	elif took > 0:
		request_close()


func _store_all() -> void:
	if container == null:
		return
	var inv := Game.player.inventory
	for i in range(PlayerData.HOTBAR_SIZE, inv.size()):
		if inv.get_slot(i) != null:
			inv.quick_transfer_to(i, container)
	Audio.ui("ui_drop")


func _unhandled_key_input(event: InputEvent) -> void:
	if not visible or _hovered == null or _hovered.stack() == null:
		return
	for k in PlayerData.HOTBAR_SIZE:
		if event.is_action_pressed("hotbar_%d" % (k + 1)):
			# Survol + touche 1-6 : range l'objet dans cet emplacement de ceinture.
			var inv := Game.player.inventory
			if _hovered.inventory == inv and _hovered.index == k:
				return
			if Inventory.transfer(_hovered.inventory, _hovered.index, inv, k):
				Audio.ui("ui_drop")
			get_viewport().set_input_as_handled()
			return


# --- Détails de l'objet sélectionné --------------------------------------------------

## Les détails suivent le survol ; à défaut, l'objet sélectionné (clic).
func _update_details() -> void:
	if not is_inside_tree():
		return
	var src_inv := _selected_inv
	var src_index := _selected_index
	if _hovered and is_instance_valid(_hovered) and _hovered.stack():
		src_inv = _hovered.inventory
		src_index = _hovered.index
	var s: ItemStack = src_inv.get_slot(src_index) if src_inv else null
	var key := "%d:%d:%s:%d:%d" % [src_inv.get_instance_id() if src_inv else 0, src_index, s.id if s else "", s.count if s else 0,
		int(src_inv == _selected_inv and src_index == _selected_index)]
	if key == _shown_key:
		return
	_shown_key = key
	for c in _details.get_children():
		c.queue_free()
	if s == null:
		var l := UITheme.label("Sélectionnez un objet pour voir ses détails.", "NoteLabel")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_details.add_child(l)
		return
	var def := s.def()
	_details.add_child(ItemTooltip.build(s, 410.0))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_details.add_child(actions)
	var inv := src_inv
	var idx := src_index
	if inv != _selected_inv or idx != _selected_index:
		var h := UITheme.label("Clic : sélectionner pour agir sur cet objet", "SmallLabel")
		h.add_theme_color_override("font_color", UITheme.TEXT_DARK)
		actions.add_child(h)
		return
	if inv == Game.player.equipment:
		var b := UITheme.button("Retirer")
		b.pressed.connect(func() -> void: _unequip(idx))
		actions.add_child(b)
	elif inv != container:
		if def.is_consumable():
			var b := UITheme.button("Utiliser", "AccentButton")
			b.pressed.connect(func() -> void: _use(inv, idx))
			actions.add_child(b)
		elif def.is_wearable():
			var b := UITheme.button("Équiper", "AccentButton")
			b.pressed.connect(func() -> void: _use(inv, idx))
			actions.add_child(b)
		elif def.is_placeable():
			var b := UITheme.button("Installer", "AccentButton")
			b.pressed.connect(func() -> void: _use(inv, idx))
			actions.add_child(b)
		if def.is_firearm() and s.ammo > 0:
			var b := UITheme.button("Décharger")
			b.pressed.connect(func() -> void:
				var n := s.ammo
				s.ammo = 0
				var left := Game.player.give(str(def.weapon.get("ammo", "")), n)
				if left > 0:
					Game.drop_items_near_player([ItemStack.create(str(def.weapon.get("ammo", "")), left)])
				inv.changed.emit())
			actions.add_child(b)
	if s.count > 1 and inv != Game.player.equipment:
		var b := UITheme.button("Diviser")
		b.tooltip_text = "Sépare la pile en deux"
		b.pressed.connect(func() -> void:
			var free := inv.first_empty(PlayerData.HOTBAR_SIZE if inv == Game.player.inventory else 0)
			if free < 0:
				Events.notify.emit("Aucun emplacement libre", "warn")
				return
			Inventory.transfer(inv, idx, inv, free, s.count / 2))
		actions.add_child(b)
	if inv != container:
		var drop := UITheme.button("Jeter")
		drop.pressed.connect(func() -> void:
			if inv == Game.player.equipment and idx == PlayerData.BACK_SLOT and not Game.player.can_change_backpack(null):
				Events.notify.emit("Videz d'abord les emplacements du sac", "warn")
				return
			var taken := inv.take_from_slot(idx)
			if taken:
				Game.drop_items_near_player([taken])
				Events.notify.emit("%s déposé au sol" % taken.def().name, "info"))
		actions.add_child(drop)
