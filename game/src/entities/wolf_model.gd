class_name WolfModel
extends Node3D
## Modèle de loup (quadrupède) généré par code, avec animation procédurale :
## trot / galop selon la vitesse, posture agressive, morsure, hurlement,
## réaction aux coups et mort. Même interface que HumanoidModel pour l'IA
## (play_action, action_impact, action_finished, hit_reaction, die...).
## Repère : l'animal regarde vers -Z.

signal action_impact(action: String)
signal action_finished(action: String)
## Une action commence (rejouée chez les autres joueurs en multijoueur).
signal action_started(action: String, duration: float)
## Une patte touche le sol (son des pas).
signal footstep

const JOINTS := ["body", "neck", "jaw", "tail", "hip_fl", "knee_fl", "hip_fr", "knee_fr", "hip_bl", "knee_bl", "hip_br", "knee_br"]
const BODY_HEIGHT := 0.58
const DEG := PI / 180.0

## Actions à images-clés : [instant normalisé, {articulation: rotation (degrés)}].
## « lunge » et « drop » sont des décalages du corps (avant / bas, en mètres).
const ACTIONS := {
	"bite": {"impact": 0.55, "keys": [
		[0.0, {}],
		[0.4, {"body": Vector3(8, 0, 0), "neck": Vector3(18, 0, 0), "jaw": Vector3(-10, 0, 0), "hip_fl": Vector3(-15, 0, 0), "hip_fr": Vector3(-15, 0, 0), "hip_bl": Vector3(25, 0, 0), "hip_br": Vector3(25, 0, 0), "knee_bl": Vector3(-35, 0, 0), "knee_br": Vector3(-35, 0, 0), "lunge": Vector3(0, 0, 0.1), "drop": Vector3(0, 0.08, 0)}],
		[0.52, {"body": Vector3(-6, 0, 0), "neck": Vector3(-22, 0, 0), "jaw": Vector3(-40, 0, 0), "hip_fl": Vector3(35, 0, 0), "hip_fr": Vector3(30, 0, 0), "hip_bl": Vector3(-20, 0, 0), "hip_br": Vector3(-25, 0, 0), "lunge": Vector3(0, 0, -0.32)}],
		[0.62, {"body": Vector3(-4, 0, 0), "neck": Vector3(-18, 0, 0), "jaw": Vector3(0, 0, 0), "lunge": Vector3(0, 0, -0.28)}],
		[1.0, {}]]},
	"howl": {"impact": 0.3, "keys": [
		[0.0, {}],
		[0.25, {"body": Vector3(12, 0, 0), "neck": Vector3(55, 0, 0), "jaw": Vector3(-28, 0, 0), "hip_bl": Vector3(15, 0, 0), "hip_br": Vector3(15, 0, 0), "drop": Vector3(0, 0.05, 0)}],
		[0.8, {"body": Vector3(14, 0, 0), "neck": Vector3(60, 0, 0), "jaw": Vector3(-32, 0, 0), "hip_bl": Vector3(15, 0, 0), "hip_br": Vector3(15, 0, 0), "drop": Vector3(0, 0.05, 0)}],
		[1.0, {}]]},
	"stagger": {"impact": 0.0, "keys": [
		[0.0, {}],
		[0.3, {"body": Vector3(-12, 0, -14), "neck": Vector3(25, 0, -15), "drop": Vector3(0, 0.1, 0), "lunge": Vector3(0, 0, 0.18), "knee_bl": Vector3(-30, 0, 0), "knee_br": Vector3(-30, 0, 0)}],
		[1.0, {}]]},
	# Renversé sur le flanc (impact = contact avec le sol), puis se relève.
	"knockdown": {"impact": 0.22, "keys": [
		[0.0, {}],
		[0.2, {"body": Vector3(0, 0, 72), "drop": Vector3(0, 0.36, 0), "neck": Vector3(-10, 0, 25), "tail": Vector3(-20, 0, 0), "hip_fl": Vector3(30, 0, 0), "hip_fr": Vector3(-20, 0, 0), "hip_bl": Vector3(-30, 0, 0), "hip_br": Vector3(20, 0, 0)}],
		[0.62, {"body": Vector3(0, 0, 70), "drop": Vector3(0, 0.36, 0), "neck": Vector3(5, 0, 30), "jaw": Vector3(-20, 0, 0), "tail": Vector3(-15, 0, 0), "hip_fl": Vector3(20, 0, 0), "hip_fr": Vector3(-10, 0, 0), "hip_bl": Vector3(-25, 0, 0), "hip_br": Vector3(15, 0, 0)}],
		[0.85, {"body": Vector3(0, 0, 10), "drop": Vector3(0, 0.15, 0), "knee_fl": Vector3(-40, 0, 0), "knee_fr": Vector3(-40, 0, 0), "knee_bl": Vector3(-40, 0, 0), "knee_br": Vector3(-40, 0, 0)}],
		[1.0, {}]]},
	"dodge": {"impact": 0.0, "keys": [
		[0.0, {}],
		[0.3, {"body": Vector3(-5, 0, 15), "drop": Vector3(0, 0.12, 0), "knee_fl": Vector3(-40, 0, 0), "knee_fr": Vector3(-40, 0, 0), "knee_bl": Vector3(-40, 0, 0), "knee_br": Vector3(-40, 0, 0)}],
		[1.0, {}]]},
}

