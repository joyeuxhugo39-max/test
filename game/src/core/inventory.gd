class_name Inventory
extends RefCounted
## Conteneur d'objets à emplacements (inventaire du joueur, coffres, butin, équipement).
##
## Chaque emplacement contient une ItemStack ou null. Un filtre optionnel
## (slot_filter) restreint les objets acceptés par emplacement : c'est ainsi
## que les emplacements d'équipement n'acceptent que le bon type de vêtement.

signal changed

var slots: Array = []
var title: String = ""
## func(slot_index: int, stack: ItemStack) -> bool
var slot_filter: Callable = Callable()


func _init(size: int = 0, inventory_title: String = "") -> void:
	slots.resize(size)
	title = inventory_title


func size() -> int:
	return slots.size()


func get_slot(i: int) -> ItemStack:
	if i < 0 or i >= slots.size():
		return null
	return slots[i]


func set_slot(i: int, stack: ItemStack) -> void:
	if i < 0 or i >= slots.size():
		return
	slots[i] = stack if (stack != null and stack.count > 0) else null
	changed.emit()


func accepts(i: int, stack: ItemStack) -> bool:
	if stack == null:
		return true
	if i < 0 or i >= slots.size():
		return false
	if slot_filter.is_valid():
		return slot_filter.call(i, stack)
	return true


func is_empty() -> bool:
	for s in slots:
		if s != null:
			return false
	return true


func first_empty(from: int = 0) -> int:
	for i in range(from, slots.size()):
		if slots[i] == null:
			return i
	return -1


func count_item(item_id: String) -> int:
	var total := 0
	for s in slots:
		if s != null and s.id == item_id:
			total += s.count
	return total


## requirements : [{"id": ..., "count": ...}]
func has_all(requirements: Array) -> bool:
	for r in requirements:
		if count_item(str(r["id"])) < int(r["count"]):
			return false
	return true


func total_weight() -> float:
	var w := 0.0
	for s in slots:
		if s != null:
			w += s.total_weight()
	return w


## Nombre d'objets de ce type qui peuvent encore entrer.
func space_for(item_id: String, from: int = 0) -> int:
	var def := Database.get_item(item_id)
	if def == null:
		return 0
	var space := 0
	var probe := ItemStack.create(item_id, 1)
	for i in range(from, slots.size()):
		var s: ItemStack = slots[i]
		if s == null:
			if accepts(i, probe):
				space += def.max_stack
		elif s.id == item_id and def.max_stack > 1:
			space += s.space_left()
	return space


## Ajoute une pile (fusionne d'abord avec les piles existantes).
## La pile passée est modifiée ; renvoie le nombre d'objets qui n'ont pas pu entrer.
func add_stack(stack: ItemStack, from: int = 0) -> int:
	if stack == null or stack.count <= 0:
		return 0
	var changed_any := false
	if stack.max_stack() > 1:
		for i in range(from, slots.size()):
			var s: ItemStack = slots[i]
			if s != null and s.can_merge_with(stack) and s.space_left() > 0:
				var moved := mini(s.space_left(), stack.count)
				s.count += moved
				stack.count -= moved
				changed_any = true
				if stack.count <= 0:
					break
	while stack.count > 0:
		var idx := -1
		for i in range(from, slots.size()):
			if slots[i] == null and accepts(i, stack):
				idx = i
				break
		if idx == -1:
			break
		var moved := mini(stack.max_stack(), stack.count)
		var part := stack.split(moved)
		slots[idx] = part
		changed_any = true
	if changed_any:
		changed.emit()
	return stack.count


func add_item(item_id: String, amount: int = 1, from: int = 0) -> int:
	if not Database.has_item(item_id) or amount <= 0:
		return amount
	var stack := ItemStack.create(item_id, amount)
	return add_stack(stack, from)


## Retire `amount` objets (en commençant par la fin de l'inventaire). Renvoie le nombre retiré.
func remove_item(item_id: String, amount: int) -> int:
	var removed := 0
	for i in range(slots.size() - 1, -1, -1):
		if removed >= amount:
			break
		var s: ItemStack = slots[i]
		if s != null and s.id == item_id:
			var take := mini(s.count, amount - removed)
			s.count -= take
			removed += take
			if s.count <= 0:
				slots[i] = null
	if removed > 0:
		changed.emit()
	return removed


