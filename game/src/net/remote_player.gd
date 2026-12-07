class_name RemotePlayer
extends CharacterBody3D
## Survivant d'un autre joueur, tel qu'on le voit chez soi.
##
## Sa position, son orientation et son allure arrivent par le réseau (15 fois par
## seconde) et sont interpolées ; ses actions (coups, tirs, soins, roulades...) sont
## rejouées par le même modèle animé que le joueur local.
## Chez l'hôte, les ennemis le perçoivent et l'attaquent comme le joueur local :
## les dégâts sont transmis à son propriétaire, seul juge de sa santé.

const PALETTE := [
	[Color("b88a6a"), Color("2a1e14"), Color("4a5a3c")],
	[Color("8a6248"), Color("141010"), Color("5a3a32")],
	[Color("d2a888"), Color("6a4a2a"), Color("38485a")],
	[Color("a07a5a"), Color("3a3a3a"), Color("5a5236")],
]
const ATTACK_ACTIONS := ["swing", "stab", "punch", "thrust", "shoot"]
const ACTION_SOUNDS := {
	"swing": "swing", "stab": "swing", "punch": "swing", "thrust": "swing",
	"reload": "reload", "dodge": "dodge", "bandage": "bandage", "use": "eat",
}
const BAR_WIDTH := 0.8

var peer_id := 0
var zone_id := ""
var model: HumanoidModel
var dead := false
var sleeping := false
var sneaking := false
var flashlight_on := false
var health_ratio := 1.0
var _target_pos := Vector3.INF
var _target_rot := 0.0
var _net_vel := Vector3.ZERO
var _attack_until := 0
var _shape: CollisionShape3D
var _label: Label3D
var _bar_mesh: QuadMesh
var _bar_fill: MeshInstance3D
var _light: SpotLight3D


func setup(id: int) -> RemotePlayer:
	peer_id = id
	name = "Avatar_%d" % id
	return self


func _ready() -> void:
	add_to_group("players")
	collision_layer = 2
	collision_mask = 0
	_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	_shape.shape = capsule
	_shape.position = Vector3(0, 0.9, 0)
	add_child(_shape)
	model = HumanoidModel.new()
	model.name = "Model"
	var colors: Array = PALETTE[peer_id % PALETTE.size()]
	model.skin_color = colors[0]
	model.hair_color = colors[1]
	model.shirt_color = colors[2]
	# Un corps différent par joueur ; le haut prend en partie la couleur du joueur.
	model.body_id = CharacterBodies.pick("remote", peer_id)
	model.cloth_tint = Vector2(0.5, 0.0)
	add_child(model)
	model.footstep.connect(func() -> void:
		var z: Zone = Game.world.zone if Game.world else null
		var surf := z.footstep_surface(global_position) if z else "dirt"
		Audio.footstep(global_position, surf, -16.0 if model.sneaking else (-8.0 if model.sprinting else -11.0)))
	_light = SpotLight3D.new()
	_light.light_color = Color("fff1c8")
	_light.light_energy = 2.6
	_light.visible = false
	_light.spot_range = 16.0
	_light.spot_angle = 32.0
	_light.position = Vector3(0.15, 1.35, -0.3)
	_light.set_meta("attachment", true)
	model.add_child(_light)
	_build_overlay()
	visible = false


func _build_overlay() -> void:
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.pixel_size = 0.004
	_label.font_size = 64
	_label.outline_size = 14
	_label.font = UITheme.font_semibold
	_label.modulate = Color("e8dcc0")
	_label.outline_modulate = Color(0, 0, 0, 0.85)
	_label.position = Vector3(0, 2.45, 0)
	_label.text = Net.player_name(peer_id)
	add_child(_label)
	var bar := Node3D.new()
	bar.position = Vector3(0, 2.22, 0)
	add_child(bar)
	var bg := MeshInstance3D.new()
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(BAR_WIDTH + 0.04, 0.1)
	bg.mesh = bg_mesh
	bg.material_override = _bar_material(Color(0.05, 0.04, 0.03, 0.85), 2)
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.add_child(bg)
	_bar_fill = MeshInstance3D.new()
	_bar_mesh = QuadMesh.new()
	_bar_fill.mesh = _bar_mesh
	_bar_fill.material_override = _bar_material(Color("6fae5a"), 3)
	_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bar.add_child(_bar_fill)
	_update_bar()


