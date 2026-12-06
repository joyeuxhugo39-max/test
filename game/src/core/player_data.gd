class_name PlayerData
extends RefCounted
## Toutes les données persistantes du joueur : statistiques, inventaire,
## équipement, progression, recettes connues, statistiques de partie.
##
## Les HOTBAR_SIZE premiers emplacements de l'inventaire forment la ceinture
## (raccourcis 1 à 6). L'objet de l'emplacement actif est tenu en main.

const HOTBAR_SIZE := 6
const BASE_SLOTS := 20
const BASE_CAPACITY := 35.0
const EQUIP_SLOTS := ["head", "body", "legs", "feet", "back"]
const EQUIP_SLOT_NAMES := {"head": "Tête", "body": "Torse", "legs": "Jambes", "feet": "Pieds", "back": "Dos"}
const BACK_SLOT := 4

var stats := PlayerStats.new()
var inventory := Inventory.new(BASE_SLOTS, "Inventaire")
var equipment := Inventory.new(EQUIP_SLOTS.size(), "Équipement")
var progression := Progression.new()
## Emplacement de ceinture sélectionné (-1 : mains nues).
var active_slot := -1
## Plans découverts (recettes qui ne se débloquent pas seulement par niveau).
var known_blueprints: Dictionary = {}
## Compteurs pour l'écran de personnage.
var counters: Dictionary = {"kills": 0, "crafted": 0, "harvested": 0, "deaths": 0, "looted": 0, "distance": 0.0}
var name := "Survivant"
## Caches signalées par les carnets lus : identifiants des zones (voir Exploration).
var rumors: Array = []


func _init() -> void:
	equipment.slot_filter = _equip_filter


func _equip_filter(i: int, stack: ItemStack) -> bool:
	var d := stack.def()
	return d != null and d.is_wearable() and str(d.wear.get("slot", "")) == EQUIP_SLOTS[i]


func equipped(slot_name: String) -> ItemStack:
	return equipment.get_slot(EQUIP_SLOTS.find(slot_name))


func capacity() -> float:
	var c := BASE_CAPACITY + progression.bonus("carry_capacity")
	for s in equipment.slots:
		if s != null:
			c += float(s.def().wear.get("capacity", 0.0))
	return c


func slot_count_with(back_stack: ItemStack) -> int:
	var n := BASE_SLOTS
	if back_stack != null:
		n += int(back_stack.def().wear.get("slots", 0))
	return n


func slot_count() -> int:
	return slot_count_with(equipment.get_slot(BACK_SLOT))


func carried_weight() -> float:
	var w := inventory.total_weight()
	for s in equipment.slots:
		if s != null:
			w += s.total_weight()
	return w


func is_overloaded() -> bool:
	return carried_weight() > capacity()


func armor() -> float:
	var a := 0.0
	for s in equipment.slots:
		if s != null:
			a += float(s.def().wear.get("armor", 0.0))
	return clampf(a, 0.0, 0.75)


func protects_from(effect_id: String) -> bool:
	for s in equipment.slots:
		if s != null and s.def().wear.get("protect", []).has(effect_id):
			return true
	return false


## Objet tenu en main (arme ou outil), ou null.
func held_stack() -> ItemStack:
	if active_slot < 0 or active_slot >= HOTBAR_SIZE:
		return null
	var s := inventory.get_slot(active_slot)
	if s == null or not s.def().is_holdable():
		return null
	return s


## Vérifie qu'un changement de sac à dos ne fait pas perdre d'objets.
func can_change_backpack(new_back: ItemStack) -> bool:
	var new_size := slot_count_with(new_back)
	if new_size >= inventory.size():
		return true
	var overflow := 0
	for i in range(new_size, inventory.size()):
		if inventory.get_slot(i) != null:
			overflow += 1
	var free := 0
	for i in range(HOTBAR_SIZE, new_size):
		if inventory.get_slot(i) == null:
			free += 1
	return free >= overflow