var fur_color := Color("4a4740")
var belly_color := Color("8a8070")
var move_velocity := Vector3.ZERO
var sprinting := false
var sneaking := false
## Posture menaçante (tête basse, babines retroussées) une fois l'animal en chasse.
var aggressive := false

## Squelette animé ; le corps entier est un seul maillage pondéré (voir SkinnedRig).
var skeleton: Skeleton3D
var material: ShaderMaterial
var _bones: Dictionary = {}
var _pose: Dictionary = {}
var _offset := Vector3.ZERO
var _phase := 0.0
var _step_index := 0
var _time := 0.0
var _seed := 0.0
var _action := ""
var _action_t := 0.0
var _action_dur := 1.0
var _action_impact := 0.5
var _impact_sent := false
var _hit := 0.0
var _hit_side := 0.0
var _freeze := 0.0
var _flash := 0.0
var _dead := false
var _death_t := 0.0
var _death_dir := 1.0


func _ready() -> void:
	_seed = randf() * 100.0
	build()


## Corps lisse d'un seul tenant (MeshBuilder.loft) : épaules, hanches, cou et queue
## sont pondérés sur deux os pour plier sans fente. Os et positions inchangés.
func build() -> void:
	for c in get_children():
		c.queue_free()
	material = Materials.character()
	var rig := SkinnedRig.new()
	rig.bone("body", "", Vector3(0, BODY_HEIGHT, 0))
	rig.bone("neck", "body", Vector3(0, 0.14, -0.38))
	rig.bone("jaw", "neck", Vector3(0, 0.0, -0.18))
	rig.bone("tail", "body", Vector3(0, 0.1, 0.4))
	var legs := [["fl", Vector3(-0.1, -0.06, -0.26)], ["fr", Vector3(0.1, -0.06, -0.26)], ["bl", Vector3(-0.095, -0.04, 0.3)], ["br", Vector3(0.095, -0.04, 0.3)]]
	for leg in legs:
		rig.bone("hip_" + str(leg[0]), "body", leg[1])
		rig.bone("knee_" + str(leg[0]), "hip_" + str(leg[0]), Vector3(0, -0.25, 0))
	var bn: Dictionary = rig.bones
	rig.part("", "wolf_body", _build_body.bind(bn))
	for leg in legs:
		rig.part("", "wolf_leg_" + str(leg[0]), _build_leg.bind(bn, str(leg[0]), (leg[1] as Vector3).x))
	skeleton = rig.skeleton
	skeleton.name = "Skeleton"
	add_child(skeleton)
	rig.finish("w|%s|%s" % [fur_color.to_html(), belly_color.to_html()], material, 0.03)
	_bones = rig.bones
	for j in JOINTS:
		_pose[j] = Vector3.ZERO


func _r(p: Vector3, rx: float, rz: float, col: Variant, bones: Array, weights: Array = [1.0]) -> Dictionary:
	return {"p": p, "rx": rx, "rz": rz, "col": col, "bones": bones, "weights": weights}


## Pelage : ventre et dessous du museau clairs, dos plus sombre, mèches irrégulières.
func _fur() -> Callable:
	var fur := fur_color
	var belly := belly_color
	return func(p: Vector3) -> Color:
		var n := HumanoidModel._noise(p * 16.0)
		var c := fur.darkened((n - 0.5) * 0.22)
		if p.y > 0.76 and p.z > -0.4:
			c = c.darkened(0.25)
		var under := clampf((0.5 - p.y) / 0.08, 0.0, 1.0) if p.z > -0.45 else clampf((0.735 - p.y) / 0.03, 0.0, 1.0)
		return c.lerp(belly, under * 0.7)


