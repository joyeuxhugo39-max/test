class_name ItemStack
extends RefCounted
## Une pile d'objets d'un même type, avec son état (durabilité, munitions chargées).

var id: String = ""
var count: int = 1
## Durabilité restante (-1 si l'objet ne s'use pas).
var durability: float = -1.0
## Munitions actuellement chargées (armes à feu).
var ammo: int = 0


static func create(item_id: String, amount: int = 1) -> ItemStack:
	var s := ItemStack.new()
	s.id = item_id
	s.count = amount
	var d := Database.get_item(item_id)
	if d and d.has_durability():
		s.durability = float(d.durability)
	return s


func def() -> ItemDef:
	return Database.get_item(id)


func is_valid() -> bool:
	return id != "" and count > 0 and Database.has_item(id)


func max_stack() -> int:
	var d := def()
	return d.max_stack if d else 1


## Deux piles peuvent fusionner si elles contiennent le même objet empilable.
func can_merge_with(other: ItemStack) -> bool:
	if other == null or other.id != id:
		return false
	var d := def()
	return d != null and d.max_stack > 1


func space_left() -> int:
	return maxi(0, max_stack() - count)


func total_weight() -> float:
	var d := def()
	return d.weight * count if d else 0.0


func durability_ratio() -> float:
	var d := def()
	if d == null or not d.has_durability() or durability < 0.0:
		return 1.0
	return clampf(durability / float(d.durability), 0.0, 1.0)


## Abîme l'objet. Renvoie true si l'objet vient de casser.
func wear(amount: float = 1.0) -> bool:
	if durability < 0.0:
		return false
	durability = maxf(0.0, durability - amount)
	return durability <= 0.0


func copy() -> ItemStack:
	var s := ItemStack.new()
	s.id = id
	s.count = count
	s.durability = durability
	s.ammo = ammo
	return s


## Sépare `amount` objets de cette pile et les renvoie dans une nouvelle pile.
func split(amount: int) -> ItemStack:
	amount = clampi(amount, 0, count)
	var s := copy()
	s.count = amount
	count -= amount
	return s


func to_dict() -> Dictionary:
	var d := {"id": id, "n": count}
	if durability >= 0.0:
		d["d"] = snappedf(durability, 0.01)
	if ammo > 0:
		d["a"] = ammo
	return d


static func from_dict(data: Dictionary) -> ItemStack:
	if data.is_empty():
		return null
	var s := ItemStack.new()
	s.id = str(data.get("id", ""))
	s.count = int(data.get("n", 1))
	s.durability = float(data.get("d", -1.0))
	s.ammo = int(data.get("a", 0))
	if not s.is_valid():
		return null
	return s
