class_name Player
extends CharacterBody3D
## Le survivant contrôlé par le joueur.
##
## Commandes : ZQSD/WASD (touches physiques), Maj = courir, Ctrl = se faufiler,
## Espace = esquiver, souris = viser, clic gauche = attaquer / récolter,
## clic droit = épauler, E = interagir (maintenir pour récolter), R = recharger,
## 1-6 = ceinture, F = lampe torche.
##
## Les données persistantes (stats, inventaire...) sont dans Game.player (PlayerData) ;
## ce nœud ne gère que la présence physique, les actions et les animations.

signal action_progress(ratio: float, label: String)
signal held_item_changed

enum State { FREE, ATTACK, HARVEST, TIMED, USE, RELOAD, DODGE, SLEEP, DEAD }

const WALK_SPEED := 4.1
const SPRINT_SPEED := 6.7
const SNEAK_SPEED := 1.9
const AIM_SPEED := 2.6
const ACCEL := 16.0
const DODGE_SPEED := 9.5
const DODGE_TIME := 0.3
const DODGE_COST := 22.0
## Délai après un coup pendant lequel le suivant continue l'enchaînement (3e = coup final).
const COMBO_WINDOW := 0.5
## Bonus de dégâts du coup qui suit une esquive parfaite (riposte), et sa durée.
const RIPOSTE_BONUS := 1.5
const RIPOSTE_TIME := 1.5
const FIST_WEAPON := {"type": "melee", "class": "blunt", "damage": 7, "cooldown": 0.55, "range": 1.4, "arc": 80, "stamina": 5, "knockback": 1.5, "stagger": 0, "anim": "punch"}

var data: PlayerData
var model: HumanoidModel
var camera_rig: CameraRig
var zone: Zone
var state := State.FREE
var aim_point := Vector3.ZERO
var aiming := false
var focus: Interactable = null
## Vrai quand un écran d'interface est ouvert : les commandes de jeu sont ignorées.
var input_blocked := false
## Mode construction : le clic gauche place un élément au lieu d'attaquer.
var build_mode := false
## Invincibilité du code HUGO44 (CheatCodes) : aucun dégât, santé maintenue au maximum.
var god_mode := false

var _attack_cd := 0.0
var _invulnerable := 0.0
var _harvest_target: Interactable
var _harvest_tool: ItemStack
var _timed_target: Interactable
var _timed_t := 0.0
var _timed_dur := 1.0
var _timed_label := ""
var _timed_anim := ""
var _use_inv: Inventory
var _use_slot := -1
var _use_id := ""
var _use_t := 0.0
var _use_dur := 1.0
var _reload_t := 0.0
var _reload_dur := 1.0
var _dodge_dir := Vector3.ZERO
var _dodge_t := 0.0
var _step_t := 0.0
var _knockback := Vector3.ZERO
var _facing := Vector3.FORWARD
var _attack_weapon: Dictionary = {}
var _held_id := ""
var _focus_timer := 0.0
var flashlight: SpotLight3D
var flashlight_on := false
var _last_pos := Vector3.ZERO
var _combo := 0
var _combo_t := 99.0
var _finisher := false
var _impact_done := false
var _lock: Node3D = null
var _lunge := Vector3.ZERO
var _lunge_t := 0.0
var _buffer := ""
var _buffer_t := 0.0
var _perfect_ready := false
var _riposte_t := 0.0
var _dodge_from := Vector3.ZERO


func _ready() -> void:
	add_to_group("players")
	data = Game.player
	collision_layer = 2
	collision_mask = 1 | 4 | 16
	var cs := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	cs.shape = capsule
	cs.position = Vector3(0, 0.9, 0)
	add_child(cs)
	model = HumanoidModel.new()
	model.name = "Model"
	# En multijoueur, chaque joueur a son corps (le même chez tous les participants).
	model.body_id = CharacterBodies.pick("remote", Net.my_id()) if Net.is_guest() else CharacterBodies.pick("player")
	model.skin_color = Color("c49a7c")
	model.hair_color = Color("3a2a1c")
	add_child(model)
	model.action_impact.connect(_on_action_impact)
	model.action_finished.connect(_on_action_finished)
	model.footstep.connect(func() -> void:
		if state != State.DODGE:
			Audio.footstep(global_position, ground_surface(), -14.0 if model.sneaking else (-6.0 if model.sprinting else -9.0)))
	var listener := AudioListener3D.new()
	listener.position = Vector3(0, 1.6, 0)
	add_child(listener)
	listener.make_current()
	Audio.listener = listener
	flashlight = SpotLight3D.new()
	flashlight.light_color = Color("fff1c8")
	flashlight.light_energy = 2.6
	# Éteinte = masquée : une lampe à énergie nulle mais visible coûterait quand même
	# son ombre et une passe de rendu supplémentaire à chaque image.
	flashlight.visible = false
	flashlight.spot_range = 16.0
	flashlight.spot_angle = 32.0
	# Ombres de la lampe à partir du réglage d'ombres « Moyennes » (passe supplémentaire).
	flashlight.shadow_enabled = Settings.graphics("shadows") >= 2
	Settings.changed.connect(_on_settings_changed)
	flashlight.position = Vector3(0.15, 1.35, -0.3)
	flashlight.set_meta("attachment", true)
	model.add_child(flashlight)
	data.equipment.changed.connect(_on_equipment_changed)
	data.inventory.changed.connect(_refresh_held)
	_on_equipment_changed()
	_refresh_held()
	_last_pos = global_position


func _on_settings_changed() -> void:
	flashlight.shadow_enabled = Settings.graphics("shadows") >= 2


func _exit_tree() -> void:
	if data:
		if data.equipment.changed.is_connected(_on_equipment_changed):
			data.equipment.changed.disconnect(_on_equipment_changed)
		if data.inventory.changed.is_connected(_refresh_held):
			data.inventory.changed.disconnect(_refresh_held)


