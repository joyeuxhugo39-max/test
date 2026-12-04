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

const JOINTS := ["body", "neck", "jaw", "tail", "hip_fl", "knee_fl", "hip_fr", "knee_fr", "hip_bl", "knee_bl", "hip_br", "knee_br"]
const BODY_HEIGHT := 0.58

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

var joints: Dictionary = {}
var material: ShaderMaterial
var _pose: Dictionary = {}
var _offset := Vector3.ZERO
var _phase := 0.0
var _time := 0.0
var _seed := 0.0
var _action := ""
var _action_t := 0.0
var _action_dur := 1.0
var _action_impact := 0.5
var _impact_sent := false
var _hit := 0.0
var _flash := 0.0
var _dead := false
var _death_t := 0.0
var _death_dir := 1.0


func _ready() -> void:
	_seed = randf() * 100.0
	build()


func build() -> void:
	for c in get_children():
		c.queue_free()
	joints.clear()
	material = Materials.character()
	var fur := fur_color
	var dark := fur_color.darkened(0.35)
	var body := _joint("body", self, Vector3(0, BODY_HEIGHT, 0))
	_part(body, "torso", func(b: MeshBuilder) -> void:
		b.box(Vector3(0, 0.03, -0.16), Vector3(0.3, 0.34, 0.44), fur)
		b.box(Vector3(0, 0.02, 0.2), Vector3(0.25, 0.27, 0.42), fur.darkened(0.06))
		b.box(Vector3(0, -0.12, 0.0), Vector3(0.2, 0.08, 0.6), belly_color)
		b.box(Vector3(0, 0.12, -0.33), Vector3(0.34, 0.36, 0.14), fur.lightened(0.08))
		b.box(Vector3(0, 0.17, 0.02), Vector3(0.12, 0.04, 0.6), dark))
	var neck := _joint("neck", body, Vector3(0, 0.14, -0.38))
	_part(neck, "head", func(b: MeshBuilder) -> void:
		b.box(Vector3(0, 0.07, -0.1), Vector3(0.23, 0.2, 0.24), fur)
		b.tapered_box(Vector3(0, 0.03, -0.2), Vector2(0.13, 0.11), Vector2(0.08, 0.07), 0.2, fur.lightened(0.05), Vector3(-PI / 2, 0, 0))
		b.box(Vector3(0, 0.03, -0.42), Vector3(0.06, 0.05, 0.04), Color("141210"))
		b.box(Vector3(-0.065, 0.11, -0.225), Vector3(0.045, 0.025, 0.01), Color("c89a30"))
		b.box(Vector3(0.065, 0.11, -0.225), Vector3(0.045, 0.025, 0.01), Color("c89a30"))
		for side in [-1, 1]:
			b.tapered_box(Vector3(0.075 * side, 0.16, -0.04), Vector2(0.07, 0.05), Vector2(0.015, 0.015), 0.12, dark))
	var jaw := _joint("jaw", neck, Vector3(0, 0.0, -0.18))
	_part(jaw, "jaw", func(b: MeshBuilder) -> void:
		b.box(Vector3(0, -0.02, -0.1), Vector3(0.1, 0.04, 0.2), fur.lightened(0.02))
		b.box(Vector3(0, 0.005, -0.12), Vector3(0.08, 0.012, 0.16), Color("e0d8c0")))
	var tail := _joint("tail", body, Vector3(0, 0.1, 0.4))
	_part(tail, "tail", func(b: MeshBuilder) -> void:
		b.limb(Vector3.ZERO, Vector3(0, -0.12, 0.2), 0.055, 0.06, 5, fur)
		b.limb(Vector3(0, -0.12, 0.2), Vector3(0, -0.2, 0.38), 0.06, 0.02, 5, dark))
	for leg in [["fl", Vector3(-0.1, -0.06, -0.26)], ["fr", Vector3(0.1, -0.06, -0.26)], ["bl", Vector3(-0.095, -0.04, 0.3)], ["br", Vector3(0.095, -0.04, 0.3)]]:
		var leg_name: String = leg[0]
		var back := leg_name.begins_with("b")
		var hip := _joint("hip_" + leg_name, body, leg[1])
		_part(hip, "thigh_" + leg_name, func(b: MeshBuilder) -> void:
			b.limb(Vector3.ZERO, Vector3(0, -0.25, 0.0), 0.075 if back else 0.065, 0.045, 5, fur))
		var knee := _joint("knee_" + leg_name, hip, Vector3(0, -0.25, 0))
		_part(knee, "shin_" + leg_name, func(b: MeshBuilder) -> void:
			b.limb(Vector3.ZERO, Vector3(0, -0.26, 0), 0.042, 0.032, 5, fur.darkened(0.08))
			b.box(Vector3(0, -0.28, -0.03), Vector3(0.07, 0.04, 0.11), dark))
	for j in JOINTS:
		_pose[j] = Vector3.ZERO


func _joint(jname: String, parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = jname.capitalize().replace(" ", "")
	n.position = pos
	parent.add_child(n)
	joints[jname] = n
	return n


func _part(parent: Node3D, pname: String, builder: Callable) -> MeshInstance3D:
	var b := MeshBuilder.new(hash(pname))
	b.color_jitter = 0.04
	builder.call(b)
	var mi := MeshInstance3D.new()
	mi.mesh = b.commit()
	mi.material_override = material
	parent.add_child(mi)
	return mi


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


func hit_reaction(strength: float = 1.0) -> void:
	_hit = clampf(strength, 0.3, 1.5)
	flash(1.0)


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
	_time += delta
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - delta * 6.0)
		material.set_shader_parameter("flash", _flash)
	if _hit > 0.0:
		_hit = maxf(0.0, _hit - delta * 4.0)
	var target := _compute_pose(delta)
	var k := 1.0 - exp(-(30.0 if _action != "" else 14.0) * delta)
	for j in JOINTS:
		_pose[j] = (_pose[j] as Vector3).lerp(target.get(j, Vector3.ZERO), k)
		joints[j].rotation_degrees = _pose[j]
	var off: Vector3 = target.get("lunge", Vector3.ZERO) - target.get("drop", Vector3.ZERO)
	_offset = _offset.lerp(off + Vector3(0, float(target.get("bob", 0.0)), 0), k)
	joints["body"].position = Vector3(0, BODY_HEIGHT + _offset.y, _offset.z)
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
		pose["body"] += Vector3(-10.0 * _hit, 0, 8.0 * _hit)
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
