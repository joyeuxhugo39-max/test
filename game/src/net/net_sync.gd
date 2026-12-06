class_name NetSync
extends Node
## Synchronisation du monde en coopération (enfant de l'autoload Net : /root/Net/Sync).
##
## Qui décide de quoi :
##   - l'HÔTE simule le monde : ennemis (IA, dégâts, mort, butin), heure, voyages,
##     dégâts reçus par les constructions. Il envoie aux invités l'état de la zone à
##     leur arrivée, puis les changements ;
##   - CHAQUE JOUEUR décide pour son propre survivant (déplacements, santé,
##     inventaire) et pour ses propres actions sur le monde (récolte, fouille,
##     construction, transfert d'objets) qu'il diffuse aux autres ;
##   - chez les invités, les ennemis sont des « marionnettes » (Enemy.puppet) qui
##     reproduisent ce que fait l'IA de l'hôte. Un coup porté par un invité est
##     affiché tout de suite chez lui, puis appliqué par l'hôte.
## Les entités sont désignées par des clés stables : clé de génération (ressources,
## caisses), identifiant unique (constructions, sacs), numéro réseau (ennemis).
## Chaque message porte l'identifiant de sa zone : il est ignoré hors de cette zone.

const AVATAR_RATE := 1.0 / 15.0
const ENEMY_RATE := 0.1
const TIME_RATE := 2.0
const LOOK_RATE := 3.0

## Survivants des autres joueurs : id réseau -> RemotePlayer.
var avatars: Dictionary = {}
var _enemies: Dictionary = {}
var _next_enemy_id := 1
var _inventories: Dictionary = {}
var _dirty: Dictionary = {}
var _applying := false
## Invité : contenu de la zone à charger (reçu à l'arrivée ou lors d'un voyage).
var _pending: Dictionary = {}
var _world_ready := false
var _queue: Array = []
var _unloading := false
var _avatar_t := 0.0
var _enemy_t := 0.0
var _time_t := 0.0
var _look_t := 0.0
var _last_look: Array = []
var _connected_model: Object = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.player_died.connect(func(_cause: String) -> void: _send_event("die", 0.0))
	Events.player_respawned.connect(func() -> void: _send_event("revive", 0.0))
	Events.player_damaged.connect(func(amount: float) -> void: _send_event("hit", amount))
	get_parent().session_ended.connect(_on_session_ended)


func clear() -> void:
	for id in avatars:
		if is_instance_valid(avatars[id]):
			avatars[id].queue_free()
	avatars.clear()
	_dirty.clear()
	_queue.clear()
	_pending = {}
	_world_ready = false
	_last_look = []
	for e in _enemies.values():
		if is_instance_valid(e) and e.puppet:
			e.queue_free()


func on_session_started() -> void:
	_world_ready = true
	_last_look = []


# --- Accès au monde ----------------------------------------------------------------------

func _world() -> GameWorld:
	var w: Variant = Game.world
	if w is GameWorld and is_instance_valid(w) and w.is_inside_tree():
		return w
	return null


func _zone() -> Zone:
	var w := _world()
	if w and is_instance_valid(w.zone) and w.zone.is_inside_tree():
		return w.zone
	return null


func _zone_id() -> String:
	var z := _zone()
	return z.zone_id if z else ""


## Exécute cb si la zone indiquée est chargée ; un invité en cours de chargement
## met le message de côté jusqu'à l'arrivée dans la zone.
func _in_zone(zone_id: String, cb: Callable) -> void:
	var z := _zone()
	if z and z.zone_id == zone_id and _world_ready:
		cb.call()
	elif Net.is_guest() and not _world_ready:
		_queue.append([zone_id, cb])


func _sender() -> int:
	return multiplayer.get_remote_sender_id()


static func new_uid() -> String:
	return "%08x%08x" % [randi(), randi()]