# --- Boucle principale ------------------------------------------------------------

func _physics_process(delta: float) -> void:
	RenderingServer.global_shader_parameter_set("player_position", global_position)
	if state == State.DEAD:
		velocity = Vector3.ZERO
		return
	_attack_cd = maxf(0.0, _attack_cd - delta)
	_invulnerable = maxf(0.0, _invulnerable - delta)
	_riposte_t = maxf(0.0, _riposte_t - delta)
	if state != State.ATTACK:
		_combo_t += delta
	if _buffer != "":
		_buffer_t -= delta
		if _buffer_t <= 0.0:
			_buffer = ""
		elif state == State.FREE or (state == State.ATTACK and _impact_done):
			# Esquive demandée pendant la préparation d'un coup : elle part dès l'impact.
			_buffer = ""
			dodge()
	if camera_rig:
		aim_point = camera_rig.mouse_ground_point(1.0)

	var input := Vector2.ZERO
	if not input_blocked:
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var dir := Vector3(input.x, 0, input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()

	var stats := data.stats
	var sprinting := false
	var sneaking := not input_blocked and Input.is_action_pressed("sneak")
	aiming = not input_blocked and Input.is_action_pressed("aim") and state in [State.FREE, State.ATTACK]
	var speed := WALK_SPEED
	if sneaking:
		speed = SNEAK_SPEED
	elif aiming:
		speed = AIM_SPEED
	elif not input_blocked and Input.is_action_pressed("sprint") and dir.length() > 0.1 and stats.can_sprint() and state == State.FREE:
		speed = SPRINT_SPEED
		sprinting = true
	speed *= stats.speed_multiplier()

	match state:
		State.DODGE:
			_dodge_t -= delta
			velocity = _dodge_dir * DODGE_SPEED * (0.4 + _dodge_t / DODGE_TIME)
			if _dodge_t <= 0.0:
				state = State.FREE
		State.HARVEST, State.SLEEP:
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-12.0 * delta))
			if state == State.HARVEST and dir.length() > 0.3:
				_cancel_harvest()
		State.TIMED:
			velocity = velocity.lerp(Vector3.ZERO, 1.0 - exp(-12.0 * delta))
			if dir.length() > 0.3:
				_cancel_timed("Action interrompue")
			else:
				_timed_t += delta
				action_progress.emit(_timed_t / _timed_dur, _timed_label)
				if not model.is_busy():
					model.play_action(_timed_anim, 0.9)
				if _timed_t >= _timed_dur:
					_complete_timed()
		State.USE:
			velocity = velocity.lerp(dir * speed * 0.5, 1.0 - exp(-ACCEL * delta))
			_use_t += delta
			action_progress.emit(_use_t / _use_dur, Database.item_name(_use_id))
			if _use_t >= _use_dur:
				_complete_use()
		State.RELOAD:
			velocity = velocity.lerp(dir * speed * 0.7, 1.0 - exp(-ACCEL * delta))
			_reload_t += delta
			action_progress.emit(_reload_t / _reload_dur, "Rechargement")
			if _reload_t >= _reload_dur:
				_complete_reload()
		_:
			var target_v := dir * speed
			if state == State.ATTACK:
				target_v *= 0.55
			velocity = velocity.lerp(target_v, 1.0 - exp(-ACCEL * delta))
			if _lunge_t > 0.0:
				# Pas en avant vers l'ennemi visé pendant la préparation du coup.
				_lunge_t -= delta
				velocity += _lunge

	velocity += _knockback
	_knockback = _knockback.lerp(Vector3.ZERO, 1.0 - exp(-10.0 * delta))
	velocity.y = 0.0
	move_and_slide()
	global_position.y = 0.0

	# Orientation : vers la visée quand on combat, sinon vers le déplacement.
	var face := Vector3.ZERO
	if state == State.ATTACK and is_instance_valid(_lock) and _lock.is_alive():
		face = _lock.global_position - global_position
	elif state in [State.ATTACK, State.RELOAD] or aiming:
		face = aim_point - global_position
	elif state in [State.HARVEST, State.TIMED] and is_instance_valid(_harvest_target if state == State.HARVEST else _timed_target):
		var t: Interactable = _harvest_target if state == State.HARVEST else _timed_target
		face = t.interaction_point() - global_position
	elif state == State.DODGE:
		face = _dodge_dir
	elif velocity.length() > 0.4:
		face = velocity
	face.y = 0.0
	if face.length() > 0.05:
		_facing = MathUtil.turn_towards(_facing, face.normalized(), 1.0 - exp(-(20.0 if state == State.ATTACK or aiming else 11.0) * delta))
		model.rotation.y = atan2(-_facing.x, -_facing.z)

	# Animation de locomotion
	model.move_velocity = velocity
	model.sprinting = sprinting
	model.sneaking = sneaking
	model.aiming = aiming or (state == State.ATTACK and _attack_weapon.get("type", "") == "firearm")

	# Statistiques de survie
	var ctx := {
		"sprinting": sprinting,
		"overloaded": data.is_overloaded(),
		"in_toxic": zone != null and zone.toxic,
		"toxic_protected": data.protects_from("toxic"),
		"near_fire": zone != null and zone.is_near_fire(global_position),
	}
	var cause := stats.tick(delta, ctx)
	if god_mode:
		stats.health = stats.max_health
		cause = ""
	if cause != "":
		die(cause)
		return

	# Bruit des pas
	var moved := global_position.distance_to(_last_pos)
	data.counters["distance"] = float(data.counters.get("distance", 0.0)) + moved
	_last_pos = global_position
	if velocity.length() > 0.8 and state != State.DODGE:
		_step_t -= delta
		if _step_t <= 0.0:
			# Le son des pas suit l'animation (HumanoidModel.footstep) ; le bruit entendu
			# par les ennemis garde son rythme de jeu.
			_step_t = 0.3 if sprinting else (0.62 if sneaking else 0.42)
			emit_noise(9.0 if sprinting else (1.5 if sneaking else 4.0))

	# Interaction maintenue (récolte continue) et attaque maintenue
	if not input_blocked:
		if Input.is_action_pressed("attack") and state == State.FREE and _attack_cd <= 0.0 and not build_mode:
			attack()

	_focus_timer -= delta
	if _focus_timer <= 0.0:
		_focus_timer = 0.08
		_update_focus()


