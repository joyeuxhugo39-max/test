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

	# --- Équipement -----------------------------------------------------------------
	var eq_col := VBoxContainer.new()
	eq_col.custom_minimum_size = Vector2(250, 0)
	eq_col.add_theme_constant_override("separation", 8)
	row.add_child(eq_col)
	eq_col.add_child(UITheme.label("ÉQUIPEMENT", "SubHeaderLabel"))
	for i in PlayerData.EQUIP_SLOTS.size():
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		var slot := ItemSlot.new().setup(data.equipment, i, 70.0)
		slot.clicked.connect(_on_slot_clicked)
		slot.hovered.connect(_on_slot_hovered)
		line.add_child(slot)
		var info := VBoxContainer.new()
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		info.add_child(UITheme.label(PlayerData.EQUIP_SLOT_NAMES[PlayerData.EQUIP_SLOTS[i]].to_upper(), "SmallLabel"))
		var name_label := UITheme.label("—")
		name_label.name = "Name"
		info.add_child(name_label)
		line.add_child(info)
		eq_col.add_child(line)
		_equip_slots.append(slot)
	eq_col.add_child(UITheme.separator())
	_armor_label = UITheme.label("")
	eq_col.add_child(_armor_label)
	_slots_label = UITheme.label("", "SmallLabel")
	eq_col.add_child(_slots_label)
	eq_col.add_child(UITheme.label("POIDS", "SmallLabel"))
	_weight_bar = UITheme.progress_bar(UITheme.ACCENT, 10.0)
	eq_col.add_child(_weight_bar)
	_weight_label = UITheme.label("")
	eq_col.add_child(_weight_label)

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
	_refresh()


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
		var lbl: Label = s.get_parent().get_child(1).get_node("Name")
		lbl.text = st.def().name if st else "—"
		lbl.add_theme_color_override("font_color", UITheme.TEXT if st else UITheme.TEXT_DARK)
	_belt.refresh()
	_bag.refresh()
	var w := data.carried_weight()
	var cap := data.capacity()
	_weight_bar.max_value = cap
	_weight_bar.value = minf(w, cap)
	_weight_bar.add_theme_stylebox_override("fill", UITheme.flat_box(UITheme.BAD if w > cap else (UITheme.WARN if w > cap * 0.85 else UITheme.ACCENT), Color.TRANSPARENT, 0, 1, 0.0))
	_weight_label.text = "%.1f / %.0f kg%s" % [w, cap, "  — SURCHARGE" if w > cap else ""]
	_weight_label.add_theme_color_override("font_color", UITheme.BAD if w > cap else UITheme.TEXT)
	var used := 0
	for st in data.inventory.slots:
		if st != null:
			used += 1
	_slots_label.text = "Emplacements : %d / %d" % [used, data.inventory.size()]
	_armor_label.text = "Protection : %d %%" % int(data.armor() * 100)
	_update_details()


# --- Interaction avec les emplacements ------------------------------------------------

func _on_slot_hovered(slot: ItemSlot, on: bool) -> void:
	if on:
		_hovered = slot
	elif _hovered == slot:
		_hovered = null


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

func _update_details() -> void:
	for c in _details.get_children():
		c.queue_free()
	var s: ItemStack = _selected_inv.get_slot(_selected_index) if _selected_inv else null
	if s == null:
		var l := UITheme.label("Sélectionnez un objet pour voir ses détails.", "NoteLabel")
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_details.add_child(l)
		return
	var def := s.def()
	_details.add_child(ItemTooltip.build(s))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	_details.add_child(actions)
	var inv := _selected_inv
	var idx := _selected_index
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