func _build_body(b: MeshBuilder, bn: Dictionary) -> void:
	var B: int = bn["body"]
	var N: int = bn["neck"]
	var J: int = bn["jaw"]
	var T: int = bn["tail"]
	var fur := _fur()
	var dark := fur_color.darkened(0.4)
	# Tronc, de la poitrine à la croupe.
	b.loft([
		_r(Vector3(0, 0.66, -0.44), 0.09, 0.11, fur, [B, N], [0.6, 0.4]),
		_r(Vector3(0, 0.63, -0.36), 0.145, 0.19, fur, [B]),
		_r(Vector3(0, 0.62, -0.22), 0.155, 0.2, fur, [B]),
		_r(Vector3(0, 0.63, -0.05), 0.14, 0.17, fur, [B]),
		_r(Vector3(0, 0.645, 0.12), 0.115, 0.13, fur, [B]),
		_r(Vector3(0, 0.65, 0.28), 0.125, 0.14, fur, [B]),
		_r(Vector3(0, 0.665, 0.4), 0.095, 0.105, fur, [B]),
	], 12, 0.5, 0.6, Vector3.UP)
	# Cou et tête (os « neck »), museau vers -Z.
	b.loft([
		_r(Vector3(0, 0.69, -0.3), 0.09, 0.11, fur, [B, N], [0.6, 0.4]),
		_r(Vector3(0, 0.75, -0.42), 0.092, 0.1, fur, [N]),
		_r(Vector3(0, 0.79, -0.5), 0.1, 0.092, fur, [N]),
		_r(Vector3(0, 0.775, -0.57), 0.074, 0.07, fur, [N]),
		_r(Vector3(0, 0.755, -0.66), 0.044, 0.044, fur, [N]),
		_r(Vector3(0, 0.75, -0.73), 0.032, 0.034, fur, [N]),
	], 10, -1.0, 0.5, Vector3.UP)
	# Mâchoire (os « jaw »).
	b.loft([
		_r(Vector3(0, 0.712, -0.52), 0.05, 0.03, fur, [J]),
		_r(Vector3(0, 0.708, -0.62), 0.036, 0.022, fur, [J]),
		_r(Vector3(0, 0.712, -0.7), 0.025, 0.017, fur, [J]),
	], 8, 0.4, 0.5, Vector3.UP)
	# Queue touffue.
	b.loft([
		_r(Vector3(0, 0.68, 0.38), 0.045, 0.05, fur, [B, T], [0.4, 0.6]),
		_r(Vector3(0, 0.6, 0.55), 0.06, 0.065, fur, [T]),
		_r(Vector3(0, 0.5, 0.68), 0.052, 0.056, fur, [T]),
		_r(Vector3(0, 0.42, 0.76), 0.026, 0.028, dark, [T]),
	], 8, -1.0, 0.6, Vector3.UP)
	# Nez, yeux, oreilles, crocs.
	b.set_bone(N)
	b.box(Vector3(0, 0.765, -0.755), Vector3(0.045, 0.035, 0.03), Color("141210"))
	b.layer = HumanoidModel.MAT_METAL
	for sx in [-1.0, 1.0]:
		b.box(Vector3(0.056 * sx, 0.805, -0.56), Vector3(0.032, 0.02, 0.014), Color("c89a30"), Vector3(0, -0.35 * sx, 0))
	b.layer = HumanoidModel.MAT_CLOTH
	for sx in [-1.0, 1.0]:
		b.tapered_box(Vector3(0.058 * sx, 0.84, -0.45), Vector2(0.06, 0.04), Vector2(0.012, 0.012), 0.12, dark, Vector3(-0.2, 0, 0.18 * sx))
	b.set_bone(J)
	b.box(Vector3(0, 0.724, -0.63), Vector3(0.06, 0.01, 0.12), Color("e0d8c0"))