func _unhandled_input(event: InputEvent) -> void:
	if input_blocked or state == State.DEAD:
		return
	if event.is_action_pressed("interact"):
		interact_with_focus()
	elif event.is_action_pressed("dodge"):
		dodge()
	elif event.is_action_pressed("reload"):
		start_reload()
	elif event.is_action_pressed("flashlight"):
		toggle_flashlight()
	else:
		for i in PlayerData.HOTBAR_SIZE:
			if event.is_action_pressed("hotbar_%d" % (i + 1)):
				select_hotbar(i)
				break


# --- Ciblage des interactions -------------------------------------------------------

func _update_focus() -> void:
	var best: Interactable = null
	if state in [State.FREE, State.ATTACK]:
		var best_score := INF
		var mouse_pos := get_viewport().get_mouse_position()
		var cam := camera_rig.camera if camera_rig else null
		for n in get_tree().get_nodes_in_group("interactable"):
			var it := n as Interactable
			if it == null or not it.can_be_targeted():
				continue
			var p := it.interaction_point()
			var flat := Vector3(p.x - global_position.x, 0, p.z - global_position.z)
			var edge_dist := flat.length() - it.interaction_radius()
			if edge_dist > it.interact_range + 0.6:
				continue
			var score := edge_dist
			# Préfère ce qui est devant le personnage et sous le curseur.
			if flat.length() > 0.01:
				score -= _facing.dot(flat.normalized()) * 0.6
			if cam:
				var screen := cam.unproject_position(p)
				if screen.distance_to(mouse_pos) < 70.0:
					score -= 1.2
			if score < best_score:
				best_score = score
				best = it
	if best != focus:
		if is_instance_valid(focus):
			focus.set_highlight(false)
		focus = best
		if focus:
			focus.set_highlight(true)


func _in_range(it: Interactable) -> bool:
	var p := it.interaction_point()
	var flat := Vector2(p.x - global_position.x, p.z - global_position.z)
	return flat.length() - it.interaction_radius() <= it.interact_range


func interact_with_focus() -> void:
	if state != State.FREE or not is_instance_valid(focus):
		return
	if not _in_range(focus):
		Events.notify.emit("Trop loin", "warn")
		return
	var reason := focus.get_block_reason(self)
	if reason != "":
		Events.notify.emit(reason, "warn")
		Audio.ui("ui_error")
		return
	var action := focus.get_action(self)
	match str(action.get("kind", "instant")):
		"instant":
			focus.interact(self)
		"timed":
			_start_timed(focus, action)
		"harvest":
			_start_harvest(focus, action)


func _start_timed(target: Interactable, action: Dictionary) -> void:
	state = State.TIMED
	_timed_target = target
	_timed_t = 0.0
	_timed_dur = float(action.get("duration", 1.0))
	_timed_anim = str(action.get("anim", "search"))
	_timed_label = target.get_prompt(self)
	model.play_action(_timed_anim, 0.9)
	if action.has("noise"):
		emit_noise(float(action["noise"]))
	if action.has("open_sound"):
		Audio.play_3d(str(action["open_sound"]), target.interaction_point(), -5.0, 0.05)
	if action.has("sound"):
		Audio.play_3d(str(action["sound"]), global_position, -4.0)


func _complete_timed() -> void:
	state = State.FREE
	model.stop_action()
	action_progress.emit(-1.0, "")
	if is_instance_valid(_timed_target):
		_timed_target.interact(self)
	_timed_target = null


func _cancel_timed(message: String = "") -> void:
	if state != State.TIMED:
		return
	state = State.FREE
	_timed_target = null
	model.stop_action()
	action_progress.emit(-1.0, "")
	if message != "":
		Events.notify.emit(message, "info")


# --- Récolte -----------------------------------------------------------------------

func _start_harvest(target: Interactable, action: Dictionary) -> void:
	state = State.HARVEST
	_harvest_target = target
	_harvest_tool = action.get("tool", null)
	if _harvest_tool:
		model.set_held_item(_harvest_tool.id)
	elif _held_id != "":
		model.set_held_item("")
	var stamina_cost := 3.0 if _harvest_tool == null else 5.0
	if not data.stats.use_stamina(stamina_cost):
		Events.notify.emit("Trop épuisé", "warn")
		_end_harvest()
		return
	model.play_action(str(action.get("anim", "gather")), float(action.get("duration", 0.9)))


func _end_harvest() -> void:
	state = State.FREE
	_harvest_target = null
	_harvest_tool = null
	model.set_held_item(_held_id)


func _cancel_harvest() -> void:
	model.stop_action()


## Meilleur outil du type demandé dans l'inventaire (l'objet en main est prioritaire).
func find_tool(kind: String, min_tier: int = 1) -> ItemStack:
	var held := data.held_stack()
	if held and held.def().is_tool() and str(held.def().tool.get("kind", "")) == kind and int(held.def().tool.get("tier", 1)) >= min_tier:
		return held
	var best: ItemStack = null
	for s in data.inventory.slots:
		if s == null or not s.def().is_tool():
			continue
		var t: Dictionary = s.def().tool
		if str(t.get("kind", "")) != kind or int(t.get("tier", 1)) < min_tier:
			continue
		if best == null or int(t.get("tier", 1)) > int(best.def().tool.get("tier", 1)) or (int(t.get("tier", 1)) == int(best.def().tool.get("tier", 1)) and s.durability > best.durability):
			best = s
	return best


