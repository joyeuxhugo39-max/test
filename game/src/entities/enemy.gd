class_name Enemy
extends CharacterBody3D
## Ennemi piloté par une machine à états : infectés, loups, pillards.
##
## Perception
##   - vue : distance (réduite la nuit sans lampe, ou accroupi), champ de vision,
##     ligne de vue (le décor et les murs bloquent) ; la « vigilance » monte
##     progressivement avant l'alerte (« ? » puis « ! » au-dessus de la tête) ;
##   - ouïe : chaque bruit (pas, coups, récolte, tirs) est diffusé par
##     Events.noise_emitted ; l'ennemi va voir d'où il vient.
## Déplacement : ligne droite si le chemin est dégagé, sinon chemin A* de la zone.
## Bloqué par une construction pendant une poursuite, il s'attaque au mur ou à la porte.
## Comportements spéciaux (champ « behavior » de data/enemies.json) :
##   runner (bond), brute (coups dévastateurs, démolit les murs), bloater (explose),
##   screamer (alerte les infectés alentour), wolf (meute, harcèlement, fuite),
##   bandit (esquive), gunner (tir à distance, recharge, garde ses distances).
## Multijoueur : l'IA tourne chez l'hôte et vise le joueur le plus proche. Chez les
## invités, l'ennemi est une « marionnette » (puppet) qui reproduit position,
## animations et effets reçus de l'hôte ; les coups qu'on lui porte sont transmis à l'hôte.

enum State { IDLE, WANDER, INVESTIGATE, CHASE, ATTACK, RECOVER, STAGGER, FLEE, REPOSITION, RELOAD, SCREAM, DEAD, KNOCKDOWN }

const THINK_INTERVAL := 0.2
const REPATH_INTERVAL := 0.8
const LOSE_TIME := 9.0
const SLEEP_DISTANCE := 70.0
const CORPSE_TIME := 9.0
const BAR_WIDTH := 0.9
## Jetons d'attaque : seuls quelques ennemis au corps à corps harcèlent une même cible à la
## fois (un colosse compte double) ; les autres l'encerclent en attendant leur tour. Ils
## restent menaçants, mais le joueur n'est pas frappé de tous les côtés en même temps.
const TOKEN_BUDGET := 3
## Actions d'attaque dont la zone est dessinée au sol pendant la préparation.
const TELEGRAPHED := ["claw", "slam", "bite", "swing", "shoot"]

var enemy_id := ""
var spawn_key := ""
## Numéro réseau (attribué par l'hôte) et rôle de marionnette chez les invités.
var net_id := 0
var puppet := false
var night_only := false
## Membre d'une horde en marche (EventDirector) : ne s'endort pas loin des joueurs.
var horde := false
var def: Dictionary = {}
var zone: Zone
var behavior := ""
var hp := 50.0
var max_hp := 50.0
var state := State.IDLE
## HumanoidModel ou WolfModel (même interface d'animation).
var model
var home := Vector3.ZERO
var is_zombie := true
var is_wolf := false

var _target: Node3D = null
var _attack_target: Node3D = null
var _awareness := 0.0
var _last_seen := Vector3.INF
var _last_seen_t := 0.0
var _can_see := false
var _direct := false
var _goal := Vector3.INF
var _path := PackedVector3Array()
var _path_i := 0
var _path_goal := Vector3.INF
var _repath := 0.0
var _think := 0.0
var _sep_push := Vector3.ZERO
var _sep_phase := 0
static var _spawned := 0
var _state_t := 0.0
var _state_dur := 0.0
var _attack_cd := 0.0
var _special_cd := 0.0
var _facing := Vector3.FORWARD
var _knock := Vector3.ZERO
var _progress_pos := Vector3.ZERO
var _progress_t := 0.0
var _stuck := false
var _bleed_t := 0.0
var _groan_t := 0.0
var _ammo := 0
var _strafe := 1.0
var _killer: Node = null
var _last_attacker: Node = null
var _net_pos := Vector3.INF
var _net_rot := 0.0
var _net_alerted := false
var _net_vel := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _shape: CollisionShape3D
var _indicator: Label3D
var _indicator_t := 0.0
var _bar_root: Node3D
var _bar_fill: MeshInstance3D
var _bar_mesh: QuadMesh
var _bar_t := 0.0
var _token_key := 0
var _token_ok := true
var _token_check := 0.0
var _token_cool := 0.0
var _face_target := false
var _last_push := Vector3.ZERO
var _last_knock := 0.0
var _corpse_push := Vector3.ZERO
var _death_yaw := INF
var _fell := false
var _tele: MeshInstance3D
var _tele_mat: ShaderMaterial
var _tele_t := 0.0
var _tele_dur := 1.0
var _tele_fade := 0.0
static var _tokens: Dictionary = {}        ## id de la cible -> ennemis qui l'attaquent
static var _token_denied: Dictionary = {}  ## id de la cible -> instant du dernier refus (ms)


func setup(id: String, key: String, owner_zone: Zone) -> void:
	enemy_id = id
	spawn_key = key
	zone = owner_zone
	def = Database.get_enemy(id)
	behavior = str(def.get("behavior", ""))
	max_hp = float(def.get("hp", 50))
	hp = max_hp
	is_wolf = str(def.get("model", "")) == "wolf"
	is_zombie = str(def.get("model", "")) == "zombie"
	var ranged: Dictionary = def.get("ranged", {})
	_ammo = int(ranged.get("mag", 0))
	_rng.randomize()
	name = "Enemy_" + id


func _ready() -> void:
	add_to_group("enemies")
	_sep_phase = _spawned % 2
	_spawned += 1
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 16
	home = global_position
	_progress_pos = global_position
	var s := float(def.get("scale", 1.0))
	_shape = CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = body_radius()
	# Capsule assez haute pour être touchée par les tirs (tirés à hauteur de poitrine),
	# même pour un loup.
	capsule.height = maxf(capsule.radius * 2.0 + 0.1, 1.75 * maxf(s, 0.95))
	_shape.shape = capsule
	_shape.position.y = capsule.height * 0.5
	add_child(_shape)
	model = _make_model()
	add_child(model)
	if not puppet:
		model.action_impact.connect(_on_action_impact)
		model.action_finished.connect(_on_action_finished)
		model.action_started.connect(func(action: String, duration: float) -> void:
			Net.sync.enemy_action(self, action, duration))
	# Chez tous les joueurs : zone d'attaque au sol, bruit d'un corps renversé, pas.
	model.action_started.connect(_on_model_action)
	model.footstep.connect(_on_footstep)
	model.action_impact.connect(_on_model_impact)
	_build_overlay(s)
	if not puppet:
		Events.noise_emitted.connect(_on_noise)
	_groan_t = _rng.randf_range(2.0, 12.0)
	var a := _rng.randf() * TAU
	_facing = Vector3(sin(a), 0, cos(a))
	model.rotation.y = atan2(-_facing.x, -_facing.z)
	_enter(State.IDLE)
	if not puppet:
		Net.sync.register_enemy(self)


func _make_model() -> Node3D:
	# Apparence tirée d'une graine commune à l'hôte et aux autres joueurs (type, point
	# d'apparition, position transmise) : chacun voit le même corps.
	var look := RandomNumberGenerator.new()
	look.seed = hash("%s|%s|%.2f|%.2f" % [enemy_id, spawn_key, position.x, position.z])
	return make_model(def, look)


