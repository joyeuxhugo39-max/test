class_name MathUtil
extends RefCounted
## Petites fonctions mathématiques partagées.


## Tourne une direction horizontale vers une autre (interpolation d'angle).
## Plus sûr que Vector3.slerp quand les deux vecteurs sont presque opposés
## ou presque identiques (pas d'axe de rotation dégénéré).
static func turn_towards(current: Vector3, target: Vector3, weight: float) -> Vector3:
	if target.length_squared() < 0.000001:
		return current
	var a := atan2(current.x, current.z)
	var b := atan2(target.x, target.z)
	var r := lerp_angle(a, b, clampf(weight, 0.0, 1.0))
	return Vector3(sin(r), 0.0, cos(r))