## Use d'un outil ou d'une arme ; le retire s'il casse.
func wear_item(stack: ItemStack, amount: float = 1.0) -> void:
	if stack == null or stack.durability < 0.0:
		return
	amount *= maxf(0.4, 1.0 - data.progression.bonus("tool_durability"))
	if stack.wear(amount):
		var idx := data.inventory.slots.find(stack)
		if idx >= 0:
			data.inventory.set_slot(idx, null)
		Events.notify.emit("%s s'est cassé !" % stack.def().name, "bad")
		Audio.play("item_break", -2.0)
	else:
		data.inventory.changed.emit()


## Donne des objets ; ce qui ne rentre pas est déposé au sol.
func receive_items(item_id: String, count: int) -> void:
	var leftover := data.give(item_id, count)
	if count - leftover > 0 and Settings.get_value("game", "damage_numbers"):
		Effects.float_text(zone.effects_root if zone else get_parent(), global_position + Vector3.UP * 2.1, "+%d %s" % [count - leftover, Database.item_name(item_id)], Color("e8d9a8"), 36)
	if leftover > 0:
		Game.drop_items_near_player([ItemStack.create(item_id, leftover)])
		Events.notify.emit("Inventaire plein : %s au sol" % Database.item_name(item_id), "warn")


# --- Combat --------------------------------------------------------------------------

func current_weapon() -> Dictionary:
	var held := data.held_stack()
	if held and held.def().is_weapon():
		return held.def().weapon
	return FIST_WEAPON


func attack() -> void:
	if state != State.FREE or _attack_cd > 0.0:
		return
	var weapon := current_weapon()
	if weapon.get("type", "") == "firearm":
		_shoot()
		return
	var cost := float(weapon.get("stamina", 6))
	if not data.stats.use_stamina(cost):
		Events.notify.emit("Trop épuisé pour frapper", "warn")
		_attack_cd = 0.4
		return
	# Enchaînement : un coup lancé juste après le précédent continue la série ; le
	# troisième est un coup final, plus lent mais plus lourd.
	_combo = (_combo + 1) % 3 if _combo_t < COMBO_WINDOW else 0
	_finisher = _combo == 2
	_attack_weapon = weapon
	state = State.ATTACK
	_impact_done = false
	var cooldown := float(weapon.get("cooldown", 0.8)) * (1.2 if _finisher else 1.0)
	_attack_cd = cooldown
	var anim := _combo_anim(str(weapon.get("anim", "swing")), _combo)
	model.play_action(anim, cooldown * 0.95)
	_soft_lock(weapon, cooldown * 0.95 * model.impact_fraction(anim))
	var heavy := _finisher or float(weapon.get("damage", 10)) >= 28.0
	Audio.play_3d("swing_heavy" if heavy else "swing", global_position + Vector3.UP, -6.0, 0.12)


## Animation du coup selon son rang dans l'enchaînement.
static func _combo_anim(base: String, rank: int) -> String:
	match base:
		"swing":
			return ["swing", "swing_b", "overhead"][rank]
		"stab":
			return ["stab", "slash", "thrust"][rank]
		"thrust":
			return ["thrust", "thrust", "lunge"][rank]
		"punch":
			return ["punch", "punch_l", "punch"][rank]
	return base


## Verrouillage doux : l'ennemi le plus proche dans la direction visée attire le coup.
## Le personnage se tourne vers lui et, s'il est un peu loin, avance d'un pas pendant
## la préparation (`windup` secondes).
func _soft_lock(weapon: Dictionary, windup: float) -> void:
	_lock = null
	_lunge_t = 0.0
	var reach := float(weapon.get("range", 1.5))
	var aim := aim_point - global_position
	aim.y = 0.0
	var aim_dir := aim.normalized() if aim.length() > 0.2 else _facing
	var best := INF
	if zone:
		for e in zone.get_enemies():
			if not e.is_alive():
				continue
			var to: Vector3 = e.global_position - global_position
			to.y = 0.0
			var dist := to.length()
			if dist > reach + e.body_radius() + 1.3:
				continue
			var ang := aim_dir.angle_to(to.normalized()) if dist > 0.05 else 0.0
			if ang > deg_to_rad(60.0):
				continue
			var score := dist + ang * 2.0
			if score < best:
				best = score
				_lock = e
	var step := 0.35 if _finisher else 0.0
	var dir := _facing
	if _lock:
		var to := _lock.global_position - global_position
		to.y = 0.0
		if to.length() > 0.05:
			dir = to.normalized()
			_facing = dir
			model.rotation.y = atan2(-dir.x, -dir.z)
		step = clampf(to.length() - (reach * 0.7 + _lock.body_radius()), 0.0, 1.3)
	if step > 0.0 and windup > 0.05:
		_lunge = dir * step / (windup * 0.8)
		_lunge_t = windup * 0.8