## Modèle d'un ennemi d'après sa définition (apparence, carrure, équipement).
static func make_model(d: Dictionary, rng: RandomNumberGenerator) -> Node3D:
	var s := float(d.get("scale", 1.0))
	var kind := str(d.get("model", ""))
	var beh := str(d.get("behavior", ""))
	if kind == "wolf":
		var w := WolfModel.new()
		w.fur_color = Color(str(d.get("fur", "4a4740")))
		w.scale = Vector3.ONE * s
		return w
	var h := HumanoidModel.new()
	h.style = HumanoidModel.Style.ZOMBIE if kind == "zombie" else HumanoidModel.Style.HUMAN
	h.skin_color = Color(str(d.get("skin", "c09a7a")))
	h.shirt_color = Color(str(d.get("shirt", "4d5243")))
	h.pants_color = Color(str(d.get("pants", "3a4a5e")))
	# Corps réaliste choisi selon le rôle ; les couleurs du type d'ennemi reteignent en
	# partie ses vêtements (silhouette et teinte reconnaissables, corps variés).
	var role := beh if beh in ["runner", "brute", "bloater", "screamer", "gunner", "bandit"] else "walker"
	if d.get("helmet", false):
		role = "soldier"
	h.body_id = CharacterBodies.pick(role, rng.randi_range(0, 99))
	if kind == "zombie":
		h.hunch = 16.0 if beh != "screamer" else 6.0
		h.limp = rng.randf_range(0.0, 0.7) if beh == "" else 0.0
		h.bulk = 1.3 if beh == "brute" else (1.45 if beh == "bloater" else 1.0)
		h.cloth_tint = Vector2(1.0, 1.0) if role == "soldier" else Vector2(0.45, 0.35)
		h.grime = rng.randf_range(0.6, 0.9)
		h.blood = rng.randf_range(0.35, 0.8)
	else:
		h.cloth_tint = Vector2(0.75, 0.6)
		h.grime = rng.randf_range(0.4, 0.6)
		h.blood = rng.randf_range(0.0, 0.25)
		h.masked = beh == "bandit" or rng.randf() < 0.5
		h.mask_color = Color("5a2a24") if rng.randf() < 0.5 else Color("2a2a2c")
		h.set_held_item(str(d.get("weapon", "")))
	# Avant l'entrée dans l'arbre : le modèle est construit une seule fois, équipement compris.
	if d.get("helmet", false):
		h.set_equipment("military_helmet", "military_vest", "", "")
	h.scale = Vector3.ONE * s
	return h


static var _models_ready := false


## Construit d'avance le maillage de chaque type d'ennemi (une fois par session, pendant
## le chargement de la première zone) : une apparition en cours de partie ne fige plus l'image.
static func prebuild_models() -> void:
	if _models_ready:
		return
	_models_ready = true
	var rng := RandomNumberGenerator.new()
	for id in Database.enemies:
		var m := make_model(Database.get_enemy(id), rng)
		m.call("build")
		m.free()


# --- Interface utilisée par le joueur et le monde ----------------------------------------

func is_alive() -> bool:
	return state != State.DEAD


func is_alerted() -> bool:
	if puppet:
		return _net_alerted and state != State.DEAD
	return state in [State.CHASE, State.ATTACK, State.RECOVER, State.STAGGER, State.REPOSITION, State.RELOAD, State.SCREAM, State.KNOCKDOWN]


## Direction du regard (celle du modèle, valable aussi pour une marionnette).
func facing_dir() -> Vector3:
	return Vector3(-sin(model.rotation.y), 0.0, -cos(model.rotation.y))


func body_radius() -> float:
	return (0.42 if is_wolf else 0.36) * float(def.get("scale", 1.0))


func display_name() -> String:
	return str(def.get("name", enemy_id))


## Les ennemis tués sont mémorisés au moment de leur mort ; rien d'autre à conserver.
func store_state(_zone_state: Dictionary) -> void:
	pass


## Alerte déclenchée par un congénère (cri du hurleur, meute de loups, pillards).
func alert_from_ally(target: Node3D) -> void:
	if puppet or state == State.DEAD or is_alerted() or target == null:
		return
	_alert(target, false)


# --- Boucle principale -------------------------------------------------------------------

func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		_process_corpse(delta)
		return
	if puppet:
		_puppet_process(delta)
		return
	var player = _choose_target()
	if player == null or (not is_alerted() and not horde and global_position.distance_to(player.global_position) > SLEEP_DISTANCE):
		model.move_velocity = Vector3.ZERO
		return
	_attack_cd -= delta
	_special_cd -= delta
	_state_t += delta
	_update_bleed(delta)
	_think -= delta
	if _think <= 0.0:
		_think = THINK_INTERVAL + _rng.randf() * 0.05
		_perceive(player)
	var desired := _update_state(delta, player)
	desired += _separation()
	var horiz := Vector3(velocity.x, 0, velocity.z)
	var accel := 14.0 if desired.length() > horiz.length() else 18.0
	horiz = horiz.move_toward(desired, accel * delta * maxf(desired.length(), 2.5))
	velocity = horiz + _knock
	_knock = _knock.move_toward(Vector3.ZERO, 16.0 * delta)
	move_and_slide()
	global_position.y = 0.0
	if _face_target and player:
		# Il tourne autour de sa cible sans la quitter des yeux.
		var look: Vector3 = player.global_position - global_position
		look.y = 0.0
		if look.length() > 0.1:
			_facing = MathUtil.turn_towards(_facing, look.normalized(), 1.0 - exp(-8.0 * delta))
	elif desired.length() > 0.2 and state != State.ATTACK and state != State.KNOCKDOWN:
		_facing = MathUtil.turn_towards(_facing, desired.normalized(), 1.0 - exp(-8.0 * delta))
	_face_target = false
	model.rotation.y = lerp_angle(model.rotation.y, atan2(-_facing.x, -_facing.z), 1.0 - exp(-14.0 * delta))
	model.move_velocity = Vector3(velocity.x, 0, velocity.z)
	model.sprinting = horiz.length() > _walk_speed() * 1.8
	if is_wolf:
		(model as WolfModel).aggressive = is_alerted()
	_update_progress(delta)
	_update_overlay(delta)
	_ambient_sound(delta)


## Joueur visé (local ou distant) : la cible actuelle tant qu'elle reste valable,
## sinon le joueur vivant le plus proche.
func _choose_target() -> Node3D:
	var players: Array = Game.world.players() if Game.world is GameWorld else []
	if players.is_empty():
		return null
	if is_instance_valid(_target) and players.has(_target):
		return _target
	var best: Node3D = null
	var best_d := INF
	for p in players:
		var d := _flat_dist(p.global_position)
		if d < best_d:
			best = p
			best_d = d
	if is_alerted() and best and best_d < 25.0:
		_target = best
		_last_seen = best.global_position
	return best


func _local_player() -> Player:
	if Game.world and is_instance_valid(Game.world.player) and not Game.world.player.is_dead():
		return Game.world.player
	return null


static func _is_player(n: Variant) -> bool:
	return n is Node and is_instance_valid(n) and (n as Node).is_in_group("players")


func _walk_speed() -> float:
	return float(def.get("walk_speed", 1.2))


func _run_speed() -> float:
	var s := float(def.get("run_speed", 3.0))
	if is_zombie and Game.is_night():
		s *= 1.12
	return s


# --- Perception ----------------------------------------------------------------------------

func _perceive(player) -> void:
	_can_see = false
	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var sight: float = float(def.get("sight", 12.0)) * player.visibility_factor()
	if is_alerted():
		sight = maxf(sight * 1.6, 10.0)
	var half_fov := deg_to_rad(float(def.get("fov", 120.0))) * 0.5
	var in_cone := dist < 2.0 or is_alerted() or _facing.angle_to(to.normalized()) <= half_fov
	if dist <= sight and in_cone and _line_of_sight(player.global_position):
		_can_see = true
		_last_seen = player.global_position
		_last_seen_t = 0.0
		if not is_alerted():
			var rate := 0.7 + (1.0 - dist / sight) * 3.2
			if dist < 3.0:
				rate = 12.0
			_awareness += rate * THINK_INTERVAL
			if _awareness >= 1.0:
				_alert(player, true)
			elif _awareness > 0.3 and state in [State.IDLE, State.WANDER]:
				_show_indicator("?", UITheme.WARN)
				_investigate(player.global_position, false)
	else:
		if not is_alerted():
			_awareness = maxf(0.0, _awareness - 0.2 * THINK_INTERVAL)
	_direct = dist < 16.0 and _clear_line(global_position, player.global_position)


