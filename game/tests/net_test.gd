extends Node
## Test multijoueur de bout en bout, avec DEUX instances du jeu reliées en ENet (127.0.0.1).
##
##   hôte   : godot --path . res://tests/net_test.tscn -- host  [dossier captures]
##   invité : godot --path . res://tests/net_test.tscn -- guest [dossier captures]
## (tools/run_net_test.sh lance les deux et rassemble les résultats.)
##
## L'hôte mène le scénario et interroge l'invité par messages de test (Net.send_test) ;
## l'invité exécute les commandes sur sa propre instance et répond avec son état.
## Vérifie : connexion, arrivée dans la zone, avatars, constructions, coffres partagés,
## ressources, ennemis (IA de l'hôte qui attaque l'invité, coup fatal porté par
## l'invité), discussion, heure, voyage du groupe, lieux et cache identiques, largage et
## horde vus par l'invité, départ d'un joueur, sauvegardes.

const TIMEOUT := 240.0

var role := ""
var out_dir := ""
var world: GameWorld
var results: Array = []
var _replies: Dictionary = {}
var _guest_id := 0
var _chat_log: Array = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if args.size() > 0 else "host"
	out_dir = args[1] if args.size() > 1 else ""
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	# Le jeu remplace la scène courante en rejoignant une partie : ce nœud de test
	# doit survivre au changement de scène.
	var dummy := Node.new()
	get_tree().root.add_child.call_deferred(dummy)
	await get_tree().process_frame
	get_tree().current_scene = dummy
	Net.test_message.connect(_on_test_message)
	Events.chat_message.connect(func(author: String, text: String) -> void: _chat_log.append([author, text]))
	get_tree().create_timer(TIMEOUT).timeout.connect(func() -> void:
		print("[%s] Délai dépassé" % role)
		_finish())
	if role == "host":
		await _run_host()
	else:
		await _run_guest()


func _finish() -> void:
	var failed := 0
	print("\n=== RÉSULTATS DU TEST MULTIJOUEUR (%s) ===" % role.to_upper())
	for r in results:
		print(("[OK]    " if r[1] else "[ÉCHEC] ") + r[0] + ("  — " + r[2] if r[2] != "" else ""))
		if not r[1]:
			failed += 1
	print("%d / %d vérifications réussies" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 or results.is_empty() else 0)


func _check(label: String, ok: bool, detail: String = "") -> void:
	results.append([label, ok, detail])
	print(("  ✓ " if ok else "  ✗ ") + label + ("  (" + detail + ")" if detail != "" else ""))


func _wait(t: float) -> void:
	await get_tree().create_timer(t).timeout


func _until(cond: Callable, timeout: float) -> bool:
	var t := 0.0
	while t < timeout:
		if cond.call():
			return true
		await _wait(0.1)
		t += 0.1
	return cond.call()


func _shot(name: String) -> void:
	if out_dir == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out_dir.path_join("%s_%s.png" % [role, name]))


func _on_test_message(from: int, tag: String, payload: Variant) -> void:
	if tag.begins_with("re_"):
		_replies[tag.substr(3)] = payload
		return
	if role == "guest":
		_guest_command(from, tag, payload)


## Hôte : envoie une commande à l'invité et attend sa réponse.
func _ask(tag: String, payload: Variant = null, timeout: float = 15.0) -> Variant:
	_replies.erase(tag)
	Net.send_test(tag, payload)
	await _until(func() -> bool: return _replies.has(tag), timeout)
	return _replies.get(tag, null)


# =====================================================================================
# HÔTE
# =====================================================================================

