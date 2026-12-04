class_name Interactable
extends Node3D
## Base de tout ce avec quoi le joueur peut interagir (touche E ou clic gauche).
##
## Le joueur interroge son interactable ciblé :
##   get_block_reason(player)  -> "" si l'interaction est possible, sinon la raison ;
##   get_action(player)        -> {"kind": "instant" | "timed" | "harvest", "anim", "duration"} ;
##   interact(player)          -> exécuté immédiatement (instant) ou à la fin (timed) ;
##   on_harvest_hit(player, tool) -> appelé à chaque coup (harvest), renvoie false une fois épuisé.

## Distance maximale entre le joueur et l'objet pour interagir.
@export var interact_range := 1.9
var _highlighted := false
var _visual: Node3D = null


func _enter_tree() -> void:
	add_to_group("interactable")


func get_title() -> String:
	return ""


func get_prompt(_player: Node) -> String:
	return "Interagir"


func get_block_reason(_player: Node) -> String:
	return ""


func get_action(_player: Node) -> Dictionary:
	return {"kind": "instant"}


func interact(_player: Node) -> void:
	pass


func on_harvest_hit(_player: Node, _tool: ItemStack) -> bool:
	return false


func can_be_targeted() -> bool:
	return is_visible_in_tree()


## Point vers lequel le joueur se tourne et à partir duquel la distance est mesurée.
func interaction_point() -> Vector3:
	return global_position


## Rayon de l'objet (la distance d'interaction est mesurée depuis son bord).
func interaction_radius() -> float:
	return 0.5


func set_highlight(on: bool) -> void:
	if on == _highlighted or _visual == null:
		return
	_highlighted = on
	for mi in _visual.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if on:
			var base := m.material_override as ShaderMaterial
			if base and base.shader == Materials.PROP_SHADER:
				m.set_meta("base_material", base)
				m.material_override = Materials.highlighted(base)
		elif m.has_meta("base_material"):
			m.material_override = m.get_meta("base_material")
			m.remove_meta("base_material")


## Petite secousse visuelle (coup reçu).
func shake_visual(strength: float = 1.0) -> void:
	if _visual == null:
		return
	var tw := create_tween()
	var base_rot := _visual.rotation
	var dir := Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * 0.06 * strength
	tw.tween_property(_visual, "rotation", base_rot + Vector3(dir.x, 0, dir.z), 0.05)
	tw.tween_property(_visual, "rotation", base_rot - Vector3(dir.x, 0, dir.z) * 0.5, 0.07)
	tw.tween_property(_visual, "rotation", base_rot, 0.08)