# --- Boucle ----------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not Net.is_active() or not Game.active:
		return
	var w := _world()
	if w == null or _zone() == null or not _world_ready:
		return
	_avatar_t -= delta
	if _avatar_t <= 0.0:
		_avatar_t = AVATAR_RATE
		_send_avatar(w)
	_look_t -= delta
	_send_look(w, _look_t <= 0.0)
	if _look_t <= 0.0:
		_look_t = LOOK_RATE
	if Net.is_host() and Net.players.size() > 1:
		_enemy_t -= delta
		if _enemy_t <= 0.0:
			_enemy_t = ENEMY_RATE
			_send_enemy_snapshot()
		_time_t -= delta
		if _time_t <= 0.0:
			_time_t = TIME_RATE
			send_time_now()
	_flush_inventories()


# --- Arrivée d'un invité, voyages ------------------------------------------------------------------

## L'hôte peut accueillir un joueur (pas pendant un voyage).
func can_welcome() -> bool:
	var w := _world()
	return w != null and _zone() != null and not w.is_transitioning()


## Contenu complet de la zone de l'hôte, compressé : [octets, taille d'origine].
func make_zone_packet() -> Array:
	var w := _world()
	w.store_state()
	var z := w.zone
	var enemies: Array = []
	for e in z.enemies_root.get_children():
		if e is Enemy and e.net_id > 0 and e.is_alive():
			enemies.append([e.net_id, e.enemy_id, e.spawn_key, e.global_position.x, e.global_position.z, e.hp, e.night_only])
	var payload := {
		"zone": z.zone_id,
		"state": z.state.duplicate(true),
		"minutes": Game.world_minutes,
		"enemies": enemies,
		"host_pos": [w.player.global_position.x, w.player.global_position.z],
	}
	var raw := var_to_bytes(payload)
	return [raw.compress(FileAccess.COMPRESSION_DEFLATE), raw.size()]


static func _unpack(packet: PackedByteArray, size: int) -> Dictionary:
	if size <= 0 or size > 8_000_000:
		return {}
	var raw := packet.decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var v: Variant = bytes_to_var(raw) if raw.size() == size else null
	return v if v is Dictionary else {}


## Invité accepté : on reçoit la zone de l'hôte et on entre dans la partie.
func begin_guest(packet: PackedByteArray, size: int) -> void:
	var payload := _unpack(packet, size)
	if payload.is_empty():
		Net.leave()
		Net.join_result.emit(false, "Données de partie illisibles.")
		return
	_pending = payload
	_world_ready = false
	_queue.clear()
	Game.start_guest(payload, Net.local_name)
	get_tree().change_scene_to_file.call_deferred("res://scenes/game.tscn")


## Appelé par GameWorld à la fin de chaque chargement de zone.
func on_zone_loaded(world: GameWorld) -> void:
	_unloading = false
	_connect_local_model(world)
	if not Net.is_guest():
		_world_ready = true
		return
	if not _pending.is_empty() and str(_pending.get("zone", "")) == world.zone.zone_id:
		Game.world_minutes = float(_pending.get("minutes", Game.world_minutes))
		for e in _pending.get("enemies", []):
			_spawn_puppet(e)
	_pending = {}
	_world_ready = true
	var queued := _queue.duplicate()
	_queue.clear()
	for q in queued:
		_in_zone(q[0], q[1])
	_last_look = []
	_send_avatar(world)


func on_zone_unloading() -> void:
	_unloading = true
	for id in _enemies.keys():
		if not is_instance_valid(_enemies[id]):
			_enemies.erase(id)


## Hôte : départ en voyage (les invités suivent).
func host_travel_begin(zone_id: String) -> void:
	if Net.is_host():
		_travel_begin.rpc(zone_id)


## Hôte : envoie la nouvelle zone à tous les invités.
func broadcast_zone() -> void:
	if not Net.is_host() or Net.players.size() <= 1:
		return
	var packed := make_zone_packet()
	_zone_init.rpc(packed[0], packed[1])


@rpc("authority", "call_remote", "reliable")
func _travel_begin(zone_id: String) -> void:
	_world_ready = false
	var w := _world()
	if w:
		w.guest_travel_begin(zone_id)


@rpc("authority", "call_remote", "reliable")
func _zone_init(packet: PackedByteArray, size: int) -> void:
	var payload := _unpack(packet, size)
	if payload.is_empty():
		return
	_pending = payload
	_world_ready = false
	Game.apply_guest_zone(payload)
	var w := _world()
	if w:
		w.guest_load_zone(str(payload["zone"]), _arrival_point(payload))