func _melee_impact() -> void:
	_impact_done = true
	var weapon := _attack_weapon
	var cls := str(weapon.get("class", "blunt"))
	var reach := float(weapon.get("range", 1.5)) + (0.5 if _finisher and cls == "thrust" else 0.0)
	var arc := deg_to_rad(float(weapon.get("arc", 90))) * 0.5 * (1.25 if _finisher and cls != "thrust" else 1.0)
	var forward := _facing
	# Les plus proches d'abord ; la lance perce : deux ennemis alignés au plus.
	var targets: Array = []
	if zone:
		for e in zone.get_enemies():
			var to: Vector3 = e.global_position - global_position
			to.y = 0
			var dist := to.length()
			if dist > reach + e.body_radius():
				continue
			if dist > 0.3 and forward.angle_to(to.normalized()) > arc:
				continue
			targets.append([dist, e])
	targets.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var max_hits := 2 if cls == "thrust" else 3
	var hits := 0
	var crit := false
	for t in targets.slice(0, max_hits):
		var w := weapon
		if hits > 0 and cls == "thrust":
			w = weapon.duplicate()
			w["damage"] = float(weapon.get("damage", 10)) * 0.7
		var info := _damage_enemy(t[1], w, false)
		crit = crit or bool(info.get("crit", false))
		hits += 1
	var held := data.held_stack()
	if hits > 0:
		if held:
			wear_item(held, 1.0)
		# Impact : arrêt sur image selon le poids de l'arme, à-coup de caméra.
		model.hitstop(_hitstop(weapon, crit))
		Events.camera_shake.emit(0.18 + (0.14 if _finisher or crit else 0.0))
		Events.camera_kick.emit(forward, 0.1 + (0.1 if _finisher else 0.0))
		return
	# Aucun ennemi touché : frappe sur une ressource devant soi (récolte à la souris).
	if is_instance_valid(focus) and focus is Harvestable and _in_range(focus):
		var h := focus as Harvestable
		var to_h := h.interaction_point() - global_position
		to_h.y = 0
		if to_h.length() < 0.3 or forward.angle_to(to_h.normalized()) < arc + 0.4:
			var tool_kind := h.required_tool()
			var ok := tool_kind == "" or (held != null and held.def().is_tool() and str(held.def().tool.get("kind", "")) == tool_kind and int(held.def().tool.get("tier", 1)) >= int(h.res_def.get("tier", 1)))
			if ok:
				h.on_harvest_hit(self, held)
				if held and tool_kind != "":
					wear_item(held, 1.0)
			else:
				Events.notify.emit(h.get_block_reason(self) if h.get_block_reason(self) != "" else "Outil inadapté", "warn")


## Durée de l'arrêt sur image à l'impact : plus longue pour une arme lourde.
func _hitstop(weapon: Dictionary, crit: bool) -> float:
	return clampf(0.035 + float(weapon.get("damage", 10)) * 0.0016, 0.04, 0.095) + (0.03 if _finisher else 0.0) + (0.02 if crit else 0.0)


## Inflige les dégâts d'une arme à un ennemi ; renvoie les détails du coup.
## Identité des armes : la lame fait saigner, le contondant renverse au coup final,
## la lance interrompt une attaque en préparation, le couteau excelle par surprise,
## la chevrotine renverse à bout portant.
func _damage_enemy(enemy: Node, weapon: Dictionary, ranged: bool) -> Dictionary:
	var dmg := float(weapon.get("damage", 5))
	var prog := data.progression
	var cls := "bullet" if ranged else str(weapon.get("class", "blunt"))
	var crit_chance := 0.05 + prog.bonus("crit_chance")
	if ranged:
		dmg *= 1.0 + prog.bonus("firearm_damage")
		if aiming:
			crit_chance += 0.08
	else:
		dmg *= 1.0 + prog.bonus("melee_damage")
		if data.stats.has_effect("exhausted"):
			dmg *= 0.75
	dmg *= randf_range(0.9, 1.1)
	var crit := randf() < crit_chance
	var label := ""
	if not ranged:
		# Attaque surprise : ennemi qui ne vous a pas repéré, ou frappé dans le dos.
		var from_me: Vector3 = global_position - enemy.global_position
		from_me.y = 0.0
		var behind := from_me.length() > 0.05 and (enemy.facing_dir() as Vector3).angle_to(from_me.normalized()) > deg_to_rad(110.0)
		if not enemy.is_alerted() or behind:
			dmg *= float(weapon.get("backstab", 1.5))
			label = "Attaque surprise"
		if _riposte_t > 0.0:
			_riposte_t = 0.0
			dmg *= RIPOSTE_BONUS
			crit = true
			label = "Riposte"
	if crit:
		dmg *= 1.6
	if _finisher and not ranged:
		dmg *= 1.3
	var dist := (enemy.global_position as Vector3).distance_to(global_position)
	var knock := float(weapon.get("knockback", 2.0)) * (1.5 if _finisher and not ranged else 1.0)
	var knockdown := false
	if not ranged:
		knockdown = (_finisher and cls == "blunt") or (crit and knock >= 4.0)
	elif int(weapon.get("pellets", 1)) > 1 and dist < 4.0:
		knockdown = true
	var info := {
		"knockback": knock,
		"stagger": int(weapon.get("stagger", 1)) + (1 if _finisher and not ranged else 0),
		"bleed": float(weapon.get("bleed", 0.0)),
		"crit": crit,
		"class": cls,
		"hitstop": _hitstop(weapon, crit) if not ranged else (0.06 if float(weapon.get("damage", 10)) >= 60.0 else 0.03),
		"knockdown": knockdown,
		"interrupt": (cls == "thrust" or _finisher) and not ranged,
	}
	enemy.take_hit(dmg, global_position, info, self)
	if label != "" and zone:
		Effects.float_text(zone.effects_root, (enemy.global_position as Vector3) + Vector3.UP * 2.5, label, Color("ffd36a"), 34)
	return info


