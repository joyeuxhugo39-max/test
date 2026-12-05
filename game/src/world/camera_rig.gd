class_name CameraRig
extends Node3D
## Caméra en vue plongeante (perspective) qui suit une cible.
##
## - suivi amorti, anticipation vers le curseur de la souris et dans le sens de la marche ;
## - zoom à la molette dans des limites ; de près la vue est moins plongeante ;
## - léger élargissement du champ en course ;
## - tremblement d'écran lissé (Events.camera_shake) et à-coups directionnels (Events.camera_kick) ;
## - conversion position souris -> point du sol (visée).

## Inclinaison selon le zoom : de près (personnages lisibles) à loin (vue d'ensemble).
const PITCH_NEAR := 46.0
const PITCH_FAR := 58.0
const BASE_FOV := 40.0
const MIN_DIST := 9.0
const MAX_DIST := 26.0

var target: Node3D
var camera: Camera3D
var distance := 15.0
var _target_distance := 15.0
var _shake := 0.0
var _look_ahead := Vector3.ZERO
var _fov_kick := 0.0
var _shake_t := 0.0
var _kick := Vector3.ZERO
var look_ahead_enabled := true


func _ready() -> void:
	camera = Camera3D.new()
	camera.name = "Camera"
	camera.fov = BASE_FOV
	camera.near = 0.5
	camera.far = 160.0
	add_child(camera)
	camera.make_current()
	Events.camera_shake.connect(shake)
	Events.camera_kick.connect(kick)
	_place_camera()


func shake(strength: float) -> void:
	if not Settings.get_value("game", "camera_shake"):
		return
	_shake = clampf(maxf(_shake, strength), 0.0, 1.0)


func kick(direction: Vector3, strength: float) -> void:
	if not Settings.get_value("game", "camera_shake") or direction.length_squared() < 0.0001:
		return
	_kick = (_kick + direction.normalized() * strength).limit_length(0.45)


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
		var ahead := Vector3.ZERO
		if look_ahead_enabled and get_viewport().get_mouse_position() != Vector2.ZERO:
			var mouse_point := mouse_ground_point()
			var to_mouse := (mouse_point - target.global_position)
			to_mouse.y = 0
			ahead = to_mouse.limit_length(9.0) * 0.18
		# Un peu d'avance dans le sens du déplacement : on voit mieux ce qui arrive.
		var vel := Vector3.ZERO
		if "velocity" in target:
			vel = target.get("velocity")
			vel.y = 0.0
		if look_ahead_enabled:
			ahead += vel.limit_length(7.0) * 0.2
		_look_ahead = _look_ahead.lerp(ahead, 1.0 - exp(-2.5 * delta))
		desired += _look_ahead
		global_position = global_position.lerp(desired, 1.0 - exp(-7.0 * delta))
		_fov_kick = lerpf(_fov_kick, clampf((vel.length() - 4.5) / 2.2, 0.0, 1.0) * 3.0, 1.0 - exp(-3.0 * delta))
		camera.fov = BASE_FOV + _fov_kick
	distance = lerpf(distance, _target_distance, 1.0 - exp(-8.0 * delta))
	_place_camera()
	if _kick.length_squared() > 0.000001:
		camera.position += _kick
		_kick = _kick.lerp(Vector3.ZERO, 1.0 - exp(-11.0 * delta))
	if _shake > 0.0:
		# Secousse lissée (somme de sinusoïdes) plutôt qu'un bruit image par image.
		_shake = maxf(0.0, _shake - delta * 2.2)
		_shake_t += delta * 26.0
		var s := _shake * _shake
		var off := Vector3(sin(_shake_t + 1.3) + sin(_shake_t * 2.3) * 0.5, sin(_shake_t * 1.7 + 4.0) + sin(_shake_t * 3.1) * 0.4, 0.0) * s * 0.3
		camera.position += camera.basis * off
		camera.rotation.z = sin(_shake_t * 1.3 + 2.0) * s * 0.035


func _place_camera() -> void:
	var f := clampf((distance - MIN_DIST) / (MAX_DIST - MIN_DIST), 0.0, 1.0)
	var pitch := deg_to_rad(lerpf(PITCH_NEAR, PITCH_FAR, f))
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