func _build_leg(b: MeshBuilder, bn: Dictionary, leg: String, x: float) -> void:
	var B: int = bn["body"]
	var Hp: int = bn["hip_" + leg]
	var K: int = bn["knee_" + leg]
	var fur := _fur()
	var paw := fur_color.darkened(0.3)
	var rings: Array
	var z: float
	if leg.begins_with("f"):
		z = -0.26
		rings = [
			_r(Vector3(x, 0.64, z), 0.058, 0.085, fur, [B, Hp], [0.5, 0.5]),
			_r(Vector3(x, 0.5, z + 0.01), 0.055, 0.07, fur, [Hp]),
			_r(Vector3(x, 0.38, z + 0.01), 0.04, 0.05, fur, [Hp]),
			_r(Vector3(x, 0.275, z), 0.03, 0.035, fur, [Hp, K], [0.5, 0.5]),
			_r(Vector3(x, 0.15, z), 0.025, 0.03, fur, [K]),
			_r(Vector3(x, 0.05, z - 0.005), 0.027, 0.031, paw, [K]),
		]
	else:
		z = 0.3
		rings = [
			_r(Vector3(x, 0.66, z), 0.07, 0.1, fur, [B, Hp], [0.5, 0.5]),
			_r(Vector3(x, 0.52, z - 0.01), 0.066, 0.09, fur, [Hp]),
			_r(Vector3(x, 0.4, z + 0.01), 0.045, 0.06, fur, [Hp]),
			_r(Vector3(x, 0.29, z + 0.03), 0.03, 0.04, fur, [Hp, K], [0.5, 0.5]),
			_r(Vector3(x, 0.15, z + 0.01), 0.025, 0.03, fur, [K]),
			_r(Vector3(x, 0.05, z), 0.027, 0.031, paw, [K]),
		]
	b.loft(rings, 8, -1.0, 0.4)
	b.loft([
		_r(Vector3(x, 0.034, z + 0.025), 0.033, 0.03, paw, [K]),
		_r(Vector3(x, 0.03, z - 0.04), 0.036, 0.028, paw, [K]),
	], 8, 0.6, 0.7, Vector3.UP)


# --- Interface commune avec HumanoidModel ------------------------------------------

func play_action(action: String, duration: float) -> void:
	if not ACTIONS.has(action) or _dead:
		return
	_action = action
	_action_t = 0.0
	_action_dur = maxf(duration, 0.05)
	_action_impact = float(ACTIONS[action]["impact"])
	_impact_sent = false
	action_started.emit(action, _action_dur)


func impact_fraction(action: String) -> float:
	return float(ACTIONS.get(action, {}).get("impact", 0.5))


func stop_action() -> void:
	if _action != "":
		var a := _action
		_action = ""
		action_finished.emit(a)


func current_action() -> String:
	return _action


func is_busy() -> bool:
	return _action != ""


func flash(amount: float = 1.0) -> void:
	_flash = maxf(_flash, amount)


func hit_reaction(strength: float = 1.0, push: Vector3 = Vector3.ZERO) -> void:
	_hit = clampf(strength, 0.3, 1.5)
	_hit_side = 0.0
	if push.length_squared() > 0.0001:
		_hit_side = clampf((global_transform.basis.inverse() * push).normalized().x, -1.0, 1.0)
	flash(1.0)


func hitstop(duration: float) -> void:
	_freeze = maxf(_freeze, duration)


func set_held_item(_item_id: String) -> void:
	pass


func die(backward: bool = true) -> void:
	_dead = true
	_death_t = 0.0
	_death_dir = 1.0 if backward else -1.0
	_action = ""


func set_dissolve(v: float) -> void:
	if material:
		material.set_shader_parameter("dissolve", v)


# --- Animation ----------------------------------------------------------------------

func _process(delta: float) -> void:
	if _freeze > 0.0:
		_freeze -= delta
		delta *= 0.06
	_time += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 6.0)
		material.set_shader_parameter("flash", _flash)
	if _hit > 0.0:
		_hit = maxf(0.0, _hit - delta * 4.0)
	if skeleton == null:
		return
	var target := _compute_pose(delta)
	var k := 1.0 - exp(-(30.0 if _action != "" else 14.0) * delta)
	for j in JOINTS:
		var v: Vector3 = (_pose[j] as Vector3).lerp(target.get(j, Vector3.ZERO), k)
		_pose[j] = v
		skeleton.set_bone_pose_rotation(_bones[j], Quaternion.from_euler(v * DEG))
	var off: Vector3 = target.get("lunge", Vector3.ZERO) - target.get("drop", Vector3.ZERO)
	_offset = _offset.lerp(off + Vector3(0, float(target.get("bob", 0.0)), 0), k)
	skeleton.set_bone_pose_position(_bones["body"], Vector3(0, BODY_HEIGHT + _offset.y, _offset.z))
	if _dead:
		_death_t = minf(_death_t + delta * 2.4, 1.0)
		var e := 1.0 - pow(1.0 - _death_t, 3.0)
		rotation.z = deg_to_rad(84.0) * e * _death_dir
		position.y = 0.14 * e