func _line_of_sight(target_pos: Vector3) -> bool:
	var eye := global_position + Vector3.UP * (0.6 if is_wolf else 1.5)
	var q := PhysicsRayQueryParameters3D.create(eye, target_pos + Vector3.UP * 1.2, 1 | 16)
	q.exclude = [get_rid()]
	return get_world_3d().direct_space_state.intersect_ray(q).is_empty()


## Passage dégagé en ligne droite (trois rayons à hauteur de genou, largeur du corps).
func _clear_line(from: Vector3, to: Vector3) -> bool:
	var dir := to - from
	dir.y = 0.0
	if dir.length() < 0.5:
		return true
	var side := dir.normalized().cross(Vector3.UP) * body_radius() * 0.9
	var space := get_world_3d().direct_space_state
	for off in [Vector3.ZERO, side, -side]:
		var q := PhysicsRayQueryParameters3D.create(from + off + Vector3.UP * 0.45, to + off + Vector3.UP * 0.45, 1 | 16)
		q.exclude = [get_rid()]
		if not space.intersect_ray(q).is_empty():
			return false
	return true


func _on_noise(pos: Vector3, radius: float, source: Node) -> void:
	if state == State.DEAD or source == self or not is_inside_tree():
		return
	var d := global_position.distance_to(pos)
	var hearing := radius * float(def.get("hearing", 1.0))
	if d > hearing:
		return
	if is_alerted():
		if _is_player(source) and not _can_see:
			_last_seen = pos
			_last_seen_t = minf(_last_seen_t, LOSE_TIME * 0.5)
		return
	if _is_player(source) and d < hearing * 0.35:
		_alert(source, true)
	else:
		_show_indicator("?", UITheme.WARN)
		_investigate(pos, true)


func _alert(target: Node3D, spread: bool) -> void:
	var was := is_alerted()
	_target = target
	_awareness = 1.0
	_last_seen = target.global_position
	_last_seen_t = 0.0
	if was:
		return
	_show_indicator("!", Color("e05a3a"))
	_sound("alert", 0.0)
	if behavior == "screamer" and _special_cd <= 0.0:
		_enter(State.SCREAM)
		return
	if behavior == "wolf" and _special_cd <= 0.0 and spread:
		_special_cd = 6.0
		_enter(State.SCREAM)
		return
	_enter(State.CHASE)
	if spread and (is_wolf or not is_zombie):
		# La meute / la bande réagit ensemble.
		for e in zone.get_enemies():
			if e != self and e.is_wolf == is_wolf and e.is_zombie == is_zombie and e.global_position.distance_to(global_position) < 22.0:
				e.alert_from_ally(target)


func _investigate(pos: Vector3, from_noise: bool) -> void:
	if is_alerted():
		return
	_goal = pos
	_enter(State.INVESTIGATE)
	_state_dur = 12.0 if from_noise else 8.0


# --- Machine à états -----------------------------------------------------------------

func _enter(s: State) -> void:
	state = s
	_state_t = 0.0
	match s:
		State.IDLE:
			_state_dur = _rng.randf_range(2.0, 6.0)
			_goal = Vector3.INF
		State.WANDER:
			_goal = _pick_wander_point()
			_state_dur = 15.0
		State.RECOVER:
			_state_dur = _rng.randf_range(0.25, 0.5) if behavior != "brute" else 0.9
		State.STAGGER:
			_state_dur = 0.45
			model.play_action("stagger", 0.55)
			_hide_telegraph()
		State.KNOCKDOWN:
			# Au sol puis relevé : sans défense pendant ce temps (dégâts accrus).
			_state_dur = 1.5 if is_wolf else 1.9
			model.play_action("knockdown", _state_dur)
			_hide_telegraph()
			_release_token()
		State.FLEE:
			_state_dur = _rng.randf_range(5.0, 7.0)
		State.REPOSITION:
			_state_dur = _rng.randf_range(1.0, 1.8)
			_strafe = 1.0 if _rng.randf() < 0.5 else -1.0
		State.RELOAD:
			var ranged: Dictionary = def.get("ranged", {})
			_state_dur = float(ranged.get("reload", 2.4))
			model.play_action("reload", _state_dur)
			_play("reload", -4.0)
			_show_indicator("…", Color("c8c0b0"))
		State.SCREAM:
			_state_dur = 1.5
			model.play_action("howl" if is_wolf else "scream", _state_dur)


func _update_state(delta: float, player) -> Vector3:
	match state:
		State.IDLE:
			if _state_t > _state_dur:
				_enter(State.WANDER)
			return Vector3.ZERO
		State.WANDER:
			if _goal == Vector3.INF or _flat_dist(_goal) < 0.8 or _state_t > _state_dur:
				_enter(State.IDLE)
				return Vector3.ZERO
			return _move_to(_goal, _walk_speed() * (0.8 if is_zombie else 1.0), delta, false)
		State.INVESTIGATE:
			if _flat_dist(_goal) < 1.2 or _state_t > _state_dur:
				_enter(State.IDLE)
				_state_dur = 3.0
				return Vector3.ZERO
			return _move_to(_goal, _walk_speed() * 1.35, delta, false)
		State.CHASE:
			return _chase(delta, player)
		State.ATTACK:
			return _attack_motion(player)
		State.RECOVER, State.STAGGER, State.KNOCKDOWN:
			if _state_t > _state_dur:
				_enter(State.CHASE)
			return Vector3.ZERO
		State.FLEE:
			if _state_t > _state_dur:
				_target = null
				_awareness = 0.0
				home = global_position
				_enter(State.IDLE)
				return Vector3.ZERO
			var away: Vector3 = global_position - (player.global_position if player else _last_seen)
			away.y = 0.0
			if away.length() < 0.01:
				away = -_facing
			return _move_to(global_position + away.normalized() * 6.0, _run_speed(), delta, false)
		State.REPOSITION:
			if _state_t > _state_dur or player == null:
				_enter(State.CHASE)
				return Vector3.ZERO
			var to: Vector3 = player.global_position - global_position
			to.y = 0.0
			var dir := to.normalized()
			var side := dir.cross(Vector3.UP) * _strafe
			_facing = MathUtil.turn_towards(_facing, dir, 0.2)
			var back := -dir * (0.9 if to.length() < 4.5 else 0.0)
			return (side + back).normalized() * _run_speed() * (0.55 if is_wolf else 0.45)
		State.RELOAD:
			if _state_t > _state_dur:
				var ranged: Dictionary = def.get("ranged", {})
				_ammo = int(ranged.get("mag", 6))
				_enter(State.CHASE)
				return Vector3.ZERO
			if player:
				var away: Vector3 = global_position - player.global_position
				away.y = 0.0
				if away.length() < 6.0:
					return away.normalized() * _walk_speed()
			return Vector3.ZERO
		State.SCREAM:
			if _state_t > _state_dur:
				_enter(State.CHASE)
			return Vector3.ZERO
	return Vector3.ZERO


func _chase(delta: float, player) -> Vector3:
	if player == null or not is_instance_valid(_target):
		_give_up()
		return Vector3.ZERO
	if not _can_see:
		_last_seen_t += delta
		if _last_seen_t > LOSE_TIME:
			_give_up()
			return Vector3.ZERO
	var to: Vector3 = player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if behavior == "gunner":
		return _chase_gunner(delta, player, dist)
	var reach: float = float(def.get("attack_range", 1.4)) + player.body_radius()
	_token_cool -= delta
	_token_check -= delta
	if _token_check <= 0.0:
		_token_check = 0.25
		_token_ok = _token_cool <= 0.0 and _request_token(player)
	# Sans jeton il attend son tour, sauf si le joueur vient au contact.
	if _can_see and dist <= reach and _attack_cd <= 0.0 and (_token_ok or dist <= reach * 0.8):
		_begin_attack(player)
		return Vector3.ZERO
	# Esquive des pillards quand le joueur frappe à proximité.
	if behavior == "bandit" and dist < 2.8 and _special_cd <= 0.0 and player.is_attacking() and _rng.randf() < 0.45:
		_special_cd = 2.6
		var side := to.normalized().cross(Vector3.UP) * (1.0 if _rng.randf() < 0.5 else -1.0)
		_knock = (side - to.normalized() * 0.6).normalized() * 7.5
		model.play_action("dodge", 0.35)
		_play("dodge", -6.0)
		return Vector3.ZERO
	# Une construction le sépare de sa cible (mur, porte fermée...) : il la démolit.
	if _attack_cd <= 0.0 and (not _can_see or _stuck or _path_blocked_by_structure()):
		var s := _structure_towards(player.global_position)
		if s == null and _stuck:
			s = _blocking_structure(player.global_position)
		if s:
			# Il sait que sa proie est derrière : il ne l'oublie pas.
			_last_seen_t = 0.0
			_begin_attack(s)
			return Vector3.ZERO
	if not _token_ok and _can_see and dist < _ring_radius() + 4.0:
		return _encircle(player, to, dist)
	if dist <= reach * 0.85 and _can_see:
		_facing = MathUtil.turn_towards(_facing, to.normalized(), 0.3)
		return Vector3.ZERO
	var goal: Vector3 = player.global_position if _can_see else _last_seen
	if not _can_see and _flat_dist(_last_seen) < 1.0:
		# Arrivé là où le joueur a disparu : il cherche autour.
		return Vector3.ZERO
	return _move_to(goal, _run_speed(), delta, _direct and _can_see)