func _shoot() -> void:
	var held := data.held_stack()
	if held == null:
		return
	var weapon: Dictionary = held.def().weapon
	if held.ammo <= 0:
		Audio.play("dry_fire", -4.0)
		_attack_cd = 0.3
		if data.inventory.count_item(str(weapon.get("ammo", ""))) > 0:
			start_reload()
		else:
			Events.notify.emit("Plus de munitions (%s)" % Database.item_name(str(weapon.get("ammo", ""))), "warn")
		return
	held.ammo -= 1
	_attack_cd = float(weapon.get("cooldown", 0.5))
	_attack_weapon = weapon
	_finisher = false
	_impact_done = true
	_lock = null
	_lunge_t = 0.0
	state = State.ATTACK
	model.play_action("shoot", minf(0.25, _attack_cd * 0.9))
	var muzzle := global_position + Vector3.UP * 1.35 + _facing * 0.8
	var spread := float(weapon.get("spread", 3.0))
	if aiming:
		spread *= 0.45
	if velocity.length() > 1.0:
		spread *= 1.5
	spread *= maxf(0.3, 1.0 - data.progression.bonus("firearm_spread"))
	var base_dir := aim_point - muzzle
	base_dir.y = 0.0
	base_dir = base_dir.normalized() if base_dir.length() > 0.1 else _facing
	var space := get_world_3d().direct_space_state
	var pellets := int(weapon.get("pellets", 1))
	# Une balle de fusil de chasse traverse un premier ennemi et peut en toucher un second.
	var pierce := 2 if float(weapon.get("damage", 10)) >= 60.0 else 1
	var hit_any := false
	var ends := PackedVector3Array()
	for i in pellets:
		var dir := base_dir.rotated(Vector3.UP, deg_to_rad(randf_range(-spread, spread) * 0.5))
		var to := muzzle + dir * float(weapon.get("range", 20))
		var exclude: Array[RID] = [get_rid()]
		var end := to
		var power := 1.0
		for k in pierce:
			var q := PhysicsRayQueryParameters3D.create(muzzle, to, 1 | 4 | 16)
			q.exclude = exclude
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				end = to
				break
			end = hit["position"]
			var enemy := _find_enemy(hit["collider"])
			if enemy == null:
				Effects.burst(zone.effects_root if zone else get_parent(), end, "dust", 4, (muzzle - end).normalized())
				break
			var falloff := clampf(1.2 - muzzle.distance_to(end) / float(weapon.get("range", 20)), 0.45, 1.0)
			var w := weapon.duplicate()
			w["damage"] = float(weapon.get("damage", 10)) * falloff * power
			_damage_enemy(enemy, w, true)
			hit_any = true
			exclude.append(hit["rid"])
			power = 0.6
		Effects.tracer(zone.effects_root if zone else get_parent(), muzzle, end)
		ends.append(end)
	Effects.muzzle_flash(zone.effects_root if zone else get_parent(), muzzle)
	var shot_sound := str(weapon.get("sound", "gunshot_" + str(weapon.get("anim", "pistol"))))
	Audio.play_3d(shot_sound, muzzle, 2.0, 0.05)
	Net.sync.fx_shot(muzzle, ends, shot_sound)
	_weapon_mechanics(weapon)
	emit_noise(float(weapon.get("noise", 30)))
	Events.camera_shake.emit(0.22 if pellets == 1 else 0.4)
	wear_item(held, 1.0)
	data.inventory.changed.emit()
	if hit_any:
		Audio.play("hitmarker", -10.0, 0.05, "UI")


## Après le tir : pompe ou culasse actionnée, puis douille qui rebondit au sol
## (étouffée sur l'herbe, la terre ou l'eau).
func _weapon_mechanics(weapon: Dictionary) -> void:
	var cycle := str(weapon.get("cycle_sound", ""))
	var shell := str(weapon.get("shell", ""))
	var pos := global_position
	var delay := 0.0
	if cycle != "":
		delay = 0.32
		get_tree().create_timer(delay).timeout.connect(Audio.play_3d.bind(cycle, pos + Vector3.UP, -5.0, 0.03))
	if shell != "":
		var soft := ground_surface() in ["grass", "dirt", "mud", "water"]
		get_tree().create_timer(delay + 0.36).timeout.connect(Audio.play_3d.bind(shell, pos, -17.0 if soft else -11.0, 0.08))


## Surface sous les pieds (son des pas, des douilles).
func ground_surface() -> String:
	return zone.footstep_surface(global_position) if zone else "dirt"


func _find_enemy(collider: Object) -> Node:
	var n := collider as Node
	while n:
		if n.is_in_group("enemies"):
			return n
		n = n.get_parent()
	return null


func start_reload() -> void:
	if state != State.FREE:
		return
	var held := data.held_stack()
	if held == null or not held.def().is_firearm():
		return
	var weapon: Dictionary = held.def().weapon
	var mag := int(weapon.get("mag", 1))
	if held.ammo >= mag:
		return
	if data.inventory.count_item(str(weapon.get("ammo", ""))) <= 0:
		Events.notify.emit("Aucune munition : %s" % Database.item_name(str(weapon.get("ammo", ""))), "warn")
		return
	state = State.RELOAD
	_reload_t = 0.0
	_reload_dur = float(weapon.get("reload", 1.5))
	model.play_action("reload", _reload_dur)
	Audio.play_3d(str(weapon.get("reload_sound", "reload")), global_position, -4.0, 0.03)


func _complete_reload() -> void:
	state = State.FREE
	action_progress.emit(-1.0, "")
	var held := data.held_stack()
	if held == null or not held.def().is_firearm():
		return
	var weapon: Dictionary = held.def().weapon
	var need := int(weapon.get("mag", 1)) - held.ammo
	var got := data.inventory.remove_item(str(weapon.get("ammo", "")), need)
	held.ammo += got
	data.inventory.changed.emit()


## Esquive : roulade dans la direction de déplacement, ou bond en arrière sans direction.
## Possible aussi après l'impact d'un coup (annule sa fin) et pendant un rechargement ;
## demandée pendant la préparation d'un coup, elle part dès l'impact.
func dodge() -> void:
	if state == State.ATTACK and not _impact_done:
		_buffer = "dodge"
		_buffer_t = 0.4
		return
	if not state in [State.FREE, State.ATTACK, State.RELOAD]:
		return
	var cost := DODGE_COST * maxf(0.4, 1.0 - data.progression.bonus("dodge_cost"))
	if not data.stats.use_stamina(cost):
		Events.notify.emit("Trop épuisé pour esquiver", "warn")
		return
	if state == State.RELOAD:
		action_progress.emit(-1.0, "")
	_lunge_t = 0.0
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back") if not input_blocked else Vector2.ZERO
	var rolling := input.length() > 0.1
	_dodge_dir = Vector3(input.x, 0, input.y).normalized() if rolling else -_facing
	state = State.DODGE
	_dodge_t = DODGE_TIME
	_invulnerable = DODGE_TIME * 0.8
	_perfect_ready = true
	_dodge_from = global_position
	if rolling:
		_facing = _dodge_dir
		model.rotation.y = atan2(-_facing.x, -_facing.z)
		model.play_action("roll", DODGE_TIME * 1.45)
	else:
		model.play_action("dodge", DODGE_TIME * 1.3)
	Audio.play_3d("dodge", global_position, -6.0)


