class_name WaterSource
extends Interactable
## Étang ou mare : on y remplit des bouteilles vides (eau croupie) ou on y boit.

var radius := 4.0
var toxic := false


func setup(water_radius: float, is_toxic: bool = false) -> void:
	radius = water_radius
	toxic = is_toxic
	name = "WaterSource"
	interact_range = 1.2


func _ready() -> void:
	# Clapotis (ou bouillonnement de la mare toxique) audible en s'approchant.
	# Volume de référence au bord de l'eau (unit_size ~ rayon), pas au centre.
	Audio.attach_loop(self, "loop_toxic" if toxic else "loop_water", -7.0 if toxic else -6.0, 16.0 + radius, Vector3(0, 0.3, 0), radius + 1.5)


func interaction_radius() -> float:
	return radius


func interaction_point() -> Vector3:
	var player_pos: Vector3 = Game.world.player.global_position if Game.world and Game.world.player else global_position
	var d: Vector3 = player_pos - global_position
	d.y = 0.0
	if d.length() < 0.01:
		return global_position
	return global_position + d.normalized() * radius * 0.9


func get_title() -> String:
	return "Eau contaminée" if toxic else "Étang"


func get_prompt(_player: Node) -> String:
	var bottles := Game.player.inventory.count_item("empty_bottle")
	if bottles > 0 and not toxic:
		return "Remplir une bouteille (%d vide%s)" % [bottles, "s" if bottles > 1 else ""]
	return "Boire"


func get_block_reason(_player: Node) -> String:
	if toxic:
		return "Eau toxique : imbuvable"
	return ""


func get_action(_player: Node) -> Dictionary:
	return {"kind": "timed", "anim": "gather", "duration": 1.3, "sound": "water_fill"}


func interact(player: Node) -> void:
	var data: PlayerData = Game.player
	if data.inventory.count_item("empty_bottle") > 0:
		data.inventory.remove_item("empty_bottle", 1)
		player.receive_items("dirty_water", 1)
		Audio.play("water_fill", -3.0)
	else:
		data.stats.apply_use({"thirst": 12, "effects": [{"id": "food_poisoning", "chance": 0.2}]})
		Audio.play("drink", -3.0)
		Events.notify.emit("Vous buvez l'eau de l'étang (+12 soif). Risqué...", "warn")
		Events.player_stats_changed.emit()