func _chase_gunner(delta: float, player, dist: float) -> Vector3:
	var ranged: Dictionary = def.get("ranged", {})
	var preferred := float(ranged.get("preferred", 9.0))
	var max_range := float(def.get("attack_range", 15.0))
	var to: Vector3 = (player.global_position - global_position).normalized()
	if _can_see and dist <= max_range:
		_facing = MathUtil.turn_towards(_facing, to, 0.35)
		if _ammo <= 0:
			_enter(State.RELOAD)
			return Vector3.ZERO
		if _attack_cd <= 0.0:
			_begin_attack(player)
			return Vector3.ZERO
		if dist < 2.2 and _special_cd <= 0.0:
			# Trop près : il recule vivement avant de tirer.
			_special_cd = 3.0
			_knock = -to * 6.5
			model.play_action("dodge", 0.35)
			return Vector3.ZERO
		if dist < preferred - 2.5:
			return (-to + to.cross(Vector3.UP) * _strafe * 0.5).normalized() * _walk_speed() * 1.4
		if fmod(_state_t, 2.4) < delta:
			_strafe = -_strafe
		return to.cross(Vector3.UP) * _strafe * _walk_speed()
	var goal: Vector3 = player.global_position if _can_see else _last_seen
	return _move_to(goal, _run_speed() * 0.85, delta, _direct and _can_see)


# --- Attaques à tour de rôle et encerclement ---------------------------------------------

func _token_weight() -> int:
	return 2 if behavior == "brute" else 1


## Demande le droit d'attaquer `target` (voir TOKEN_BUDGET). Les détenteurs qui ne s'en
## occupent plus (mort, fuite, cible changée, trop loin) libèrent leur place.
func _request_token(target: Node3D) -> bool:
	var key := target.get_instance_id()
	var holders: Array = _tokens.get(key, [])
	var kept: Array = []
	var used := 0
	for e in holders:
		if e == self or not is_instance_valid(e) or e._target != target:
			continue
		if e.state in [State.DEAD, State.FLEE, State.IDLE, State.WANDER, State.INVESTIGATE] or e._flat_dist(target.global_position) > 8.0:
			continue
		kept.append(e)
		used += e._token_weight()
	var granted := holders.has(self) or kept.is_empty() or used + _token_weight() <= TOKEN_BUDGET
	if granted:
		kept.append(self)
		_token_key = key
	else:
		_token_denied[key] = Time.get_ticks_msec()
	_tokens[key] = kept
	return granted


func _release_token() -> void:
	if _token_key != 0:
		var holders: Array = _tokens.get(_token_key, [])
		holders.erase(self)
	_token_ok = false
	_token_check = 0.0


## Distance à laquelle il attend son tour autour de sa cible.
func _ring_radius() -> float:
	if is_wolf:
		return 3.6
	if behavior == "bandit":
		return 3.2
	return float(def.get("attack_range", 1.4)) + 0.35 + (1.4 if behavior == "brute" else 0.9)


## En attendant son tour : il tourne autour de sa cible à bonne distance, face à elle.
## Les loups cherchent à passer dans le dos du joueur, les pillards se décalent sans
## cesse, les infectés piétinent au plus près sans reculer.
func _encircle(player, to: Vector3, dist: float) -> Vector3:
	var away := -to / maxf(dist, 0.01)
	var ang := atan2(away.x, away.z)
	var turn := _strafe * 0.25
	if is_wolf:
		var back := away
		if "model" in player and player.model:
			back = (player.model as Node3D).global_transform.basis.z
			back.y = 0.0
		var goal := atan2(back.x, back.z) + 0.9 * _strafe
		turn = clampf(wrapf(goal - ang, -PI, PI), -1.0, 1.0) * 1.8
	elif behavior == "bandit":
		if _rng.randf() < get_physics_process_delta_time() * 0.3:
			_strafe = -_strafe
		turn = _strafe * 0.8
	var a := ang + turn * 0.5
	var point: Vector3 = player.global_position + Vector3(sin(a), 0.0, cos(a)) * _ring_radius()
	var v := point - global_position
	v.y = 0.0
	if not is_wolf and behavior != "bandit":
		var out := v.dot(away)
		if out > 0.0:
			v -= away * out
	_face_target = true
	if v.length() < 0.15:
		return Vector3.ZERO
	var speed := _run_speed() * 0.55 if is_wolf else _walk_speed() * (1.3 if behavior == "bandit" else 0.9)
	return v.normalized() * minf(speed, v.length() * 2.5)


func _give_up() -> void:
	_target = null
	_awareness = 0.25
	if _last_seen != Vector3.INF:
		_goal = _last_seen
		state = State.INVESTIGATE
		_state_t = 0.0
		_state_dur = 8.0
	else:
		_enter(State.IDLE)


# --- Déplacement -----------------------------------------------------------------------

func _move_to(goal: Vector3, speed: float, delta: float, direct: bool) -> Vector3:
	var to := goal - global_position
	to.y = 0.0
	if to.length() < 0.2:
		return Vector3.ZERO
	if direct:
		_path.clear()
		return to.normalized() * speed
	_repath -= delta
	if _path.is_empty() or _repath <= 0.0 or _path_goal.distance_to(goal) > 1.5:
		_path = zone.find_path(global_position, goal)
		_path_i = 1 if _path.size() > 1 else 0
		_path_goal = goal
		_repath = REPATH_INTERVAL + _rng.randf() * 0.3
	while _path_i < _path.size() and _flat_dist(_path[_path_i]) < 0.55:
		_path_i += 1
	if _path_i >= _path.size():
		if _path.size() > 0 and _flat_dist(goal) > 1.5:
			# Fin d'un chemin partiel : on tente la ligne droite.
			return to.normalized() * speed
		return to.normalized() * speed if to.length() > 0.5 else Vector3.ZERO
	var wp := _path[_path_i] - global_position
	wp.y = 0.0
	return wp.normalized() * speed


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - global_position.x, p.z - global_position.z).length()


func _pick_wander_point() -> Vector3:
	var center := home
	if global_position.distance_to(home) > 20.0:
		return home
	for i in 8:
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(3.0, 9.0)
		var p := center + Vector3(cos(a) * r, 0, sin(a) * r)
		if zone.is_walkable(p) and not (zone.build_area.has_area() and zone.build_area.grow(1.0).has_point(Vector2(p.x, p.z))):
			return p
	return Vector3.INF


## Évite que les ennemis s'empilent. Recalculé un pas sur deux (en alternance d'un
## ennemi à l'autre) à partir des positions relevées une fois par pas pour la zone.
func _separation() -> Vector3:
	if (Engine.get_physics_frames() + _sep_phase) % 2 != 0:
		return _sep_push
	zone.refresh_crowd()
	var push := Vector3.ZERO
	var me := global_position
	var r := body_radius() + 0.25
	var positions := zone.crowd_positions
	var radii := zone.crowd_radii
	for i in positions.size():
		var dx := me.x - positions[i].x
		var dz := me.z - positions[i].z
		var min_d := r + radii[i]
		var l2 := dx * dx + dz * dz
		# Lui-même est dans la liste, à distance nulle.
		if l2 < min_d * min_d and l2 > 0.000001:
			var l := sqrt(l2)
			var k := (min_d - l) * 4.0 / l
			push.x += dx * k
			push.z += dz * k
	_sep_push = push
	return push