## Coup évité de justesse pendant une esquive : endurance rendue, l'attaquant est
## déséquilibré et le prochain coup est une riposte renforcée.
func _perfect_dodge(info: Dictionary) -> void:
	_perfect_ready = false
	_riposte_t = RIPOSTE_TIME
	data.stats.stamina = minf(data.stats.max_stamina(), data.stats.stamina + DODGE_COST * 0.6)
	Audio.play("perfect_dodge", -5.0, 0.03)
	if zone:
		Effects.float_text(zone.effects_root, global_position + Vector3.UP * 2.3, "Esquive parfaite", Color("a8dcff"), 36)
	Net.sync.expose_enemy(int(info.get("src", 0)))
	Events.player_stats_changed.emit()


## Dégâts reçus. info : bleed_chance, infection_chance, knockback.
func take_damage(amount: float, source_pos: Vector3, info: Dictionary = {}) -> void:
	if state == State.DEAD or god_mode:
		return
	if _invulnerable > 0.0:
		if _perfect_ready and state == State.DODGE:
			_perfect_dodge(info)
		return
	amount *= 1.0 - data.armor()
	data.stats.take_damage(amount)
	var from_dir := global_position - source_pos
	from_dir.y = 0.0
	model.hit_reaction(clampf(amount / 15.0, 0.4, 1.4), from_dir)
	Events.player_damaged.emit(amount)
	Events.camera_shake.emit(clampf(amount / 25.0, 0.2, 0.8))
	Audio.play_3d("player_hurt", global_position, -2.0)
	Effects.burst(zone.effects_root if zone else get_parent(), global_position + Vector3.UP * 1.2, "blood", 8)
	var push := global_position - source_pos
	push.y = 0
	if push.length() > 0.01:
		_knockback = push.normalized() * float(info.get("knockback", 2.0))
		Events.camera_kick.emit(push, clampf(amount / 60.0, 0.06, 0.25))
	if randf() < float(info.get("bleed_chance", 0.0)):
		if not data.stats.effects.has("bleeding"):
			Events.notify.emit("Vous saignez ! Utilisez un bandage.", "bad")
		data.stats.add_effect("bleeding")
	if randf() < float(info.get("infection_chance", 0.0)):
		if not data.stats.effects.has("infection"):
			Events.notify.emit("La blessure s'est infectée.", "bad")
		data.stats.add_effect("infection")
	if info.has("toxic_seconds") and not data.protects_from("toxic"):
		data.stats.add_effect("toxic", float(info["toxic_seconds"]))
	if state == State.TIMED:
		_cancel_timed("Interrompu !")
	elif state == State.USE:
		_cancel_use()
	Events.player_stats_changed.emit()
	if data.stats.health <= 0.0:
		die("Tué par %s" % str(info.get("killer", "un ennemi")))


func die(cause: String) -> void:
	if state == State.DEAD:
		return
	state = State.DEAD
	_harvest_target = null
	_timed_target = null
	action_progress.emit(-1.0, "")
	model.die()
	collision_layer = 0
	Audio.play("player_death", 0.0, 0.0)
	Game.handle_player_death(global_position)
	Events.player_died.emit(cause)


func revive_at(pos: Vector3) -> void:
	state = State.FREE
	collision_layer = 2
	global_position = pos
	model.revive()
	velocity = Vector3.ZERO
	_last_pos = pos


func is_dead() -> bool:
	return state == State.DEAD


## Cible valable pour les ennemis.
func is_targetable() -> bool:
	return state != State.DEAD and is_inside_tree()


## Esquive en cours, encore invulnérable : un coup qui arrive maintenant est évité de justesse.
func evading() -> bool:
	return state == State.DODGE and _invulnerable > 0.0 and _perfect_ready


func dodge_origin() -> Vector3:
	return _dodge_from


func is_attacking() -> bool:
	return state == State.ATTACK


func body_radius() -> float:
	return 0.35


func emit_noise(radius: float) -> void:
	radius *= maxf(0.2, 1.0 - data.progression.bonus("noise_reduction"))
	Events.noise_emitted.emit(global_position, radius, self)
	# Invité : l'IA des ennemis tourne chez l'hôte.
	Net.sync.send_noise(global_position, radius)


func toggle_flashlight() -> void:
	if data.inventory.count_item("flashlight") <= 0:
		Events.notify.emit("Vous n'avez pas de lampe torche", "warn")
		return
	flashlight_on = not flashlight_on
	flashlight.visible = flashlight_on
	Audio.play("click", -6.0)


## Visibilité pour l'IA (lampe allumée = repéré de plus loin la nuit).
func visibility_factor() -> float:
	var f := 1.0
	if Game.is_night():
		f = 1.0 if flashlight_on else 0.55
	if model.sneaking:
		f *= 0.6
	return f


# --- Ceinture, objets et consommables -----------------------------------------------

func select_hotbar(i: int) -> void:
	if state != State.FREE:
		return
	var s := data.inventory.get_slot(i)
	if s == null:
		data.active_slot = -1 if data.active_slot == i else i
		_refresh_held()
		return
	var d := s.def()
	if d.is_holdable():
		data.active_slot = -1 if data.active_slot == i else i
		_refresh_held()
		Audio.play("equip", -6.0)
	elif d.is_consumable():
		use_item(data.inventory, i)
	elif d.is_placeable():
		if Game.world and Game.world.has_method("start_placement"):
			Game.world.start_placement(data.inventory, i)
	elif d.is_wearable():
		equip_from(data.inventory, i)