func _arrival_point(payload: Dictionary) -> Vector3:
	var hp: Array = payload.get("host_pos", [0.0, 0.0])
	var a := randf() * TAU
	return Vector3(float(hp[0]) + cos(a) * 1.6, 0.0, float(hp[1]) + sin(a) * 1.6)


func send_time_now() -> void:
	if Net.is_host():
		_time.rpc(Game.world_minutes)


@rpc("authority", "call_remote", "unreliable")
func _time(minutes: float) -> void:
	if absf(minutes - Game.world_minutes) > 1.5:
		Game.world_minutes = minutes
	else:
		Game.world_minutes = lerpf(Game.world_minutes, minutes, 0.5)


# --- Fin de session ------------------------------------------------------------------------------

func _on_session_ended(_reason: String) -> void:
	if Game.active:
		SaveSystem.save_coop_character()
		Game.end_session()
		get_tree().paused = false
		get_tree().change_scene_to_file.call_deferred("res://scenes/main_menu.tscn")


# --- Avatars ---------------------------------------------------------------------------------------

func _connect_local_model(world: GameWorld) -> void:
	var model: Object = world.player.model if world.player else null
	if model == null or model == _connected_model:
		return
	_connected_model = model
	model.action_started.connect(func(action: String, duration: float) -> void:
		if Net.is_active():
			_avatar_action.rpc(action, duration))


func _send_avatar(w: GameWorld) -> void:
	var p := w.player
	if p == null or p.model == null:
		return
	var flags := 0
	if p.model.sprinting:
		flags |= 1
	if p.model.sneaking:
		flags |= 2
	if p.model.aiming:
		flags |= 4
	if p.flashlight_on:
		flags |= 8
	if p.is_dead():
		flags |= 16
	if p.state == Player.State.SLEEP:
		flags |= 32
	var st := Game.player.stats
	var d := PackedFloat32Array([p.global_position.x, p.global_position.z, p.model.rotation.y,
		p.velocity.x, p.velocity.z, flags, st.health / maxf(st.max_health, 1.0)])
	_avatar.rpc(w.zone.zone_id, d)


func _send_look(w: GameWorld, force: bool) -> void:
	var p := w.player
	if p == null:
		return
	var look := [p._equip_id("head"), p._equip_id("body"), p._equip_id("legs"), p._equip_id("back"), p._held_id]
	if force or look != _last_look:
		_last_look = look
		_avatar_look.rpc(look)


func _send_event(kind: String, arg: float) -> void:
	if Net.is_active() and _world() != null:
		_avatar_event.rpc(kind, arg)


func _get_avatar(id: int) -> RemotePlayer:
	if id == Net.my_id() or not Net.players.has(id):
		return null
	var a: RemotePlayer = avatars.get(id)
	if a and is_instance_valid(a) and a.is_inside_tree():
		return a
	var w := _world()
	if w == null:
		return null
	a = RemotePlayer.new().setup(id)
	w.add_child(a)
	avatars[id] = a
	return a


func remove_avatar(id: int) -> void:
	var a: Variant = avatars.get(id)
	avatars.erase(id)
	if a and is_instance_valid(a):
		a.queue_free()


func refresh_names() -> void:
	for a in avatars.values():
		if is_instance_valid(a):
			a.refresh_name()


@rpc("any_peer", "call_remote", "unreliable_ordered")
func _avatar(zone_id: String, d: PackedFloat32Array) -> void:
	if not _world_ready:
		return
	var a := _get_avatar(_sender())
	if a:
		a.apply_state(zone_id, d, zone_id == _zone_id())


@rpc("any_peer", "call_remote", "reliable")
func _avatar_look(look: Array) -> void:
	var a := _get_avatar(_sender())
	if a:
		a.set_look(look)


@rpc("any_peer", "call_remote", "reliable")
func _avatar_action(action: String, duration: float) -> void:
	var a := _get_avatar(_sender())
	if a:
		a.play_action(action, duration)


