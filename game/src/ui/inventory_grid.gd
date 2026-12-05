class_name InventoryGrid
extends GridContainer
## Grille d'emplacements liée à un Inventory (ou à une plage de ses emplacements).
## Se reconstruit quand la taille de l'inventaire change.

signal slot_clicked(slot: ItemSlot, button: int, shift: bool)
signal slot_hovered(slot: ItemSlot, on: bool)

var inventory: Inventory
var from := 0
var to := -1   ## exclusif ; -1 = jusqu'au bout
var slot_size := ItemSlot.SIZE
var show_hotkeys := false
## Info-bulles au survol des cases.
var rich_tooltips := true
var slots: Array[ItemSlot] = []


func bind(inv: Inventory, first: int = 0, last: int = -1, cols: int = 6, cell: float = ItemSlot.SIZE) -> void:
	if inventory and inventory.changed.is_connected(_on_changed):
		inventory.changed.disconnect(_on_changed)
	inventory = inv
	from = first
	to = last
	columns = cols
	slot_size = cell
	add_theme_constant_override("h_separation", 6)
	add_theme_constant_override("v_separation", 6)
	if inventory:
		inventory.changed.connect(_on_changed)
	_rebuild()


func _exit_tree() -> void:
	if inventory and inventory.changed.is_connected(_on_changed):
		inventory.changed.disconnect(_on_changed)


func _range_end() -> int:
	return inventory.size() if to < 0 else mini(to, inventory.size())


func _rebuild() -> void:
	for c in get_children():
		c.queue_free()
	slots.clear()
	if inventory == null:
		return
	for i in range(from, _range_end()):
		var s := ItemSlot.new().setup(inventory, i, slot_size)
		if show_hotkeys and i < PlayerData.HOTBAR_SIZE:
			s.hotkey = i + 1
		s.rich_tooltip = rich_tooltips
		s.clicked.connect(func(slot: ItemSlot, button: int, shift: bool) -> void: slot_clicked.emit(slot, button, shift))
		s.hovered.connect(func(slot: ItemSlot, on: bool) -> void: slot_hovered.emit(slot, on))
		add_child(s)
		slots.append(s)
	refresh()


func _on_changed() -> void:
	if slots.size() != _range_end() - from:
		_rebuild()
	else:
		refresh()


func refresh() -> void:
	for s in slots:
		s.active = inventory == Game.player.inventory and s.index == Game.player.active_slot
		s.refresh()


## Apparition en cascade des cases (ouverture d'un écran).
func intro(base_delay: float = 0.0) -> void:
	if slots.is_empty() or not is_inside_tree():
		return
	var tw := create_tween().set_parallel()
	for i in slots.size():
		var s := slots[i]
		s.modulate.a = 0.0
		tw.tween_property(s, "modulate:a", 1.0, 0.16).set_delay(base_delay + i * 0.009)
