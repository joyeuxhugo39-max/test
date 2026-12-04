class_name LootBag
extends Interactable
## Sac posé au sol : objets jetés par le joueur, butin d'un ennemi, ou sac
## laissé à la mort du joueur. Disparaît une fois vidé.

var inventory := Inventory.new(24, "Sac")
var created_at := 0.0
var is_death_bag := false
var zone: Zone
var _light: OmniLight3D


func setup(items: Array, owner_zone: Zone, death_bag: bool = false, time: float = -1.0) -> void:
	zone = owner_zone
	is_death_bag = death_bag
	created_at = Game.world_minutes if time < 0.0 else time
	inventory.title = "Vos affaires" if death_bag else "Sac"
	for e in items:
		if e is ItemStack:
			inventory.add_stack(e)
		elif e is Dictionary and not e.is_empty():
			var s := ItemStack.from_dict(e)
			if s:
				inventory.add_stack(s)
	inventory.changed.connect(_on_changed)
	interact_range = 1.4


func _ready() -> void:
	_visual = ModelFactory.instantiate("bag")
	add_child(_visual)
	_visual.rotation.y = randf() * TAU
	if is_death_bag:
		_light = OmniLight3D.new()
		_light.light_color = Color("d49a3a")
		_light.light_energy = 1.2
		_light.omni_range = 3.0
		_light.position = Vector3(0, 0.8, 0)
		add_child(_light)


func _on_changed() -> void:
	if inventory.is_empty():
		# Supprimé à la fermeture de l'interface (voir Events.container_closed).
		if not Events.container_closed.is_connected(_on_container_closed):
			Events.container_closed.connect(_on_container_closed, CONNECT_ONE_SHOT)


func _on_container_closed() -> void:
	if inventory.is_empty():
		queue_free()


func get_title() -> String:
	return inventory.title


func get_prompt(_player: Node) -> String:
	return "Ouvrir"


func interact(_player: Node) -> void:
	Events.container_opened.emit(inventory, get_title())


func to_state() -> Dictionary:
	if inventory.is_empty():
		return {}
	return {
		"pos": [global_position.x, 0.0, global_position.z],
		"items": inventory.to_array().filter(func(e: Dictionary) -> bool: return not e.is_empty()),
		"time": created_at,
		"death": is_death_bag,
	}