func _bar_material(c: Color, priority: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority
	return m


func _update_bar() -> void:
	var r := clampf(health_ratio, 0.0, 1.0)
	var w := maxf(BAR_WIDTH * r, 0.001)
	_bar_mesh.size = Vector2(w, 0.06)
	_bar_mesh.center_offset = Vector3(-BAR_WIDTH * 0.5 + w * 0.5, 0, 0)
	(_bar_fill.material_override as StandardMaterial3D).albedo_color = Color("6fae5a") if r > 0.5 else (Color("d0a040") if r > 0.25 else Color("c04a3a"))


# --- État reçu du réseau ------------------------------------------------------------------

## d : [x, z, orientation, vx, vz, drapeaux, santé (0-1)]
func apply_state(state_zone: String, d: PackedFloat32Array, same_zone: bool) -> void:
	if d.size() < 7:
		return
	zone_id = state_zone
	var was_visible := visible
	visible = same_zone
	_target_pos = Vector3(d[0], 0.0, d[1])
	_target_rot = d[2]
	_net_vel = Vector3(d[3], 0.0, d[4])
	var flags := int(d[5])
	model.sprinting = flags & 1 != 0
	sneaking = flags & 2 != 0
	model.sneaking = sneaking
	model.aiming = flags & 4 != 0
	flashlight_on = flags & 8 != 0
	_light.visible = flashlight_on
	var is_dead_now := flags & 16 != 0
	if is_dead_now != dead:
		if is_dead_now:
			_set_dead()
		else:
			_set_alive()
	sleeping = flags & 32 != 0
	health_ratio = d[6]
	_update_bar()
	if not was_visible and visible:
		global_position = _target_pos
		model.rotation.y = _target_rot
	_shape.disabled = not visible or dead


func set_look(look: Array) -> void:
	if look.size() < 5:
		return
	model.set_equipment(str(look[0]), str(look[1]), str(look[2]), str(look[3]))
	model.set_held_item(str(look[4]))


func refresh_name() -> void:
	_label.text = Net.player_name(peer_id)


func play_action(action: String, duration: float) -> void:
	if dead:
		return
	model.play_action(action, duration)
	if action in ATTACK_ACTIONS:
		_attack_until = Time.get_ticks_msec() + int(duration * 1000.0)
	if visible and ACTION_SOUNDS.has(action):
		Audio.play_3d(str(ACTION_SOUNDS[action]), global_position + Vector3.UP, -7.0, 0.12)


func on_event(kind: String, arg: float) -> void:
	match kind:
		"die":
			_set_dead()
		"revive":
			_set_alive()
		"hit":
			model.hit_reaction(clampf(arg / 15.0, 0.4, 1.4))
			if visible:
				var root: Node = Game.world.zone.effects_root if Game.world and Game.world.zone else get_parent()
				Effects.burst(root, global_position + Vector3.UP * 1.2, "blood", 6)
				Audio.play_3d("player_hurt", global_position, -4.0)


func _set_dead() -> void:
	if dead:
		return
	dead = true
	model.die()
	_shape.disabled = true
	if visible:
		Audio.play_3d("player_death", global_position, -2.0)


func _set_alive() -> void:
	if not dead:
		return
	dead = false
	model.revive()
	_shape.disabled = not visible


func _physics_process(delta: float) -> void:
	if _target_pos == Vector3.INF:
		return
	var to := _target_pos - global_position
	to.y = 0.0
	if to.length() > 6.0:
		global_position = _target_pos
	else:
		global_position += to * (1.0 - exp(-12.0 * delta))
	global_position.y = 0.0
	velocity = _net_vel
	model.move_velocity = _net_vel if not dead else Vector3.ZERO
	model.rotation.y = lerp_angle(model.rotation.y, _target_rot, 1.0 - exp(-16.0 * delta))


# --- Interface commune avec Player (utilisée par l'IA des ennemis) ---------------------------------

func is_dead() -> bool:
	return dead


func is_targetable() -> bool:
	return visible and not dead and is_inside_tree()


func is_attacking() -> bool:
	return Time.get_ticks_msec() < _attack_until


func body_radius() -> float:
	return 0.35


func visibility_factor() -> float:
	var f := 1.0
	if Game.is_night():
		f = 1.0 if flashlight_on else 0.55
	if sneaking:
		f *= 0.6
	return f


## Dégâts infligés par un ennemi (chez l'hôte) : transmis au joueur concerné.
func take_damage(amount: float, source_pos: Vector3, info: Dictionary = {}) -> void:
	if dead:
		return
	Net.sync.damage_peer(peer_id, amount, source_pos, info)