func _update_progress(delta: float) -> void:
	_progress_t += delta
	if _progress_t < 1.2:
		return
	var moved := _flat_dist(_progress_pos)
	_stuck = state == State.CHASE and moved < 0.35 and _target != null and _flat_dist(_target.global_position) > 2.2
	_progress_pos = global_position
	_progress_t = 0.0


func _path_blocked_by_structure() -> bool:
	return _path.size() > 0 and _path_i >= _path.size() - 1 and _target != null and _flat_dist(_target.global_position) > 3.0


## Construction touchée par un rayon tiré vers la cible, si elle est à portée de coup.
func _structure_towards(target_pos: Vector3) -> Structure:
	var from := global_position + Vector3.UP * 0.8
	var q := PhysicsRayQueryParameters3D.create(from, target_pos + Vector3.UP * 0.8, 16)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty() or from.distance_to(hit["position"]) > body_radius() + 1.6:
		return null
	return _structure_of(hit["collider"])


## Construction (mur, porte, meuble) entre l'ennemi et sa cible, à portée de coup.
func _blocking_structure(target_pos: Vector3) -> Structure:
	var best: Structure = null
	var best_d := 2.4 + body_radius()
	var to_target := target_pos - global_position
	to_target.y = 0.0
	for s in zone.structures_root.get_children():
		if not (s is Structure) or s.is_queued_for_deletion() or s.kind() == "floor":
			continue
		var d := _flat_dist(s.global_position)
		if d > best_d:
			continue
		var to_s: Vector3 = s.global_position - global_position
		to_s.y = 0.0
		if to_target.length() > 0.5 and to_s.length() > 0.5 and to_target.normalized().dot(to_s.normalized()) < -0.2:
			continue
		best = s
		best_d = d
	return best


# --- Attaques ------------------------------------------------------------------------

func _attack_anim() -> String:
	if is_wolf:
		return "bite"
	match behavior:
		"brute", "bloater":
			return "slam"
		"gunner":
			return "shoot"
		"bandit":
			return "swing"
	return "claw"


func _begin_attack(target: Node3D) -> void:
	_attack_target = target
	_enter(State.ATTACK)
	var anim := _attack_anim()
	var windup := float(def.get("windup", 0.5))
	var frac := float(model.impact_fraction(anim))
	if anim == "shoot":
		_show_indicator("»", Color("e05a3a"))
		_state_dur = windup + 0.2
		# « shoot » n'a pas d'instant d'impact : le tir part à la fin de la visée.
		model.play_action("shoot", windup + 0.2)
	else:
		model.play_action(anim, windup / maxf(frac, 0.1))
		_state_dur = windup / maxf(frac, 0.1) + 0.2
	if behavior == "bloater":
		model.flash(0.6)
		Net.sync.enemy_fx(self, "flash")
	_sound("attack", -3.0)
	if not is_zombie and not is_wolf and anim != "shoot":
		_play("swing", -6.0)


func _attack_motion(player) -> Vector3:
	var t := _attack_target
	if not is_instance_valid(t):
		_enter(State.RECOVER)
		return Vector3.ZERO
	var to := t.global_position - global_position
	to.y = 0.0
	var windup := float(def.get("windup", 0.5))
	# Il s'oriente vers sa cible pendant la préparation, puis le coup part tout droit :
	# un pas de côté ou une esquive au bon moment permet de l'éviter.
	if _state_t < windup * 0.65 and to.length() > 0.05:
		_facing = MathUtil.turn_towards(_facing, to.normalized(), 0.25)
	if behavior == "gunner":
		if _state_t >= windup and _attack_target != null:
			_fire(player)
			_attack_target = null
		if _state_t > _state_dur:
			_attack_cd = float(def.get("attack_cooldown", 1.0)) * _rng.randf_range(0.8, 1.4)
			_enter(State.CHASE)
		return Vector3.ZERO
	if (behavior == "runner" or is_wolf) and _state_t > windup * 0.5 and _state_t < windup and to.length() > 1.0:
		return _facing * _run_speed() * 0.9
	if _state_t > _state_dur + 0.5:
		_end_attack()
	return Vector3.ZERO


func _on_action_impact(action: String) -> void:
	if state != State.ATTACK and state != State.SCREAM:
		return
	if state == State.SCREAM:
		_do_scream()
		return
	if action == "shoot":
		return
	if behavior == "bloater":
		_explode_now()
		return
	_resolve_melee()


func _on_action_finished(action: String) -> void:
	if state == State.ATTACK and action != "shoot" and behavior != "gunner":
		_end_attack()


func _end_attack() -> void:
	_attack_cd = float(def.get("attack_cooldown", 1.2)) * _rng.randf_range(0.85, 1.2)
	_attack_target = null
	# D'autres attendent leur tour : il cède sa place un moment.
	if _token_key != 0 and Time.get_ticks_msec() - int(_token_denied.get(_token_key, -100000)) < 800:
		_release_token()
		_token_cool = 1.2
	if is_wolf and _rng.randf() < 0.6:
		_enter(State.REPOSITION)
	else:
		_enter(State.RECOVER)


func _resolve_melee() -> void:
	var t := _attack_target
	if not is_instance_valid(t):
		return
	var dmg := float(def.get("damage", 10)) * _rng.randf_range(0.9, 1.1)
	if t is Structure:
		var mult := 3.0 if behavior == "brute" else (0.6 if is_wolf else 1.0)
		(t as Structure).take_damage(dmg * mult, self)
		Events.camera_shake.emit(0.08)
		return
	if not _is_player(t):
		return
	var p = t
	# Un joueur qui esquive au dernier moment est jugé là où il a commencé son esquive :
	# si le coup l'aurait touché, il « passe à travers » (esquive parfaite).
	var where: Vector3 = p.dodge_origin() if p.has_method("evading") and p.evading() else p.global_position
	var to: Vector3 = where - global_position
	to.y = 0.0
	var reach: float = float(def.get("attack_range", 1.4)) + p.body_radius() + 0.3
	# Le colosse frappe le sol : toute la zone autour de lui (cercle dessiné au sol).
	var in_front := behavior == "brute" or to.length() < 0.5 or _facing.angle_to(to.normalized()) < deg_to_rad(65.0)
	if to.length() > reach or not in_front:
		_play("swing", -10.0)
		return
	p.take_damage(dmg, global_position, {
		"bleed_chance": float(def.get("bleed_chance", 0.0)),
		"infection_chance": float(def.get("infection_chance", 0.0)),
		"knockback": float(def.get("knockback", 3.0)),
		"killer": display_name(),
		"src": net_id,
	})
	_sound("hit", -2.0)


func _fire(player) -> void:
	if player == null:
		return
	_ammo -= 1
	var ranged: Dictionary = def.get("ranged", {})
	var muzzle := global_position + Vector3.UP * 1.35 + _facing * 0.6
	var target: Vector3 = player.global_position + Vector3.UP * 1.1
	var spread := float(ranged.get("spread", 6.0))
	if player.velocity.length() > 3.0:
		spread *= 1.6
	elif player.velocity.length() < 0.3:
		spread *= 0.7
	var dir := (target - muzzle)
	dir.y = 0.0
	dir = dir.normalized().rotated(Vector3.UP, deg_to_rad(_rng.randf_range(-spread, spread) * 0.5))
	var end := muzzle + dir * (float(def.get("attack_range", 15.0)) + 4.0)
	var q := PhysicsRayQueryParameters3D.create(muzzle, end, 1 | 2 | 16)
	q.exclude = [get_rid()]
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if not hit.is_empty():
		end = hit["position"]
		var col: Object = hit["collider"]
		if _is_player(col):
			col.take_damage(float(def.get("damage", 10)) * _rng.randf_range(0.85, 1.15), global_position, {
				"bleed_chance": float(def.get("bleed_chance", 0.0)), "knockback": 1.5, "killer": display_name()})
		elif _structure_of(col):
			_structure_of(col).take_damage(float(def.get("damage", 10)) * 0.5, self)
		else:
			Effects.burst(zone.effects_root, end, "dust", 4, (muzzle - end).normalized())
	Effects.tracer(zone.effects_root, muzzle, end)
	Effects.muzzle_flash(zone.effects_root, muzzle)
	Audio.play_3d("gunshot_pistol", muzzle, 1.0, 0.06)
	Net.sync.fx_shot(muzzle, PackedVector3Array([end]), "gunshot_pistol")
	Events.noise_emitted.emit(global_position, 28.0, self)