## Ajuste le nombre d'emplacements à l'équipement porté. Les objets des
## emplacements supprimés sont replacés si possible ; le reste est renvoyé.
func update_slots() -> Array:
	var target := slot_count()
	if target == inventory.size():
		return []
	if target > inventory.size():
		inventory.resize(target)
		return []
	var moving: Array = []
	for i in range(target, inventory.size()):
		var s := inventory.get_slot(i)
		if s != null:
			moving.append(s)
			inventory.slots[i] = null
	inventory.resize(target)
	var leftover: Array = []
	for s in moving:
		if inventory.add_stack(s, HOTBAR_SIZE) > 0:
			leftover.append(s)
	return leftover


## Met à jour les multiplicateurs issus des compétences.
func apply_skill_modifiers() -> void:
	stats.hunger_mult = maxf(0.3, 1.0 - progression.bonus("hunger_rate"))
	stats.thirst_mult = maxf(0.3, 1.0 - progression.bonus("thirst_rate"))
	stats.stamina_cost_mult = maxf(0.4, 1.0 - progression.bonus("stamina_cost"))
	stats.bonus_max_stamina = progression.bonus("max_stamina")
	stats.max_health = 100.0 + progression.bonus("max_health")
	stats.health = minf(stats.health, stats.max_health)


## Donne des objets au joueur (dans l'inventaire). Renvoie la quantité qui n'a pas pu entrer.
func give(item_id: String, amount: int) -> int:
	if not Database.has_item(item_id) or amount <= 0:
		return amount
	var stack := ItemStack.create(item_id, amount)
	# 1) compléter les piles déjà présentes dans la ceinture ;
	for i in HOTBAR_SIZE:
		var s := inventory.get_slot(i)
		if s != null and s.can_merge_with(stack) and s.space_left() > 0:
			var moved := mini(s.space_left(), stack.count)
			s.count += moved
			stack.count -= moved
	# 2) armes et outils : un emplacement libre de la ceinture s'il y en a un ;
	if stack.count > 0 and stack.def().is_holdable() and inventory.count_item(item_id) == 0:
		for i in HOTBAR_SIZE:
			if inventory.get_slot(i) == null:
				inventory.set_slot(i, stack.split(mini(stack.count, stack.max_stack())))
				break
	# 3) le sac, puis la ceinture en dernier recours.
	if stack.count > 0:
		inventory.add_stack(stack, HOTBAR_SIZE)
	if stack.count > 0:
		inventory.add_stack(stack, 0)
	inventory.changed.emit()
	var leftover := stack.count
	var received := amount - leftover
	if received > 0:
		Events.item_received.emit(item_id, received)
	return leftover


## Une recette est-elle disponible (niveau atteint et plan connu si nécessaire) ?
func recipe_unlocked(recipe: Dictionary) -> bool:
	if progression.level < int(recipe.get("level", 1)):
		return false
	if recipe.get("blueprint", false) and not known_blueprints.has(str(recipe.get("id", ""))):
		return false
	return true


func to_dict() -> Dictionary:
	return {
		"name": name,
		"stats": stats.to_dict(),
		"inventory": inventory.to_array(),
		"equipment": equipment.to_array(),
		"progression": progression.to_dict(),
		"active_slot": active_slot,
		"blueprints": known_blueprints.keys(),
		"counters": counters.duplicate(),
		"rumors": rumors.duplicate(),
	}


func load_dict(d: Dictionary) -> void:
	name = str(d.get("name", "Survivant"))
	stats.load_dict(d.get("stats", {}))
	progression.load_dict(d.get("progression", {}))
	equipment.load_array(d.get("equipment", []))
	inventory.resize(slot_count())
	inventory.load_array(d.get("inventory", []))
	active_slot = int(d.get("active_slot", -1))
	known_blueprints.clear()
	for b in d.get("blueprints", []):
		known_blueprints[str(b)] = true
	var c: Dictionary = d.get("counters", {})
	for k in c:
		counters[k] = c[k]
	rumors.clear()
	for z in d.get("rumors", []):
		if Database.zones.has(str(z)):
			rumors.append(str(z))
	apply_skill_modifiers()