@rpc("any_peer", "call_remote", "reliable")
func _avatar_event(kind: String, arg: float) -> void:
	var a := _get_avatar(_sender())
	if a:
		a.on_event(kind, arg)


## Hôte : un ennemi a frappé le survivant d'un invité.
func damage_peer(peer: int, amount: float, source_pos: Vector3, info: Dictionary) -> void:
	if Net.is_host() and Net.players.has(peer):
		_damage.rpc_id(peer, amount, source_pos, info)


@rpc("authority", "call_remote", "reliable")
func _damage(amount: float, source_pos: Vector3, info: Dictionary) -> void:
	var w := _world()
	if w and w.player and _world_ready:
		w.player.take_damage(amount, source_pos, info)


## Hôte : un invité a achevé un ennemi.
func kill_credit(peer: int, xp: int, enemy_name: String) -> void:
	if Net.is_host() and Net.players.has(peer):
		_kill_credit.rpc_id(peer, xp, enemy_name)


@rpc("authority", "call_remote", "reliable")
func _kill_credit(xp: int, enemy_name: String) -> void:
	if not Game.active:
		return
	Game.add_xp(xp, enemy_name)
	Game.player.counters["kills"] = int(Game.player.counters.get("kills", 0)) + 1


## Hôte : événement du monde (largage, horde) annoncé aux invités de la zone.
func world_event_send(kind: String, data: Dictionary) -> void:
	if Net.is_host() and _world_ready:
		_world_event.rpc(_zone_id(), kind, data)


@rpc("authority", "call_remote", "reliable")
func _world_event(zone_id: String, kind: String, data: Dictionary) -> void:
	_in_zone(zone_id, func() -> void:
		var w := _world()
		if w and w.events:
			if kind == "airdrop":
				# La caisse fait partie de l'état de la zone, comme chez l'hôte.
				var drops: Array = w.zone.state.get("drops", [])
				var pos: Vector3 = data.get("pos", Vector3.ZERO)
				drops.append({"key": str(data.get("key", "")), "pos": [pos.x, 0.0, pos.z], "t": Game.world_minutes + EventDirector.FALL_TIME})
				w.zone.state["drops"] = drops
			w.events.on_remote_event(kind, data))


## Invité : les bruits (pas, coups, tirs) sont entendus par l'IA de l'hôte.
func send_noise(pos: Vector3, radius: float) -> void:
	if Net.is_guest() and _world_ready:
		_noise.rpc_id(1, _zone_id(), pos, radius)


@rpc("any_peer", "call_remote", "unreliable")
func _noise(zone_id: String, pos: Vector3, radius: float) -> void:
	if not Net.is_host() or zone_id != _zone_id():
		return
	var a: RemotePlayer = avatars.get(_sender())
	if a and is_instance_valid(a):
		Events.noise_emitted.emit(pos, minf(radius, 60.0), a)


## Traçantes, éclair de bouche et détonation d'un tir (joueur ou pillard armé).
func fx_shot(from: Vector3, ends: PackedVector3Array, sound: String) -> void:
	if Net.is_active() and _world_ready:
		_fx_shot.rpc(_zone_id(), from, ends, sound)


@rpc("any_peer", "call_remote", "unreliable")
func _fx_shot(zone_id: String, from: Vector3, ends: PackedVector3Array, sound: String) -> void:
	var z := _zone()
	if z == null or z.zone_id != zone_id:
		return
	for e in ends:
		Effects.tracer(z.effects_root, from, e)
	Effects.muzzle_flash(z.effects_root, from)
	Audio.play_3d(sound, from, 2.0, 0.05)


# --- Discussion ---------------------------------------------------------------------------------------

func send_chat(text: String) -> void:
	var t := text.strip_edges()
	if t == "" or not Net.is_active():
		return
	if t.length() > 160:
		t = t.substr(0, 160)
	Events.chat_message.emit(Net.local_name, t)
	_chat.rpc(t)


@rpc("any_peer", "call_remote", "reliable")
func _chat(text: String) -> void:
	var author := Net.player_name(_sender())
	print("[Discussion] %s : %s" % [author, text.substr(0, 160)])
	Events.chat_message.emit(author, text.substr(0, 160))