func _structure_of(o: Object) -> Structure:
	var n := o as Node
	while n:
		if n is Structure:
			return n
		n = n.get_parent()
	return null


func _do_scream() -> void:
	_scream_fx()
	Net.sync.enemy_fx(self, "scream")
	if is_wolf:
		for e in zone.get_enemies():
			if e != self and e.is_wolf and e.global_position.distance_to(global_position) < 30.0:
				e.alert_from_ally(_target)
		return
	_special_cd = 25.0
	var radius := float(def.get("scream_radius", 40.0))
	for e in zone.get_enemies():
		if e != self and e.is_zombie and e.global_position.distance_to(global_position) < radius:
			e.alert_from_ally(_target)


func _scream_fx() -> void:
	if is_wolf:
		Audio.play_3d("wolf_howl", global_position, 2.0, 0.05)
		return
	Audio.play_3d("screamer_scream", global_position, 4.0, 0.03)
	Events.camera_shake.emit(0.25)
	Events.notify.emit("Un hurleur a donné l'alerte !", "bad")


# --- Dégâts, mort ---------------------------------------------------------------------

## Coup reçu (arme du joueur, explosion...). info : knockback, stagger, bleed, crit, class.
func take_hit(dmg: float, from: Vector3, info: Dictionary, attacker: Node = null) -> void:
	if state == State.DEAD:
		return
	var cls := str(info.get("class", "blunt"))
	var stop := float(info.get("hitstop", 0.0))
	_last_push = global_position - from
	_last_push.y = 0.0
	_last_push = _last_push.normalized() if _last_push.length() > 0.01 else -_facing
	_last_knock = float(info.get("knockback", 2.0))
	if puppet:
		# Invité : retour visuel immédiat, l'hôte applique les dégâts.
		var shown := dmg * (1.0 - float(def.get("armor", 0.0)))
		_hit_fx(shown, bool(info.get("crit", false)), from, cls, stop)
		hp = maxf(hp - shown, 1.0)
		_bar_t = 5.0
		_update_bar()
		Net.sync.send_enemy_hit(self, dmg, from, info)
		return
	dmg *= 1.0 - float(def.get("armor", 0.0))
	if state == State.KNOCKDOWN:
		dmg *= 1.3
	hp -= dmg
	_bar_t = 5.0
	_update_bar()
	var crit: bool = info.get("crit", false)
	var by_peer := int(info.get("by_peer", 0))
	if by_peer == 0:
		_hit_fx(dmg, crit, from, cls, stop)
	else:
		# Coup d'un invité : il l'a déjà vu chez lui.
		model.hit_reaction(clampf(dmg / max_hp * 3.0, 0.4, 1.3), _last_push)
		model.hitstop(stop)
	Net.sync.enemy_fx(self, "hit", [dmg, crit, from, by_peer, cls, stop])
	if _is_player(attacker):
		_last_attacker = attacker
	var push := _last_push
	var poise := int(def.get("poise", 0))
	_knock = push * float(info.get("knockback", 2.0)) * 1.6 / (1.0 + poise)
	if _rng.randf() < float(info.get("bleed", 0.0)):
		_bleed_t = 5.0
	if hp <= 0.0:
		_die(attacker)
		return
	_sound("hurt", -2.0)
	if attacker is Node3D and (_is_player(attacker) or attacker is Enemy):
		var source: Node3D = attacker if _is_player(attacker) else _choose_target()
		if source:
			if not is_alerted():
				_alert(source, true)
			else:
				_last_seen = source.global_position
				_last_seen_t = 0.0
	if behavior == "wolf" and hp < max_hp * float(def.get("flee_health", 0.25)):
		model.stop_action()
		_enter(State.FLEE)
		return
	# Mise à terre (coup final contondant, chevrotine à bout portant...) : pas le colosse.
	if bool(info.get("knockdown", false)) and poise < 3 and state != State.FLEE and state != State.KNOCKDOWN:
		_enter(State.KNOCKDOWN)
		return
	# Un coup porté pendant sa préparation l'interrompt (lance, coup final).
	var interrupted := bool(info.get("interrupt", false)) and state == State.ATTACK and _state_t < float(def.get("windup", 0.5))
	if (int(info.get("stagger", 1)) > poise or crit or interrupted) and state != State.KNOCKDOWN:
		if state == State.ATTACK:
			model.stop_action()
		if state != State.FLEE:
			_enter(State.STAGGER)


## Esquive parfaite d'un joueur : l'attaquant, emporté par son élan, reste à découvert.
func expose() -> void:
	if puppet or state in [State.DEAD, State.KNOCKDOWN, State.FLEE]:
		return
	if state == State.ATTACK:
		model.stop_action()
	_enter(State.STAGGER)
	_state_dur = 1.1


func _update_bleed(delta: float) -> void:
	if _bleed_t <= 0.0:
		return
	_bleed_t -= delta
	hp -= 2.5 * delta
	if fmod(_bleed_t, 0.6) < delta:
		Effects.burst(zone.effects_root, global_position + Vector3.UP * 0.9, "green_blood" if is_zombie else "blood", 2)
	_update_bar()
	if hp <= 0.0:
		_die(_last_attacker if is_instance_valid(_last_attacker) else _local_player())


## Effets d'un coup reçu : giclée et son selon l'arme (contondant, tranchant, estoc,
## balle), étincelles sur une protection, arrêt sur image, recul dans le sens du coup.
func _hit_fx(dmg: float, crit: bool, from: Vector3, cls: String = "blunt", stop: float = 0.0) -> void:
	var root := zone.effects_root
	var push := global_position - from
	push.y = 0.0
	push = push.normalized() if push.length() > 0.01 else -_facing
	var center := global_position + Vector3.UP * (0.6 if is_wolf else 1.2 * float(def.get("scale", 1.0)))
	var blood := "green_blood" if is_zombie else "blood"
	var splat := 0.35
	match cls:
		"blade":
			# Entaille : la giclée part de côté, dans le sens de la lame.
			var side := push.cross(Vector3.UP) * (0.9 if _rng.randf() < 0.5 else -0.9)
			Effects.burst(root, center, blood, 10 if not crit else 18, (push + side).normalized())
			Audio.play_3d("impact_blade", center, -3.0, 0.1)
			splat = 0.6
		"thrust":
			# Estoc : la giclée traverse, dans l'axe du coup.
			Effects.burst(root, center + push * 0.15, blood, 8 if not crit else 15, push)
			Audio.play_3d("impact_pierce", center, -3.0, 0.1)
			splat = 0.5
		"bullet":
			Effects.burst(root, center + push * 0.1, blood, 5 if not crit else 11, push)
			Audio.play_3d("impact_flesh", center, -4.0, 0.12)
		"explosion":
			Effects.burst(root, center, blood, 8, Vector3.UP)
		_:
			# Contondant : choc sourd, peu de sang, poussière des vêtements.
			Effects.burst(root, center, blood, 4 if not crit else 9, (push + Vector3.UP * 0.6).normalized())
			Effects.burst(root, center, "dust", 2, Vector3.UP)
			Audio.play_3d("impact_blunt", center, -2.0, 0.1)
	if float(def.get("armor", 0.0)) >= 0.25 and cls != "explosion":
		Effects.burst(root, center + Vector3.UP * 0.15, "sparks", 6, -push)
		Audio.play_3d("impact_armor", center, -7.0, 0.1)
	if crit:
		Audio.play_3d("impact_crit", center, -4.0, 0.05)
	Effects.float_text(root, global_position + Vector3.UP * (1.3 if is_wolf else 2.1), ("%d !" if crit else "%d") % roundi(dmg), Color("ffb040") if crit else Color("f0e8d8"), 56 if crit else 44)
	if _rng.randf() < splat:
		Effects.blood_splat(root, global_position + push * 0.4, Color("2a3008") if is_zombie else Color("3a0606"), 0.6)
	model.hit_reaction(clampf(dmg / max_hp * 3.0, 0.4, 1.3), push)
	if stop > 0.0:
		model.hitstop(stop)