func _run_host() -> void:
	Game.new_game(7, "survival", "Hôte")
	Game.world_minutes = (11.0 - Game.START_HOUR) * 60.0
	for e in [["machete", 1], ["wood", 40], ["bandage", 2]]:
		Game.player.give(e[0], e[1])
	world = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child(world)
	await _wait(2.0)
	for e in world.zone.enemies_root.get_children():
		e.queue_free()

	var err := Net.host("enet")
	_check("Hôte : session ouverte (ENet, port %d)" % Net.PORT, err == "", err)
	print("HOST_READY")
	var joined := await _until(func() -> bool: return Net.players.size() >= 2, 90.0)
	_check("Hôte : l'invité rejoint la partie", joined, "%d joueur(s)" % Net.players.size())
	if not joined:
		_finish()
		return
	for id in Net.players:
		if int(id) != 1:
			_guest_id = int(id)
	var ready: Variant = await _ask("state", null, 30.0)
	_check("Invité : entré dans la zone de l'hôte", ready is Dictionary and ready.get("zone", "") == world.zone.zone_id,
		str(ready.get("zone", "?")) if ready is Dictionary else "pas de réponse")
	if not (ready is Dictionary):
		_finish()
		return
	_check("Invité : nom unique attribué", Net.player_name(_guest_id) == "Invité", Net.player_name(_guest_id))
	var gp: Array = ready["pos"]
	var host_pos := world.player.global_position
	_check("Invité : arrive à côté de l'hôte", Vector2(gp[0], gp[1]).distance_to(Vector2(host_pos.x, host_pos.z)) < 4.0, "%.1f m" % Vector2(gp[0], gp[1]).distance_to(Vector2(host_pos.x, host_pos.z)))
	_check("Invité : même nombre de ressources générées", int(ready["resources"]) == world.zone.resources_root.get_child_count(), "%d / %d" % [int(ready["resources"]), world.zone.resources_root.get_child_count()])
	# L'avatar de l'hôte apparaît au premier paquet de position reçu (15 par seconde) :
	# la réponse « state » peut le précéder de quelques images.
	var sees_host := bool(ready["sees_host"])
	var waited := 0.0
	while not sees_host and waited < 5.0:
		await _wait(0.2)
		waited += 0.2
		var again: Variant = await _ask("state")
		sees_host = again is Dictionary and bool(again["sees_host"])
	_check("Invité : voit l'avatar de l'hôte", sees_host, "après %.1f s" % waited)

	# Avatars : l'invité se déplace, l'hôte le voit arriver.
	var target := host_pos + Vector3(4.0, 0.0, 3.0)
	await _ask("move", [target.x, target.z])
	var avatar_ok := await _until(func() -> bool:
		var a: Variant = Net.sync.avatars.get(_guest_id)
		return a != null and is_instance_valid(a) and a.visible and a.global_position.distance_to(target) < 0.6, 5.0)
	var av: RemotePlayer = Net.sync.avatars.get(_guest_id)
	_check("Hôte : avatar de l'invité visible et à jour", avatar_ok, ("%.2f m d'écart" % av.global_position.distance_to(target)) if av else "aucun avatar")
	world.camera_rig.snap_to_target()
	await _wait(0.4)
	await _shot("01_together")
	await _ask("shot", "01_together")

	# Constructions : l'hôte pose un mur et un coffre garni.
	var wall := _place("wall", host_pos + Vector3(-3.0, 0.0, -2.0))
	var chest := _place("chest", host_pos + Vector3(2.0, 0.0, -2.5))
	chest.storage.add_item("canned_food", 3)
	chest.storage.add_item("bandage", 2)
	await _wait(0.6)
	var st: Variant = await _ask("structures")
	_check("Invité : voit le mur et le coffre posés par l'hôte", st is Dictionary and st.has(wall.uid) and st.has(chest.uid), str(st.keys() if st is Dictionary else st))
	_check("Invité : contenu du coffre synchronisé", st is Dictionary and int(st.get(chest.uid, {}).get("items", 0)) == 5, str(st.get(chest.uid, {}) if st is Dictionary else ""))
	# L'invité construit à son tour et vide le coffre.
	var built: Variant = await _ask("build", [host_pos.x + 3.0, host_pos.z + 4.0])
	await _wait(0.6)
	var found := _find_structure(str(built))
	_check("Hôte : voit la porte construite par l'invité", found != null and found.struct_id == "door", str(built))
	var taken: Variant = await _ask("take_chest", chest.uid)
	await _wait(0.6)
	_check("Coffre : objets pris par l'invité retirés chez l'hôte", chest.storage.is_empty(), "%d objets restants" % _count(chest.storage))
	_check("Invité : objets reçus dans son inventaire", int(taken) == 5, str(taken))
	if found:
		found.interact(world.player)   # l'hôte ouvre la porte de l'invité
		await _wait(0.6)
		var door_state: Variant = await _ask("door", found.uid)
		_check("Porte ouverte par l'hôte : ouverte chez l'invité", door_state == true, str(door_state))
	wall.take_damage(30.0)
	await _wait(0.6)
	var wall_hp: Variant = await _ask("struct_hp", wall.uid)
	_check("Dégâts d'un mur répercutés chez l'invité", wall_hp is float and absf(float(wall_hp) - wall.hp) < 0.5, "%s / %.0f" % [str(wall_hp), wall.hp])

	# Ressources : l'invité frappe un arbre, l'hôte voit la ressource entamée.
	var res := _nearest_resource(world.player.global_position)
	if res:
		var before := res.hits_left
		var left: Variant = await _ask("harvest", res.key)
		await _wait(0.6)
		_check("Ressource frappée par l'invité : entamée chez l'hôte", res.hits_left < before and absf(res.hits_left - float(left)) < 0.01, "%.1f -> %.1f (invité %.1f)" % [before, res.hits_left, float(left) if left != null else -1.0])
	else:
		_check("Ressource à proximité", false, "aucune")

	# Ennemis : un rôdeur apparaît près de l'invité, le traque et le blesse.
	var gstate: Variant = await _ask("state")
	var g_hp := float(gstate["hp"])
	var gpos := Vector3(gstate["pos"][0], 0.0, gstate["pos"][1])
	world.player.global_position = gpos + Vector3(-10.0, 0.0, 0.0)
	await _wait(0.3)
	var walker := world._spawn_enemy({"id": "walker", "key": "net_test_walker", "pos": gpos + Vector3(4.0, 0.0, 0.0), "night": false}) as Enemy
	await _wait(0.5)
	var puppets: Variant = await _ask("puppets")
	_check("Invité : l'ennemi apparaît chez lui (marionnette)", puppets is Array and (puppets as Array).has(walker.net_id), str(puppets))
	walker._alert(Net.sync.avatars.get(_guest_id), true)
	var hurt := false
	for i in 20:
		await _wait(0.75)
		var s2: Variant = await _ask("state")
		if s2 is Dictionary and float(s2["hp"]) < g_hp:
			hurt = true
			break
	_check("Ennemi de l'hôte : poursuit et blesse l'invité", hurt, "cible : %s" % (walker._target.name if is_instance_valid(walker._target) else "aucune"))
	await _shot("02_enemy")
	var xp0: Variant = (await _ask("state"))["xp"]
	await _ask("kill", walker.net_id)
	var dead := await _until(func() -> bool: return not is_instance_valid(walker) or not walker.is_alive(), 5.0)
	_check("Coup fatal porté par l'invité : ennemi mort chez l'hôte", dead, "PV %.0f" % (walker.hp if is_instance_valid(walker) else 0.0))
	await _wait(0.8)
	var s3: Variant = await _ask("state")
	_check("Invité : expérience et tableau de chasse crédités", s3 is Dictionary and int(s3["xp"]) > int(xp0) and int(s3["kills"]) >= 1, "xp %s -> %s, abattus %s" % [str(xp0), str(s3.get("xp")), str(s3.get("kills"))])
	_check("Invité : marionnette morte", s3 is Dictionary and bool(s3["puppet_dead"]), "")
	world.player.global_position = gpos + Vector3(-1.5, 0.0, 1.0)

	# Discussion et heure.
	await _ask("chat", "Bonjour depuis l'invité")
	var got_chat := await _until(func() -> bool: return _chat_log.any(func(c: Array) -> bool: return c[1] == "Bonjour depuis l'invité"), 3.0)
	_check("Discussion : message de l'invité reçu par l'hôte", got_chat, str(_chat_log))
	Game.world_minutes += 90.0
	Net.sync.send_time_now()
	await _wait(0.5)
	var s4: Variant = await _ask("state")
	_check("Heure partagée (l'hôte avance de 1 h 30)", absf(float(s4["minutes"]) - Game.world_minutes) < 3.0, "%.1f / %.1f" % [float(s4["minutes"]), Game.world_minutes])

	# Voyage : l'hôte part en forêt, l'invité suit.
	world.travel("forest")
	var arrived := await _until(func() -> bool: return world.zone and world.zone.zone_id == "forest" and not world.is_transitioning(), 15.0)
	_check("Hôte : voyage vers la forêt", arrived, "")
	await _wait(2.5)
	var s5: Variant = await _ask("state")
	var hp2 := world.player.global_position
	_check("Invité : suit le groupe en forêt", s5 is Dictionary and s5["zone"] == "forest", str(s5.get("zone") if s5 is Dictionary else s5))
	if s5 is Dictionary:
		_check("Invité : arrive près de l'hôte", Vector2(s5["pos"][0], s5["pos"][1]).distance_to(Vector2(hp2.x, hp2.z)) < 4.0, "")
		var host_enemies := world.zone.get_enemies().size()
		_check("Invité : mêmes ennemis que l'hôte dans la nouvelle zone", int(s5["puppet_count"]) == host_enemies, "%d / %d" % [int(s5["puppet_count"]), host_enemies])
	await _wait(0.5)
	await _shot("03_forest")
	await _ask("shot", "forest")

	# Lieux à découvrir et événements du monde, décidés par l'hôte.
	var s6: Variant = await _ask("events")
	var stash_pos := str(world.zone.get_meta("stash_pos", Vector3.INF))
	_check("Invité : mêmes lieux et même cache que l'hôte", s6 is Dictionary and int(s6["pois"]) == world.zone.pois.size() and str(s6["stash"]) == stash_pos,
		"%s lieux, cache %s / %d lieux, cache %s" % [str(s6.get("pois")) if s6 is Dictionary else "?", str(s6.get("stash")) if s6 is Dictionary else "?", world.zone.pois.size(), stash_pos])
	var drop_sent := world.events.trigger("airdrop")
	var drops: Array = world.zone.state.get("drops", [])
	var drop_key: String = str((drops.back() as Dictionary)["key"]) if drop_sent and not drops.is_empty() else ""
	var horde_sent := world.events.trigger("horde")
	_check("Hôte : largage et horde déclenchés", drop_sent and horde_sent, "largage %s, horde %s" % [drop_sent, horde_sent])
	await _wait(EventDirector.FALL_TIME + 1.5)
	var s7: Variant = await _ask("events", drop_key)
	_check("Invité : caisse larguée posée chez lui", s7 is Dictionary and bool(s7["drop_state"]) and bool(s7["drop_landed"]), str(s7))
	_check("Invité : la caisse larguée est signalée", s7 is Dictionary and int(s7["drop_markers"]) >= 1, str(s7.get("drop_markers") if s7 is Dictionary else s7))
	var host_alive := world.zone.get_enemies().size()
	_check("Invité : voit la horde de l'hôte (marionnettes)", s7 is Dictionary and int(s7["puppet_count"]) == host_alive, "%s / %d" % [str(s7.get("puppet_count") if s7 is Dictionary else "?"), host_alive])

	# Sauvegardes et départ.
	_check("Hôte : sauvegarde de son monde en multijoueur", SaveSystem.save_game(Game.slot), "")
	var saved: Variant = await _ask("leave")
	_check("Invité : survivant coop enregistré chez lui", saved == true, str(saved))
	var left_ok := await _until(func() -> bool: return Net.players.size() == 1 and not Net.sync.avatars.has(_guest_id), 8.0)
	_check("Hôte : départ de l'invité pris en compte", left_ok, "%d joueur(s)" % Net.players.size())
	var data := SaveSystem.read_save(Game.slot)
	var forest: Dictionary = data.get("game", {}).get("zones", {}).get("forest", {})
	_check("Sauvegarde de l'hôte : zone visitée en coop enregistrée", forest.get("visited", false), "")
	var refuge: Dictionary = data.get("game", {}).get("zones", {}).get("refuge", {})
	var uids: Array = refuge.get("structures", []).map(func(d: Dictionary) -> String: return str(d.get("uid", "")))
	_check("Sauvegarde de l'hôte : porte de l'invité conservée", uids.has(str(built)), "")
	Net.leave()
	SaveSystem.delete_save(Game.slot)
	await _wait(0.5)
	_finish()