func remove_all(requirements: Array) -> void:
	for r in requirements:
		remove_item(str(r["id"]), int(r["count"]))


## Retire `amount` objets d'un emplacement précis et renvoie la pile retirée.
func take_from_slot(i: int, amount: int = -1) -> ItemStack:
	var s := get_slot(i)
	if s == null:
		return null
	if amount < 0 or amount >= s.count:
		slots[i] = null
		changed.emit()
		return s
	var part := s.split(amount)
	changed.emit()
	return part


## Déplace (ou fusionne, ou échange) le contenu d'un emplacement vers un autre,
## éventuellement entre deux inventaires. count < 0 : toute la pile.
## Renvoie true si quelque chose a bougé.
static func transfer(src: Inventory, si: int, dst: Inventory, di: int, amount: int = -1) -> bool:
	var s := src.get_slot(si)
	if s == null or di < 0 or di >= dst.size():
		return false
	if src == dst and si == di:
		return false
	if amount < 0 or amount > s.count:
		amount = s.count
	var d := dst.get_slot(di)
	if not dst.accepts(di, s):
		return false
	if d == null:
		if amount == s.count:
			src.slots[si] = null
			dst.slots[di] = s
		else:
			dst.slots[di] = s.split(amount)
	elif d.can_merge_with(s):
		var moved := mini(d.space_left(), amount)
		if moved <= 0:
			return false
		d.count += moved
		s.count -= moved
		if s.count <= 0:
			src.slots[si] = null
	else:
		# Échange complet (uniquement si on déplace toute la pile).
		if amount != s.count or not src.accepts(si, d):
			return false
		src.slots[si] = d
		dst.slots[di] = s
	src.changed.emit()
	if dst != src:
		dst.changed.emit()
	return true


## Envoie toute la pile d'un emplacement vers un autre inventaire (transfert rapide).
## Renvoie le nombre d'objets transférés.
func quick_transfer_to(i: int, other: Inventory, other_from: int = 0) -> int:
	var s := get_slot(i)
	if s == null:
		return 0
	var before := s.count
	var leftover := other.add_stack(s, other_from)
	if leftover <= 0:
		slots[i] = null
	changed.emit()
	return before - leftover


## Trie l'inventaire (à partir de `from`, pour ne pas toucher la ceinture) :
## regroupe les piles incomplètes puis ordonne par catégorie, nom et quantité.
func sort(from: int = 0) -> void:
	var items: Array = []
	for i in range(from, slots.size()):
		if slots[i] != null:
			items.append(slots[i])
			slots[i] = null
	# Fusion des piles du même objet.
	var merged: Array = []
	for s in items:
		var placed := false
		for m in merged:
			if m.can_merge_with(s) and m.space_left() > 0:
				var moved := mini(m.space_left(), s.count)
				m.count += moved
				s.count -= moved
				if s.count <= 0:
					placed = true
					break
		if not placed and s.count > 0:
			merged.append(s)
	merged.sort_custom(_sort_compare)
	var idx := from
	for s in merged:
		while idx < slots.size() and not accepts(idx, s):
			idx += 1
		if idx >= slots.size():
			break
		slots[idx] = s
		idx += 1
	changed.emit()


static func _sort_compare(a: ItemStack, b: ItemStack) -> bool:
	var da := a.def()
	var db := b.def()
	var ca := ItemDef.CATEGORY_ORDER.find(da.category)
	var cb := ItemDef.CATEGORY_ORDER.find(db.category)
	if ca != cb:
		return ca < cb
	if da.name != db.name:
		return da.name < db.name
	return a.count > b.count


## Change la taille. Les piles des emplacements supprimés sont renvoyées.
func resize(new_size: int) -> Array:
	var overflow: Array = []
	if new_size < slots.size():
		for i in range(new_size, slots.size()):
			if slots[i] != null:
				overflow.append(slots[i])
	slots.resize(new_size)
	changed.emit()
	return overflow


func clear() -> void:
	for i in slots.size():
		slots[i] = null
	changed.emit()


func to_array() -> Array:
	var out: Array = []
	for s in slots:
		out.append(s.to_dict() if s != null else {})
	return out


func load_array(data: Array) -> void:
	for i in slots.size():
		slots[i] = null
	for i in mini(data.size(), slots.size()):
		if data[i] is Dictionary and not data[i].is_empty():
			slots[i] = ItemStack.from_dict(data[i])
	changed.emit()