func _die(killer: Node) -> void:
	if state == State.DEAD:
		return
	# Il tombe dans le sens du dernier coup : en arrière s'il venait de face.
	var backward := _rng.randf() < 0.6
	var yaw: float = model.rotation.y
	if _last_push != Vector3.ZERO:
		if is_wolf:
			backward = (model.global_transform.basis.inverse() * _last_push).x < 0.0
		else:
			backward = facing_dir().dot(_last_push) < 0.0
			yaw = atan2(_last_push.x, _last_push.z) if backward else atan2(-_last_push.x, -_last_push.z)
	_die_visual(backward, yaw)
	_killer = killer
	Net.sync.enemy_fx(self, "die", [backward, yaw])
	var killed: Dictionary = zone.state.get("killed", {})
	killed[spawn_key] = true
	zone.state["killed"] = killed
	if killer is Player:
		Game.add_xp(int(def.get("xp", 10)), display_name())
		Game.player.counters["kills"] = int(Game.player.counters.get("kills", 0)) + 1
	elif killer is RemotePlayer:
		Net.sync.kill_credit((killer as RemotePlayer).peer_id, int(def.get("xp", 10)), display_name())
	Events.enemy_killed.emit(enemy_id, global_position)
	if behavior == "bloater":
		_explode()
	else:
		_drop_loot()


func _die_visual(backward: bool, yaw: float = INF) -> void:
	state = State.DEAD
	_release_token()
	_hide_telegraph()
	_death_yaw = yaw if not is_wolf else INF
	_corpse_push = _last_push * clampf(_last_knock, 0.0, 5.0) * 0.25
	_fell = false
	_state_t = 0.0
	remove_from_group("enemies")
	collision_layer = 0
	_shape.set_deferred("disabled", true)
	velocity = Vector3.ZERO
	model.move_velocity = Vector3.ZERO
	model.die(backward)
	_sound("death", 0.0, false)
	_bar_root.visible = false
	_indicator.visible = false


func _drop_loot() -> void:
	var stacks: Array = []
	for e in Database.roll_loot(str(def.get("loot", "")), _rng):
		var s := ItemStack.create(str(e["id"]), int(e["count"]))
		if s:
			stacks.append(s)
	if stacks.is_empty() or not (Game.world is GameWorld) or Game.world.zone != zone:
		return
	Game.world.spawn_bag(Vector3(global_position.x, 0.0, global_position.z) + _facing * 0.4, stacks)


## Le boursouflé arrivé au contact se fait exploser.
func _explode_now() -> void:
	hp = 0.0
	_die(null)


func _explode() -> void:
	var ex: Dictionary = def.get("explosion", {})
	var radius := float(ex.get("radius", 3.5))
	var dmg := float(ex.get("damage", 25.0))
	_explode_fx()
	Net.sync.enemy_fx(self, "explode")
	Events.noise_emitted.emit(global_position, 26.0, self)
	var players: Array = Game.world.players() if Game.world is GameWorld else []
	for player in players:
		var d: float = player.global_position.distance_to(global_position)
		if d < radius:
			var k := 1.0 - (d / radius) * 0.5
			player.take_damage(dmg * k, global_position, {"knockback": 7.0, "killer": display_name(), "toxic_seconds": float(ex.get("toxic_seconds", 6.0))})
	var chain_attacker: Node = _killer if _is_player(_killer) else self
	for e in zone.get_enemies():
		var d: float = e.global_position.distance_to(global_position)
		if d < radius:
			e.take_hit(dmg * (1.0 - d / radius * 0.5), global_position, {"knockback": 6.0, "stagger": 3, "class": "explosion", "knockdown": true}, chain_attacker)
	for s in zone.structures_root.get_children():
		if s is Structure and not s.is_queued_for_deletion() and s.global_position.distance_to(global_position) < radius:
			(s as Structure).take_damage(dmg * 0.8, self)


func _explode_fx() -> void:
	var center := global_position + Vector3.UP * 0.8
	Effects.burst(zone.effects_root, center, "toxic", 34)
	Effects.burst(zone.effects_root, center, "green_blood", 24)
	Effects.blood_splat(zone.effects_root, global_position, Color("4a5a14"), 2.4)
	Audio.play_3d("explosion", center, 4.0, 0.05)
	Events.camera_shake.emit(0.55)
	model.set_dissolve(0.6)


func _process_corpse(delta: float) -> void:
	_state_t += delta
	if _death_yaw != INF:
		model.rotation.y = lerp_angle(model.rotation.y, _death_yaw, 1.0 - exp(-12.0 * delta))
	if _state_t < 0.5:
		# Le corps glisse un peu, emporté par le coup.
		global_position += _corpse_push * delta * (1.0 - _state_t / 0.5) * 2.0
	if not _fell and _state_t > (0.42 if is_wolf else 0.6):
		_fell = true
		Audio.play_3d("body_fall", global_position, -5.0 + (4.0 if behavior == "brute" else 0.0), 0.1)
		Effects.burst(zone.effects_root, global_position + Vector3.UP * 0.15, "dust", 5, Vector3.UP)
	if _state_t > CORPSE_TIME:
		model.set_dissolve(clampf((_state_t - CORPSE_TIME) / 1.5, 0.0, 1.0))
		if _state_t > CORPSE_TIME + 1.6:
			queue_free()


# --- Retour visuel et sonore ---------------------------------------------------------------

func _build_overlay(s: float) -> void:
	var top := (1.25 if is_wolf else 2.25) * s
	_indicator = Label3D.new()
	_indicator.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_indicator.no_depth_test = true
	_indicator.fixed_size = false
	_indicator.pixel_size = 0.006
	_indicator.font_size = 96
	_indicator.outline_size = 18
	_indicator.font = UITheme.font_title
	_indicator.position = Vector3(0, top + 0.35, 0)
	_indicator.visible = false
	add_child(_indicator)
	_bar_root = Node3D.new()
	_bar_root.position = Vector3(0, top + 0.05, 0)
	_bar_root.visible = false
	add_child(_bar_root)
	var bg := MeshInstance3D.new()
	var bg_mesh := QuadMesh.new()
	bg_mesh.size = Vector2(BAR_WIDTH + 0.04, 0.12)
	bg.mesh = bg_mesh
	bg.material_override = _bar_material(Color(0.05, 0.04, 0.03, 0.85), 0)
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar_root.add_child(bg)
	_bar_fill = MeshInstance3D.new()
	_bar_mesh = QuadMesh.new()
	_bar_fill.mesh = _bar_mesh
	_bar_fill.material_override = _bar_material(Color("b8352a"), 1)
	_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar_root.add_child(_bar_fill)
	_update_bar()


static func _bar_material(c: Color, priority: int) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.render_priority = priority + 2
	return m


func _update_bar() -> void:
	if _bar_mesh == null:
		return
	var r := clampf(hp / max_hp, 0.0, 1.0)
	var w := maxf(BAR_WIDTH * r, 0.001)
	_bar_mesh.size = Vector2(w, 0.08)
	_bar_mesh.center_offset = Vector3(-BAR_WIDTH * 0.5 + w * 0.5, 0, 0)