func _place(id: String, pos: Vector3) -> Structure:
	var s := Structure.new().setup(id, 0, world.zone)
	s.position = Vector3(pos.x, 0.0, pos.z)
	world.zone.structures_root.add_child(s)
	Net.sync.struct_added(s)
	return s


func _find_structure(uid: String) -> Structure:
	for s in world.zone.structures_root.get_children():
		if s is Structure and s.uid == uid:
			return s
	return null


func _nearest_resource(pos: Vector3) -> Harvestable:
	var best: Harvestable = null
	var best_d := INF
	for r in world.zone.resources_root.get_children():
		if r is Harvestable and not r.depleted and float(r.res_def.get("hits", 1)) >= 2.0:
			var d: float = r.global_position.distance_to(pos)
			if d < best_d:
				best = r
				best_d = d
	return best


static func _count(inv: Inventory) -> int:
	var n := 0
	for s in inv.slots:
		if s != null:
			n += s.count
	return n


# =====================================================================================
# INVITÉ
# =====================================================================================

func _run_guest() -> void:
	# Survivant coop neuf pour le test.
	for suffix in ["", ".bak", ".tmp"]:
		if FileAccess.file_exists(SaveSystem.coop_path() + suffix):
			DirAccess.remove_absolute(SaveSystem.coop_path() + suffix)
	# (les lambdas GDScript capturent les variables locales par copie : état partagé dans un dictionnaire)
	var join := {"ok": false, "msg": ""}
	Net.join_result.connect(func(ok: bool, msg: String) -> void:
		join["ok"] = ok
		join["msg"] = msg if not ok else "")
	var t := 0.0
	while not join["ok"] and t < 90.0:
		join["msg"] = "?"
		var err := Net.join_enet("127.0.0.1", "Invité")
		if err != "":
			print("join_enet : ", err)
		await _until(func() -> bool: return join["ok"] or join["msg"] != "?", 12.0)
		if not join["ok"]:
			Net.leave()
			await _wait(1.0)
			t += 13.0
	_check("Invité : connexion acceptée par l'hôte", join["ok"], str(join["msg"]))
	if not join["ok"]:
		_finish()
		return
	var loaded := await _until(func() -> bool: return Game.world is GameWorld and (Game.world as GameWorld).zone != null, 20.0)
	_check("Invité : monde de l'hôte chargé", loaded, "")
	world = Game.world
	# Le scénario est mené par l'hôte (voir _guest_command) ; on attend la fin.
	await _until(func() -> bool: return not Net.is_active(), TIMEOUT - 10.0)
	_finish()