# --- Ennemis --------------------------------------------------------------------------------------------

## Hôte (et solo) : attribue un numéro réseau à un ennemi apparu.
func register_enemy(e: Enemy) -> void:
	if e.puppet:
		return
	e.net_id = _next_enemy_id
	_next_enemy_id += 1
	_enemies[e.net_id] = e
	var id := e.net_id
	var zone_id := e.zone.zone_id
	e.tree_exiting.connect(func() -> void:
		_enemies.erase(id)
		if Net.is_host() and not _unloading and Net.players.size() > 1:
			_enemy_despawn.rpc(zone_id, id))
	if Net.is_host() and Net.players.size() > 1:
		_enemy_spawn.rpc(zone_id, [id, e.enemy_id, e.spawn_key, e.position.x, e.position.z, e.hp, e.night_only])


func _spawn_puppet(info: Array) -> void:
	var z := _zone()
	if z == null or info.size() < 7:
		return
	var id := int(info[0])
	if _enemies.has(id) and is_instance_valid(_enemies[id]):
		return
	var e := Enemy.new()
	e.puppet = true
	e.setup(str(info[1]), str(info[2]), z)
	e.net_id = id
	e.night_only = bool(info[6])
	e.position = Vector3(float(info[3]), 0.0, float(info[4]))
	z.enemies_root.add_child(e)
	e.hp = float(info[5])
	_enemies[id] = e
	e.tree_exiting.connect(func() -> void:
		if _enemies.get(id) == e:
			_enemies.erase(id))


func _send_enemy_snapshot() -> void:
	var z := _zone()
	if z == null:
		return
	var d := PackedFloat32Array()
	for e in z.enemies_root.get_children():
		if e is Enemy and e.net_id > 0 and e.is_alive():
			var flags := (1 if e.is_alerted() else 0) | (2 if e.model.sprinting else 0)
			d.append_array([e.net_id, e.global_position.x, e.global_position.z, e.model.rotation.y, e.hp, flags])
	if not d.is_empty():
		_enemy_snap.rpc(z.zone_id, d)


@rpc("authority", "call_remote", "reliable")
func _enemy_spawn(zone_id: String, info: Array) -> void:
	_in_zone(zone_id, func() -> void: _spawn_puppet(info))


@rpc("authority", "call_remote", "reliable")
func _enemy_despawn(zone_id: String, id: int) -> void:
	_in_zone(zone_id, func() -> void:
		var e: Variant = _enemies.get(id)
		if e and is_instance_valid(e) and e.is_alive():
			e.queue_free())


@rpc("authority", "call_remote", "unreliable_ordered")
func _enemy_snap(zone_id: String, d: PackedFloat32Array) -> void:
	if not _world_ready or zone_id != _zone_id():
		return
	var i := 0
	while i + 5 < d.size():
		var e: Variant = _enemies.get(int(d[i]))
		if e and is_instance_valid(e):
			e.net_apply(d[i + 1], d[i + 2], d[i + 3], d[i + 4], int(d[i + 5]))
		i += 6


## Hôte : un ennemi commence une action animée (attaque, cri, rechargement...).
func enemy_action(e: Enemy, action: String, duration: float) -> void:
	if Net.is_host() and Net.players.size() > 1 and e.net_id > 0:
		_enemy_action.rpc(e.zone.zone_id, e.net_id, action, duration)


@rpc("authority", "call_remote", "reliable")
func _enemy_action(zone_id: String, id: int, action: String, duration: float) -> void:
	_in_zone(zone_id, func() -> void:
		var e: Variant = _enemies.get(id)
		if e and is_instance_valid(e):
			e.model.play_action(action, duration))


## Hôte : effet visible d'un ennemi (coup reçu, mort, explosion, son, indicateur).
func enemy_fx(e: Enemy, kind: String, args: Array = []) -> void:
	if Net.is_host() and Net.players.size() > 1 and e.net_id > 0:
		_enemy_fx.rpc(e.zone.zone_id, e.net_id, kind, args)