func _show_indicator(text: String, color: Color) -> void:
	if not puppet:
		Net.sync.enemy_fx(self, "ind", [text, color])
	_indicator.text = text
	_indicator.modulate = color
	_indicator.outline_modulate = Color(0, 0, 0, 0.8)
	_indicator.visible = true
	_indicator_t = 1.6


func _update_overlay(delta: float) -> void:
	_update_telegraph(delta)
	if _indicator_t > 0.0:
		_indicator_t -= delta
		_indicator.modulate.a = clampf(_indicator_t / 0.4, 0.0, 1.0)
		if _indicator_t <= 0.0:
			_indicator.visible = false
	if _bar_t > 0.0:
		_bar_t -= delta
	_bar_root.visible = hp < max_hp and (_bar_t > 0.0 or is_alerted())


# --- Zone d'attaque au sol (lisibilité des coups) -----------------------------------------

## Début d'une action du modèle (chez tous les joueurs) : une attaque dessine sa zone
## au sol, qui se remplit pendant la préparation ; toute autre action l'efface.
func _on_model_action(action: String, duration: float) -> void:
	if not TELEGRAPHED.has(action) or not (puppet or state == State.ATTACK):
		_hide_telegraph()
		return
	if _tele == null:
		_tele = MeshInstance3D.new()
		_tele_mat = ShaderMaterial.new()
		_tele_mat.shader = Effects.telegraph_shader()
		_tele.material_override = _tele_mat
		_tele.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_tele.position = Vector3(0, 0.04, 0)
		add_child(_tele)
	var reach := float(def.get("attack_range", 1.4))
	var tint := Color("f04a1e")
	var sides := 1.0
	var lead := duration * float(model.impact_fraction(action))
	match action:
		"slam":
			sides = 0.0
			if behavior == "bloater":
				_tele.mesh = Effects.telegraph_mesh("disc", float(def.get("explosion", {}).get("radius", 3.5)))
				tint = Color("b8d040")
			else:
				_tele.mesh = Effects.telegraph_mesh("disc", reach + 0.65)
				tint = Color("e0321a")
		"shoot":
			_tele.mesh = Effects.telegraph_mesh("line", reach + 2.0)
			tint = Color("ffb030")
			lead = duration - 0.2
		_:
			_tele.mesh = Effects.telegraph_mesh("sector", reach + 0.65, 65.0)
	_tele_mat.set_shader_parameter("tint", tint)
	_tele_mat.set_shader_parameter("sides", sides)
	_tele_mat.set_shader_parameter("fill", 0.0)
	_tele.rotation.y = model.rotation.y
	_tele.visible = true
	_tele_t = 0.0
	_tele_dur = maxf(lead, 0.05)
	_tele_fade = 0.0


func _on_model_impact(action: String) -> void:
	if action == "knockdown":
		Audio.play_3d("body_fall", global_position, -6.0, 0.1)
		Effects.burst(zone.effects_root, global_position + Vector3.UP * 0.2, "dust", 6, Vector3.UP)


func _update_telegraph(delta: float) -> void:
	if _tele == null or not _tele.visible:
		return
	_tele.rotation.y = model.rotation.y
	if _tele_fade > 0.0:
		# Le coup est parti : bref éclat, puis la zone s'efface.
		_tele_fade -= delta
		_tele_mat.set_shader_parameter("alpha", clampf(_tele_fade / 0.18, 0.0, 1.0) * 1.3)
		if _tele_fade <= 0.0:
			_tele.visible = false
		return
	_tele_t += delta
	var f := clampf(_tele_t / _tele_dur, 0.0, 1.0)
	_tele_mat.set_shader_parameter("fill", f)
	_tele_mat.set_shader_parameter("alpha", 0.4 + 0.5 * f)
	if f >= 1.0:
		_tele_fade = 0.18


func _hide_telegraph() -> void:
	if _tele:
		_tele.visible = false


func _sound(kind: String, volume: float, broadcast: bool = true) -> void:
	var prefix := "wolf" if is_wolf else ("zombie" if is_zombie else "human")
	if behavior == "brute" and kind != "hit":
		prefix = "brute"
	if broadcast:
		_play(prefix + "_" + kind, volume)
	else:
		Audio.play_3d(prefix + "_" + kind, global_position, volume)


## Son joué à la position de l'ennemi, aussi chez les autres joueurs.
func _play(sound: String, volume: float) -> void:
	Audio.play_3d(sound, global_position, volume)
	Net.sync.enemy_fx(self, "audio", [sound, volume])


## Grognements d'ambiance : joués localement par chaque joueur. Les pillards au repos
## toussent ou reniflent : on peut les entendre avant de les voir.
func _ambient_sound(delta: float) -> void:
	_groan_t -= delta
	if _groan_t > 0.0:
		return
	_groan_t = _rng.randf_range(5.0, 13.0) * (0.6 if is_alerted() else 1.0)
	var player := _local_player()
	if player == null:
		return
	var d := global_position.distance_to(player.global_position)
	if d < 24.0 and (is_zombie or (is_wolf and is_alerted())):
		_sound("idle", -6.0, false)
	elif d < 18.0 and not is_zombie and not is_wolf and not is_alerted() and _rng.randf() < 0.45:
		_sound("idle", -9.0, false)


## Pas : pattes du loup, pas lourds de la brute, pieds traînés ou pas selon le sol.
func _on_footstep() -> void:
	if state == State.DEAD:
		return
	if is_wolf:
		Audio.footstep(global_position, "paw", -12.0, true)
	elif behavior == "brute":
		Audio.footstep(global_position, "heavy", -5.0, true)
	elif is_zombie and (_rng.randf() < 0.55 or not is_alerted()):
		Audio.footstep(global_position, "drag", -11.0, true)
	else:
		Audio.footstep(global_position, zone.footstep_surface(global_position) if zone else "dirt", -10.0, true)


# --- Marionnette (invité) ---------------------------------------------------------------------

## État reçu de l'hôte (10 fois par seconde).
func net_apply(x: float, z: float, rot: float, new_hp: float, flags: int) -> void:
	if state == State.DEAD:
		return
	_net_pos = Vector3(x, 0.0, z)
	_net_rot = rot
	if new_hp < hp - 0.01:
		_bar_t = 5.0
	hp = new_hp
	_update_bar()
	_net_alerted = flags & 1 != 0
	model.sprinting = flags & 2 != 0
	if is_wolf:
		(model as WolfModel).aggressive = _net_alerted


func _puppet_process(delta: float) -> void:
	if _net_pos != Vector3.INF:
		var before := global_position
		var to := _net_pos - global_position
		to.y = 0.0
		if to.length() > 5.0:
			global_position = _net_pos
		else:
			global_position += to * (1.0 - exp(-10.0 * delta))
		global_position.y = 0.0
		var v := (global_position - before) / maxf(delta, 0.001)
		_net_vel = _net_vel.lerp(Vector3(v.x, 0.0, v.z), 1.0 - exp(-10.0 * delta))
		model.rotation.y = lerp_angle(model.rotation.y, _net_rot, 1.0 - exp(-14.0 * delta))
	model.move_velocity = _net_vel
	_update_overlay(delta)
	_ambient_sound(delta)


## Effet décidé par l'hôte (voir NetSync.enemy_fx).
func net_fx(kind: String, args: Array) -> void:
	match kind:
		"hit":
			if args.size() >= 4 and int(args[3]) != Net.my_id():
				var push: Vector3 = global_position - (args[2] as Vector3)
				push.y = 0.0
				if push.length() > 0.01:
					_last_push = push.normalized()
				_hit_fx(float(args[0]), bool(args[1]), args[2], str(args[4]) if args.size() > 4 else "blunt", float(args[5]) if args.size() > 5 else 0.0)
		"die":
			if state != State.DEAD:
				_die_visual(bool(args[0]) if args.size() > 0 else true, float(args[1]) if args.size() > 1 else INF)
		"explode":
			_explode_fx()
		"scream":
			_scream_fx()
		"flash":
			model.flash(0.6)
		"ind":
			if args.size() >= 2:
				_show_indicator(str(args[0]), args[1])
		"audio":
			if args.size() >= 2:
				Audio.play_3d(str(args[0]), global_position, float(args[1]))
