class_name CameraRig
extends Node3D
## Caméra en vue plongeante (perspective, angle fixe ~56°) qui suit une cible.
##
## - suivi amorti, léger décalage vers le curseur de la souris (anticipation) ;
## - zoom à la molette dans des limites ;
## - tremblement d'écran (Events.camera_shake) ;
## - conversion position souris -> point du sol (visée).

const PITCH_DEG := 52.0
const MIN_DIST := 9.0
const MAX_DIST := 26.0

var target: Node3D
var camera: Camera3D
var distance := 15.0
var _target_distance := 15.0
var _shake := 0.0
var _look_ahead := Vector3.ZERO
var look_ahead_enabled := true


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = 40.0
	camera.near = 0.5
	camera.far = 160.0
	add_child(camera)
	camera.make_current()
	Events.camera_shake.connect(shake)
	_place_camera()


func shake(strength: float) -> void:
	if not Settings.get_value("game", "camera_shake"):
		return
	_shake = clampf(maxf(_shake, strength), 0.0, 1.0)


func snap_to_target() -> void:
	if target:
		global_position = target.global_position
		_look_ahead = Vector3.ZERO


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("zoom_in"):
		_target_distance = clampf(_target_distance - 1.5, MIN_DIST, MAX_DIST)
	elif event.is_action_pressed("zoom_out"):
		_target_distance = clampf(_target_distance + 1.5, MIN_DIST, MAX_DIST)


func _process(delta: float) -> void:
	if target and is_instance_valid(target):
		var desired := target.global_position
		if look_ahead_enabled and get_viewport().get_mouse_position() != Vector2.ZERO:
			var mouse_point := mouse_ground_point()
			var ahead := (mouse_point - target.global_position)
			ahead.y = 0
			ahead = ahead.limit_length(9.0) * 0.18
			_look_ahead = _look_ahead.lerp(ahead, 1.0 - exp(-3.0 * delta))
			desired += _look_ahead
		global_position = global_position.lerp(desired, 1.0 - exp(-7.0 * delta))
	distance = lerpf(distance, _target_distance, 1.0 - exp(-8.0 * delta))
	_place_camera()
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 2.2)
		var s := _shake * _shake * 0.45
		camera.position += Vector3(randf_range(-s, s), randf_range(-s, s), randf_range(-s, s))


func _place_camera() -> void:
	var pitch := deg_to_rad(PITCH_DEG)
	camera.position = Vector3(0, sin(pitch) * distance, cos(pitch) * distance)
	camera.rotation = Vector3(-pitch, 0, 0)


## Point du plan horizontal (hauteur `height`) sous le curseur de la souris.
func mouse_ground_point(height: float = 0.0) -> Vector3:
	var mouse := get_viewport().get_mouse_position()
	var origin := camera.project_ray_origin(mouse)
	var dir := camera.project_ray_normal(mouse)
	if absf(dir.y) < 0.0001:
		return global_position
	var t := (height - origin.y) / dir.y
	return origin + dir * t