@rpc("authority", "call_remote", "reliable")
func _enemy_fx(zone_id: String, id: int, kind: String, args: Array) -> void:
	_in_zone(zone_id, func() -> void:
		var e: Variant = _enemies.get(id)
		if e and is_instance_valid(e):
			e.net_fx(kind, args))


## Esquive parfaite contre l'ennemi `id` : il est déséquilibré (chez l'hôte, qui décide).
func expose_enemy(id: int) -> void:
	if id <= 0:
		return
	if Net.is_guest():
		_enemy_expose.rpc_id(1, _zone_id(), id)
		return
	var e: Variant = _enemies.get(id)
	if e and is_instance_valid(e):
		e.expose()


@rpc("any_peer", "call_remote", "reliable")
func _enemy_expose(zone_id: String, id: int) -> void:
	if not Net.is_host() or zone_id != _zone_id():
		return
	var e: Variant = _enemies.get(id)
	if e and is_instance_valid(e):
		e.expose()


## Invité : coup porté à une marionnette, appliqué par l'hôte.
func send_enemy_hit(e: Enemy, dmg: float, from: Vector3, info: Dictionary) -> void:
	if Net.is_guest() and e.net_id > 0:
		_enemy_hit.rpc_id(1, e.zone.zone_id, e.net_id, dmg, from, info)


@rpc("any_peer", "call_remote", "reliable")
func _enemy_hit(zone_id: String, id: int, dmg: float, from: Vector3, info: Dictionary) -> void:
	if not Net.is_host() or zone_id != _zone_id():
		return
	var e: Variant = _enemies.get(id)
	var attacker: Variant = avatars.get(_sender())
	if e and is_instance_valid(e) and e.is_alive():
		info["by_peer"] = _sender()
		e.take_hit(clampf(dmg, 0.0, 400.0), from, info, attacker if attacker and is_instance_valid(attacker) else null)


# --- Ressources ---------------------------------------------------------------------------------------------

func res_hit(h: Harvestable) -> void:
	if Net.is_active() and _world_ready:
		var respawn_at := float(h.zone.state["harvested"].get(h.key, -1.0)) if h.depleted else -1.0
		_res_hit.rpc(h.zone.zone_id, h.key, h.hits_left, respawn_at)


@rpc("any_peer", "call_remote", "reliable")
func _res_hit(zone_id: String, key: String, hits_left: float, respawn_at: float) -> void:
	_in_zone(zone_id, func() -> void:
		for n in _zone().resources_root.get_children():
			if n is Harvestable and n.key == key:
				n.apply_remote_hit(hits_left, respawn_at)
				return)


# --- Inventaires partagés (caisses, sacs, coffres) ---------------------------------------------------------------

## Déclare un inventaire partagé. Clés : "c:<caisse>", "b:<sac>", "s:<coffre construit>".
func register_inventory(key: String, inv: Inventory, owner: Node) -> void:
	if _inventories.has(key) and _inventories[key]["inv"] == inv:
		return
	unregister_inventory(key)
	var cb := _on_inventory_changed.bind(key)
	inv.changed.connect(cb)
	_inventories[key] = {"inv": inv, "owner": owner, "cb": cb}


func unregister_inventory(key: String) -> void:
	if not _inventories.has(key):
		return
	var entry: Dictionary = _inventories[key]
	_inventories.erase(key)
	_dirty.erase(key)
	var inv: Inventory = entry["inv"]
	if inv.changed.is_connected(entry["cb"]):
		inv.changed.disconnect(entry["cb"])


func mark_inventory_dirty(key: String) -> void:
	if Net.is_active() and _inventories.has(key):
		_dirty[key] = true


func _on_inventory_changed(key: String) -> void:
	if _applying or not Net.is_active():
		return
	_dirty[key] = true


func _flush_inventories() -> void:
	if _dirty.is_empty():
		return
	var zone_id := _zone_id()
	for key in _dirty:
		if not _inventories.has(key):
			continue
		var entry: Dictionary = _inventories[key]
		var extra := {}
		var owner: Variant = entry["owner"]
		if owner is LootContainer and is_instance_valid(owner):
			extra["searched"] = owner.searched
		_inv_set.rpc(zone_id, key, (entry["inv"] as Inventory).to_array(), extra)
	_dirty.clear()