func _refresh_held() -> void:
	var held := data.held_stack()
	var id := held.id if held else ""
	if data.active_slot >= 0 and data.inventory.get_slot(data.active_slot) == null and held == null:
		pass
	if id != _held_id:
		_held_id = id
		if state != State.HARVEST:
			model.set_held_item(id)
		held_item_changed.emit()


func _on_equipment_changed() -> void:
	var leftovers := data.update_slots()
	if not leftovers.is_empty():
		Game.drop_items_near_player(leftovers)
	model.set_equipment(_equip_id("head"), _equip_id("body"), _equip_id("legs"), _equip_id("back"))
	model.set_held_item(_held_id)


func _equip_id(slot_name: String) -> String:
	var s := data.equipped(slot_name)
	return s.id if s else ""


## Équipe un vêtement depuis un inventaire (échange avec l'emplacement correspondant).
func equip_from(inv: Inventory, slot: int) -> bool:
	var s := inv.get_slot(slot)
	if s == null or not s.def().is_wearable():
		return false
	var eq_index := PlayerData.EQUIP_SLOTS.find(str(s.def().wear.get("slot", "")))
	if eq_index < 0:
		return false
	if eq_index == PlayerData.BACK_SLOT and not data.can_change_backpack(s):
		Events.notify.emit("Videz d'abord les poches du sac actuel", "warn")
		return false
	var ok := Inventory.transfer(inv, slot, data.equipment, eq_index)
	if ok:
		Audio.play("equip", -4.0)
	return ok


## Utilise un consommable (nourriture, boisson, soin) depuis un inventaire.
func use_item(inv: Inventory, slot: int) -> void:
	if state != State.FREE:
		return
	var s := inv.get_slot(slot)
	if s == null:
		return
	var d := s.def()
	if d.is_wearable():
		equip_from(inv, slot)
		return
	if not d.is_consumable():
		return
	_use_inv = inv
	_use_slot = slot
	_use_id = s.id
	_use_t = 0.0
	_use_dur = float(d.use.get("use_time", 0.9))
	state = State.USE
	var anim := "bandage" if d.category == "medicine" else "use"
	model.play_action(anim, _use_dur)
	if d.use.get("read", false):
		Audio.play_3d("gather_leaves", global_position, -10.0)
	else:
		Audio.play_3d("bandage" if d.category == "medicine" else ("drink" if d.category == "drink" else "eat"), global_position, -4.0)


func _complete_use() -> void:
	state = State.FREE
	action_progress.emit(-1.0, "")
	var s := _use_inv.get_slot(_use_slot) if _use_inv else null
	if s == null or s.id != _use_id:
		# La pile a bougé : on cherche le même objet ailleurs.
		_use_slot = _use_inv.slots.find(_use_inv.slots.filter(func(x: ItemStack) -> bool: return x != null and x.id == _use_id).front()) if _use_inv and _use_inv.count_item(_use_id) > 0 else -1
		s = _use_inv.get_slot(_use_slot) if _use_slot >= 0 else null
	if s == null:
		return
	var d := s.def()
	var use := d.use.duplicate()
	if d.category == "food":
		for k in ["hunger", "health"]:
			if use.has(k):
				use[k] = float(use[k]) * (1.0 + data.progression.bonus("food_bonus"))
	var triggered := data.stats.apply_use(use, Game.rng)
	_use_inv.take_from_slot(_use_slot, 1)
	if use.get("read", false):
		Events.notify.emit(Exploration.read_note(data, Game.rng), "info")
	if use.has("returns"):
		receive_items(str(use["returns"]), 1)
	for t in triggered:
		Events.notify.emit("%s !" % StatusEffects.display_name(t), "bad" if StatusEffects.get_def(t).get("kind", "") == "bad" else "good")
	Events.player_stats_changed.emit()


func _cancel_use() -> void:
	state = State.FREE
	model.stop_action()
	action_progress.emit(-1.0, "")
	Events.notify.emit("Lecture interrompue" if Database.get_item(_use_id) and Database.get_item(_use_id).use.get("read", false) else "Soin interrompu", "warn")


# --- Repos ----------------------------------------------------------------------------

func set_sleeping(on: bool) -> void:
	if on:
		state = State.SLEEP
		model.play_action("sleep", 2.0)
	else:
		state = State.FREE
		model.stop_action()


# --- Événements d'animation ------------------------------------------------------------

func _on_action_impact(action: String) -> void:
	match state:
		State.ATTACK:
			if action != "shoot":
				_melee_impact()
		State.HARVEST:
			if is_instance_valid(_harvest_target):
				var continues := _harvest_target.on_harvest_hit(self, _harvest_tool)
				if _harvest_tool:
					wear_item(_harvest_tool, 1.0)
					if _harvest_tool.durability == 0.0:
						_harvest_tool = null
				if not continues:
					_harvest_target = null


func _on_action_finished(_action: String) -> void:
	match state:
		State.ATTACK:
			state = State.FREE
			_combo_t = 0.0
			_lock = null
		State.HARVEST:
			# Récolte continue tant que E est maintenu.
			if is_instance_valid(_harvest_target) and not input_blocked and Input.is_action_pressed("interact") and _in_range(_harvest_target) and _harvest_target.get_block_reason(self) == "":
				var action := _harvest_target.get_action(self)
				_harvest_tool = action.get("tool", null)
				if data.stats.use_stamina(3.0 if _harvest_tool == null else 5.0):
					model.play_action(str(action.get("anim", "gather")), float(action.get("duration", 0.9)))
					return
				Events.notify.emit("Trop épuisé", "warn")
			_end_harvest()
		State.DODGE:
			pass