func _compute_pose(delta: float) -> Dictionary:
	var pose := {}
	for j in JOINTS:
		pose[j] = Vector3.ZERO
	if _dead:
		pose["neck"] = Vector3(-10, 0, 0)
		pose["jaw"] = Vector3(-18, 0, 0)
		pose["tail"] = Vector3(-30, 0, 0)
		for leg in ["fl", "fr", "bl", "br"]:
			pose["hip_" + leg] = Vector3(25 if leg.begins_with("f") else -20, 0, 0)
			pose["knee_" + leg] = Vector3(-30, 0, 0)
		return pose
	var local_v := global_transform.basis.inverse() * move_velocity
	var speed := Vector2(local_v.x, local_v.z).length()
	var breath := sin(_time * 2.2 + _seed)
	pose["body"] = Vector3(breath * 1.0, 0, 0)
	pose["neck"] = Vector3(-14.0 if aggressive else 6.0 + sin(_time * 0.5 + _seed) * 6.0, sin(_time * 0.37 + _seed) * (6.0 if aggressive else 18.0), 0)
	pose["jaw"] = Vector3(-8.0 - absf(sin(_time * 7.0)) * 6.0 if aggressive else -2.0, 0, 0)
	pose["tail"] = Vector3(10.0 if aggressive else -15.0, sin(_time * (2.0 if aggressive else 1.1) + _seed) * 14.0, 0)
	if aggressive:
		pose["drop"] = Vector3(0, 0.05, 0)
	if speed > 0.15:
		var galloping := speed > 3.6
		_phase += delta * clampf(speed * (1.9 if galloping else 2.6), 2.0, 14.0)
		var step := floori(_phase / PI)
		if step != _step_index:
			_step_index = step
			footstep.emit()
		var amp := clampf(speed / 3.0, 0.35, 1.0)
		var offsets := {"fl": 0.0, "br": 0.0, "fr": PI, "bl": PI}
		if galloping:
			offsets = {"fl": 0.0, "fr": 0.35, "bl": PI, "br": PI + 0.35}
		var swing := 42.0 if galloping else 30.0
		for leg in offsets:
			var ph := _phase + float(offsets[leg])
			var s := sin(ph)
			var c := cos(ph)
			pose["hip_" + leg] = Vector3(s * swing * amp, 0, 0)
			var bend := maxf(0.0, c if not leg.begins_with("b") else -c)
			pose["knee_" + leg] = Vector3(-bend * 55.0 * amp if leg.begins_with("f") else bend * 45.0 * amp, 0, 0)
		pose["bob"] = absf(sin(_phase * (1.0 if galloping else 2.0))) * (0.06 if galloping else 0.025) * amp
		if galloping:
			pose["body"] += Vector3(sin(_phase) * 6.0, 0, 0)
			pose["neck"] += Vector3(-sin(_phase) * 8.0 - 8.0, 0, 0)
			pose["tail"] += Vector3(15.0, 0, 0)
	else:
		_phase = 0.0
	if _action != "":
		_action_t += delta / _action_dur
		if not _impact_sent and _action_t >= _action_impact:
			_impact_sent = true
			action_impact.emit(_action)
		if _action_t >= 1.0:
			var finished := _action
			_action = ""
			action_finished.emit(finished)
		if _action != "":
			_apply_keys(pose, ACTIONS[_action]["keys"], _action_t)
	if _hit > 0.0:
		pose["body"] += Vector3(-10.0 * _hit, 0, (8.0 - 14.0 * _hit_side) * _hit)
		pose["neck"] += Vector3(20.0 * _hit, 0, 0)
		pose["jaw"] += Vector3(-25.0 * _hit, 0, 0)
	return pose


func _apply_keys(pose: Dictionary, keys: Array, t: float) -> void:
	var a: Array = keys[0]
	var b: Array = keys[keys.size() - 1]
	for i in keys.size() - 1:
		if t >= float(keys[i][0]) and t <= float(keys[i + 1][0]):
			a = keys[i]
			b = keys[i + 1]
			break
	var span := maxf(float(b[0]) - float(a[0]), 0.0001)
	var f := clampf((t - float(a[0])) / span, 0.0, 1.0)
	f = f * f * (3.0 - 2.0 * f)
	var ka: Dictionary = a[1]
	var kb: Dictionary = b[1]
	for j in ["body", "neck", "jaw", "tail", "hip_fl", "knee_fl", "hip_fr", "knee_fr", "hip_bl", "knee_bl", "hip_br", "knee_br", "lunge", "drop"]:
		if not ka.has(j) and not kb.has(j):
			continue
		var base: Vector3 = pose.get(j, Vector3.ZERO)
		var va: Vector3 = ka.get(j, base if not ["lunge", "drop"].has(j) else Vector3.ZERO)
		var vb: Vector3 = kb.get(j, base if not ["lunge", "drop"].has(j) else Vector3.ZERO)
		pose[j] = va.lerp(vb, f)