@rpc("any_peer", "call_remote", "reliable")
func _inv_set(zone_id: String, key: String, items: Array, extra: Dictionary) -> void:
	_in_zone(zone_id, func() -> void:
		if not _inventories.has(key):
			return
		var entry: Dictionary = _inventories[key]
		_applying = true
		(entry["inv"] as Inventory).load_array(items)
		_applying = false
		var owner: Variant = entry["owner"]
		if owner is LootContainer and is_instance_valid(owner) and extra.get("searched", false) and not owner.searched:
			owner.searched = true
			owner._build_visual())


# --- Sacs au sol ---------------------------------------------------------------------------------------------------

func bag_added(bag: LootBag) -> void:
	if Net.is_active() and _world_ready:
		var items := bag.inventory.to_array().filter(func(e: Dictionary) -> bool: return not e.is_empty())
		_bag_add.rpc(bag.zone.zone_id, bag.uid, bag.position, items, bag.is_death_bag, bag.created_at)


func bag_removed(bag: LootBag) -> void:
	if Net.is_active() and _world_ready and bag.zone:
		_bag_remove.rpc(bag.zone.zone_id, bag.uid)


@rpc("any_peer", "call_remote", "reliable")
func _bag_add(zone_id: String, uid: String, pos: Vector3, items: Array, death: bool, time: float) -> void:
	_in_zone(zone_id, func() -> void:
		var z := _zone()
		for b in z.bags_root.get_children():
			if b is LootBag and b.uid == uid:
				return
		_world().spawn_bag(pos, items, death, uid, false, time))


@rpc("any_peer", "call_remote", "reliable")
func _bag_remove(zone_id: String, uid: String) -> void:
	_in_zone(zone_id, func() -> void:
		for b in _zone().bags_root.get_children():
			if b is LootBag and b.uid == uid:
				if b.inventory.is_empty():
					b.queue_free()
				else:
					# Des objets y ont été déposés entre-temps : le sac est remis en place chez tous.
					bag_added(b)
				return)


# --- Constructions ---------------------------------------------------------------------------------------------------

func struct_added(s: Structure) -> void:
	if Net.is_active() and _world_ready:
		_struct_add.rpc(s.zone.zone_id, s.to_state())


func struct_changed(s: Structure) -> void:
	if Net.is_active() and _world_ready and s.zone:
		_struct_set.rpc(s.zone.zone_id, s.uid, s.to_state())


func struct_removed(s: Structure, destroyed: bool) -> void:
	if Net.is_active() and _world_ready and s.zone:
		_struct_remove.rpc(s.zone.zone_id, s.uid, destroyed)


func _find_structure(uid: String) -> Structure:
	var z := _zone()
	if z == null:
		return null
	for s in z.structures_root.get_children():
		if s is Structure and s.uid == uid and not s.is_queued_for_deletion():
			return s
	return null


@rpc("any_peer", "call_remote", "reliable")
func _struct_add(zone_id: String, d: Dictionary) -> void:
	_in_zone(zone_id, func() -> void:
		if _find_structure(str(d.get("uid", ""))) != null:
			return
		var z := _zone()
		var s := Structure.from_state(d, z)
		z.structures_root.add_child(s)
		s.play_build_anim()
		Effects.burst(z.effects_root, s.position + Vector3.UP * 0.4, "dust", 10)
		Audio.play_3d(Structure.place_sound(s.struct_id, s.tier), s.position, -2.0, 0.04))


@rpc("any_peer", "call_remote", "reliable")
func _struct_set(zone_id: String, uid: String, d: Dictionary) -> void:
	_in_zone(zone_id, func() -> void:
		var s := _find_structure(uid)
		if s:
			s.apply_net_state(d))


@rpc("any_peer", "call_remote", "reliable")
func _struct_remove(zone_id: String, uid: String, destroyed: bool) -> void:
	_in_zone(zone_id, func() -> void:
		var s := _find_structure(uid)
		if s:
			s.remove_by_network(destroyed))