func _guest_command(_from: int, tag: String, payload: Variant) -> void:
	world = Game.world if Game.world is GameWorld else null
	var reply: Variant = null
	match tag:
		"state":
			var p := world.player
			var puppet_ids: Array = []
			var dead_puppet := false
			for e in world.zone.enemies_root.get_children():
				if e is Enemy and e.puppet:
					if e.is_alive():
						puppet_ids.append(e.net_id)
					else:
						dead_puppet = true
			var host_av: Variant = Net.sync.avatars.get(1)
			reply = {
				"zone": world.zone.zone_id,
				"pos": [p.global_position.x, p.global_position.z],
				"hp": Game.player.stats.health,
				"xp": Game.player.progression.xp + Game.player.progression.level * 100000,
				"kills": int(Game.player.counters.get("kills", 0)),
				"minutes": Game.world_minutes,
				"resources": world.zone.resources_root.get_child_count(),
				"sees_host": host_av != null and is_instance_valid(host_av) and host_av.visible,
				"puppet_count": puppet_ids.size(),
				"puppet_dead": dead_puppet,
			}
		"move":
			world.player.global_position = Vector3(payload[0], 0.0, payload[1])
			reply = true
		"structures":
			var d := {}
			for s in world.zone.structures_root.get_children():
				if s is Structure:
					d[s.uid] = {"id": s.struct_id, "items": _count(s.storage) if s.storage else 0}
			reply = d
		"build":
			var s := Structure.new().setup("door", 0, world.zone)
			s.position = Vector3(payload[0], 0.0, payload[1])
			world.zone.structures_root.add_child(s)
			Net.sync.struct_added(s)
			reply = s.uid
		"take_chest":
			var n := 0
			for s in world.zone.structures_root.get_children():
				if s is Structure and s.uid == str(payload) and s.storage:
					for i in s.storage.size():
						var st: ItemStack = s.storage.get_slot(i)
						if st:
							n += st.count
							s.storage.quick_transfer_to(i, Game.player.inventory)
			reply = n
		"door":
			for s in world.zone.structures_root.get_children():
				if s is Structure and s.uid == str(payload):
					reply = s.door_open
		"struct_hp":
			for s in world.zone.structures_root.get_children():
				if s is Structure and s.uid == str(payload):
					reply = s.hp
		"harvest":
			for r in world.zone.resources_root.get_children():
				if r is Harvestable and r.key == str(payload):
					r.on_harvest_hit(world.player, null)
					reply = r.hits_left
		"events":
			var key := str(payload) if payload != null else ""
			var in_state := false
			for d in world.zone.state.get("drops", []):
				in_state = in_state or str(d["key"]) == key
			var landed := false
			for c in world.zone.containers_root.get_children():
				landed = landed or (c is LootContainer and c.key == key)
			var drop_markers := 0
			for m in world.events.markers():
				if m["kind"] == "drop":
					drop_markers += 1
			var alive := 0
			for e in world.zone.enemies_root.get_children():
				if e is Enemy and e.puppet and e.is_alive():
					alive += 1
			reply = {
				"pois": world.zone.pois.size(),
				"stash": str(world.zone.get_meta("stash_pos", Vector3.INF)),
				"drop_state": in_state,
				"drop_landed": landed,
				"drop_markers": drop_markers,
				"puppet_count": alive,
			}
		"puppets":
			var ids: Array = []
			for e in world.zone.enemies_root.get_children():
				if e is Enemy and e.puppet:
					ids.append(e.net_id)
			reply = ids
		"kill":
			for e in world.zone.enemies_root.get_children():
				if e is Enemy and e.net_id == int(payload):
					world.player._damage_enemy(e, {"damage": 900, "knockback": 2.0, "class": "blade"}, false)
			reply = true
		"chat":
			Net.sync.send_chat(str(payload))
			reply = true
		"shot":
			world.camera_rig.snap_to_target()
			await _shot(str(payload))
			reply = true
		"leave":
			reply = SaveSystem.save_coop_character() and FileAccess.file_exists(SaveSystem.coop_path())
			Net.send_test("re_" + tag, reply)
			await _wait(0.4)
			Net.leave()
			return
	Net.send_test("re_" + tag, reply)
