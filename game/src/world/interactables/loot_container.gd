class_name LootContainer
extends Interactable
## Conteneur à fouiller (caisse, coffre de voiture, armoire, frigo...).
##
## Le contenu est tiré dans une table de butin à la première fouille (qui prend
## du temps et fait un peu de bruit), puis conservé dans l'état de la zone
## jusqu'à sa réinitialisation.

const TITLES := {
	"crate": "Caisse en bois", "hunter_box": "Malle de chasseur", "military": "Caisse militaire",
	"toolbox": "Servante d'atelier", "cabinet": "Armoire", "fridge": "Réfrigérateur",
	"medical": "Armoire à pharmacie", "locker": "Casiers", "car": "Épave de voiture",
	"stash": "Cache secrète", "suitcase": "Valise", "airdrop": "Caisse de ravitaillement",
}
## Bruit d'ouverture selon le conteneur (couvercle cloué, loquets, porte de casier...).
const OPEN_SOUNDS := {
	"crate": "open_crate", "hunter_box": "open_crate", "military": "open_military",
	"toolbox": "open_toolbox", "cabinet": "open_cabinet", "fridge": "open_fridge",
	"medical": "open_medical", "locker": "open_locker", "car": "open_car",
	"stash": "open_trapdoor", "suitcase": "open_suitcase", "airdrop": "open_military",
}
## Modèles dont la version ouverte (variante 1) remplace la fermée une fois fouillés.
const OPENS := ["crate", "hunter_box", "military", "stash", "suitcase", "airdrop"]

var model := "crate"
var table := ""
var key := ""
var zone: Zone
var searched := false
var inventory := Inventory.new(12)
var model_variant := 0
var _body: StaticBody3D


func setup(container_model: String, loot_table: String, state_key: String, owner_zone: Zone, variant: int = 0) -> void:
	model = container_model
	table = loot_table
	key = state_key
	zone = owner_zone
	model_variant = variant
	name = "%s_%s" % [model, key]
	inventory.title = get_title()
	interact_range = 1.5


func _ready() -> void:
	var saved: Dictionary = zone.state["containers"].get(key, {})
	if not saved.is_empty():
		searched = saved.get("searched", false)
		inventory.load_array(saved.get("items", []))
	Net.sync.register_inventory("c:" + key, inventory, self)
	_build_visual()


func _exit_tree() -> void:
	Net.sync.unregister_inventory("c:" + key)


func _build_visual() -> void:
	if _visual:
		_visual.queue_free()
	var opened_variant := 1 if searched and model in OPENS else 0
	var v := model_variant if model == "car" else opened_variant
	_visual = ModelFactory.instantiate(model, v)
	add_child(_visual)
	if _body == null:
		_body = ModelFactory.add_collision(self, model, v)


func get_title() -> String:
	return str(TITLES.get(model, "Conteneur"))


func interaction_radius() -> float:
	return 2.1 if model == "car" else 0.6


func interaction_point() -> Vector3:
	if model == "car":
		# Le coffre est à l'arrière (+Z local).
		return global_transform * Vector3(0, 0.6, 2.0)
	return global_position + Vector3.UP * 0.5


func get_prompt(_player: Node) -> String:
	if not searched:
		return "Soulever la trappe" if model == "stash" else "Fouiller"
	return "Ouvrir" if not inventory.is_empty() else "Ouvrir (vide)"


func get_action(_player: Node) -> Dictionary:
	if searched:
		return {"kind": "instant"}
	var speed := 1.0 + Game.player.progression.bonus("search_speed")
	return {"kind": "timed", "anim": "search", "duration": 1.6 / speed, "noise": 6.0, "sound": "search", "open_sound": open_sound()}


func open_sound() -> String:
	return str(OPEN_SOUNDS.get(model, "open_crate"))


func interact(_player: Node) -> void:
	if searched:
		# Déjà fouillé : on rouvre simplement (la première fouille l'a fait au départ).
		Audio.play_3d(open_sound(), interaction_point(), -7.0, 0.05)
	else:
		_generate_loot()
	Events.container_opened.emit(inventory, get_title())


func _generate_loot() -> void:
	searched = true
	var rng := Game.rng
	var loot := Database.roll_loot(table, rng)
	if rng.randf() < Game.player.progression.bonus("loot_bonus"):
		loot.append_array(Database.roll_loot(table, rng).slice(0, 1))
	for entry in loot:
		inventory.add_item(str(entry["id"]), int(entry["count"]))
	Game.add_xp(3, "Fouille")
	Game.player.counters["looted"] = int(Game.player.counters.get("looted", 0)) + 1
	if model == "stash":
		Exploration.stash_found(zone)
	_build_visual()
	# Signale la fouille même si la caisse était vide.
	Net.sync.mark_inventory_dirty("c:" + key)


func store_state(zone_state: Dictionary) -> void:
	if searched:
		zone_state["containers"][key] = {"searched": true, "items": inventory.to_array()}
