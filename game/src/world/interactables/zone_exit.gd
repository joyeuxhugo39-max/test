class_name ZoneExit
extends Interactable
## Sortie de zone (chemin balisé) : ouvre la carte du monde pour voyager.

var _marker: MeshInstance3D
var _time := 0.0


func _ready() -> void:
	name = "ZoneExit"
	interact_range = 2.2
	_visual = ModelFactory.instantiate("sign")
	add_child(_visual)
	ModelFactory.add_collision(self, "sign")
	_marker = MeshInstance3D.new()
	var ring := TorusMesh.new()
	ring.inner_radius = 1.42
	ring.outer_radius = 1.6
	ring.rings = 32
	ring.ring_segments = 4
	_marker.mesh = ring
	_marker.material_override = Materials.unshaded(Color(0.95, 0.68, 0.28, 0.55))
	_marker.position = Vector3(0, 0.03, -1.5)
	_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_marker)
	var light := OmniLight3D.new()
	light.light_color = Color("d49a3a")
	light.light_energy = 0.8
	light.omni_range = 4.0
	light.position = Vector3(0, 1.5, -1.0)
	add_child(light)


func _process(delta: float) -> void:
	_time += delta
	var k := 1.0 + sin(_time * 2.0) * 0.05
	_marker.scale = Vector3(k, 0.08, k)


func interaction_point() -> Vector3:
	return global_transform * Vector3(0, 0, -1.5)


func interaction_radius() -> float:
	return 1.6


func get_title() -> String:
	return "Sortie de la zone"


func get_prompt(_player: Node) -> String:
	return "Ouvrir la carte et voyager"


func interact(_player: Node) -> void:
	Events.ui_request.emit("map")
