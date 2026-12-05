extends Node
## Test de combat de bout en bout : le joueur est piloté comme par un humain
## (souris déplacée sur la cible, bouton d'attaque maintenu) contre chaque
## famille d'ennemis. Vérifie détection, poursuite, attaques, mort, butin,
## expérience, explosions, tirs, démolition de murs, attaques à tour de rôle d'une horde,
## enchaînement qui renverse, esquive parfaite, mort et réapparition.
## Usage : xvfb-run godot --path . res://tests/combat_test.tscn -- <dossier captures>

var out_dir := ""
var world: GameWorld
var player: Player
var results: Array = []
var _n := 0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	out_dir = args[0] if args.size() > 0 else ""
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	Game.new_game(8, "survival")
	Game.world_minutes = (12.0 - Game.START_HOUR) * 60.0
	for e in [["machete", 1], ["pistol", 1], ["ammo_9mm", 60], ["bandage", 3], ["steel_pipe", 1]]:
		Game.player.give(e[0], e[1])
	world = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(world)
	await _wait(2.0)
	player = world.player
	await _run()
	var failed := 0
	print("\n=== RÉSULTATS DU TEST DE COMBAT ===")
	for r in results:
		print(("[OK]    " if r[1] else "[ÉCHEC] ") + r[0] + ("  — " + r[2] if r[2] != "" else ""))
		if not r[1]:
			failed += 1
	print("%d / %d vérifications réussies" % [results.size() - failed, results.size()])
	get_tree().quit(1 if failed > 0 else 0)


func _run() -> void:
	_clear_enemies()
	player.global_position = Vector3(1, 0, 20)
	await _wait(0.3)

	# A. Détection au bruit, poursuite et attaque d'un rôdeur.
	var hp0 := Game.player.stats.health
	var walker := _spawn("walker", Vector3(0, 0, -7))
	player.emit_noise(14.0)
	await _until(func() -> bool: return Game.player.stats.health < hp0, 10.0)
	_check("Rôdeur : alerté par le bruit", walker.is_alerted() or walker.state == Enemy.State.ATTACK, Enemy.State.keys()[walker.state])
	_check("Rôdeur : rejoint et blesse le joueur", Game.player.stats.health < hp0, "PV %.1f -> %.1f" % [hp0, Game.player.stats.health])

	# B. Le joueur le tue à la machette (souris sur la cible, clic maintenu).
	await _select("machete")
	var xp0 := Game.player.progression.xp + Game.player.progression.level * 100000
	var kills0 := int(Game.player.counters.get("kills", 0))
	var killed := await _fight(walker, 15.0)
	_check("Machette : rôdeur tué", killed, "PV restants %.0f" % walker.hp)
	_check("Expérience gagnée", Game.player.progression.xp + Game.player.progression.level * 100000 > xp0, "")
	_check("Compteur d'ennemis abattus", int(Game.player.counters.get("kills", 0)) == kills0 + 1, "")
	_check("Mort mémorisée dans l'état de la zone", world.zone.state["killed"].has(walker.spawn_key), "")
	_heal()

	# C. Meute de loups : alerte collective, puis combat au pistolet.
	await _select("pistol")
	_refill_ammo()
	var wolves: Array = []
	for i in 3:
		wolves.append(_spawn("wolf", Vector3(-3 + i * 3, 0, -13)))
	await _wait(0.4)
	# Le premier loup repère le joueur : il hurle et toute la meute se lance.
	wolves[0]._alert(player, true)
	await _wait(2.4)
	var alerted := wolves.filter(func(w: Enemy) -> bool: return w.is_alerted()).size()
	_check("Loups : alerte de toute la meute", alerted == 3, "%d/3 en chasse" % alerted)
	await _shot("wolves")
	var ammo_before := _ammo_total()
	var t := 0.0
	while t < 25.0 and wolves.any(func(w: Enemy) -> bool: return w.is_alive() and w.state != Enemy.State.FLEE):
		var target: Enemy = null
		for w in wolves:
			if w.is_alive() and w.state != Enemy.State.FLEE:
				target = w
				break
		if target == null:
			break
		await _fight(target, 6.0, true)
		t += 6.0
	var dead_or_fled := wolves.filter(func(w: Enemy) -> bool: return not w.is_alive() or w.state == Enemy.State.FLEE).size()
	_check("Pistolet : munitions consommées", _ammo_total() < ammo_before, "%d -> %d" % [ammo_before, _ammo_total()])
	_check("Loups : tués ou en fuite", dead_or_fled == 3, "%d/3" % dead_or_fled)
	_heal()
	_clear_enemies()
	await _wait(0.5)

	# D. Boursouflé : abattu à distance, son explosion blesse un rôdeur voisin.
	_refill_ammo()
	var bloater := _spawn("bloater", Vector3(0, 0, -9))
	var neighbour := _spawn("walker", Vector3(1.2, 0, -10.5))
	await _wait(0.3)
	await _shot("bloater")
	Events.enemy_killed.connect(_on_killed.bind(bloater, neighbour), CONNECT_ONE_SHOT)
	await _fight(bloater, 12.0, true)
	await _wait(0.3)
	_check("Boursouflé : abattu à distance", not bloater.is_alive(), "")
	_check("Explosion : le rôdeur voisin est touché", neighbour.hp < neighbour.max_hp or not neighbour.is_alive(), "PV %.0f/%.0f, distance à l'explosion %.1f m" % [neighbour.hp, neighbour.max_hp, _blast_dist])
	await _fight(neighbour, 10.0, true)
	_heal()
	_clear_enemies()

	# E. Pillard armé : tire à distance puis est abattu.
	_refill_ammo()
	var gunner := _spawn("bandit_gunner", Vector3(2, 0, -12))
	gunner._alert(player, false)
	var mag := int(gunner.def["ranged"]["mag"])
	await _until(func() -> bool: return gunner._ammo < mag - 1, 8.0)
	_check("Pillard armé : ouvre le feu", gunner._ammo < mag, "chargeur %d/%d" % [gunner._ammo, mag])
	await _shot("gunner")
	_heal()
	await _fight(gunner, 20.0, true)
	_check("Pillard armé : abattu", not gunner.is_alive(), "")
	await _wait(0.5)
	var bags := world.zone.bags_root.get_child_count()
	_check("Butin : sacs déposés par les ennemis", bags > 0, "%d sac(s)" % bags)
	_heal()
	_clear_enemies()

	# F. Colosse contre un abri : il démolit les murs pour atteindre le joueur.
	player.global_position = Vector3(1, 0, 1)
	var walls: Array = []
	for w in [[Vector3(0, 0, 1), PI * 0.5], [Vector3(2, 0, 1), PI * 0.5], [Vector3(1, 0, 0), 0.0], [Vector3(1, 0, 2), 0.0]]:
		var s := Structure.new().setup("wall", 0, world.zone)
		s.position = w[0]
		s.rotation.y = w[1]
		world.zone.structures_root.add_child(s)
		walls.append(s)
	await _wait(0.3)
	var brute := _spawn("brute", Vector3(1, 0, 9))
	brute._alert(player, false)
	for i in 25:
		if walls.any(func(s: Structure) -> bool: return not is_instance_valid(s) or s.hp < s.max_hp()):
			break
		if OS.has_environment("COMBAT_DEBUG"):
			print("colosse t=%d %s pos=%s stuck=%s voit=%s chemin=%d/%d" % [i, Enemy.State.keys()[brute.state], brute.global_position, brute._stuck, brute._can_see, brute._path_i, brute._path.size()])
		await _wait(1.0)
	await _shot("brute_wall")
	var damaged := walls.filter(func(s: Structure) -> bool: return not is_instance_valid(s) or s.hp < s.max_hp()).size()
	_check("Colosse : attaque les murs qui le bloquent", damaged > 0, "%d mur(s) endommagé(s)" % damaged)
	for s in walls:
		if is_instance_valid(s):
			s.queue_free()
	_clear_enemies()
	await _wait(0.5)

	# H. Horde : quelques infectés attaquent à la fois, les autres encerclent le joueur.
	player.global_position = Vector3(1, 0, 20)
	_heal()
	await _select("steel_pipe")
	var horde: Array = []
	for i in 6:
		var a := TAU * i / 6.0
		horde.append(_spawn("walker", Vector3(sin(a), 0, cos(a)) * 4.5))
	await _wait(0.2)
	for z in horde:
		z._alert(player, false)
	var most := 0
	var waited := 0.0
	while waited < 6.0:
		Game.player.stats.health = maxf(Game.player.stats.health, 60.0)
		var busy := horde.filter(func(z: Enemy) -> bool: return z.is_alive() and z.state == Enemy.State.ATTACK).size()
		most = maxi(most, busy)
		await get_tree().physics_frame
		waited += get_physics_process_delta_time()
	await _shot("horde")
	_check("Horde : attaques à tour de rôle", most >= 1 and most <= Enemy.TOKEN_BUDGET + 1, "au plus %d attaquant(s) à la fois sur 6" % most)
	_clear_enemies()
	await _wait(0.4)

	# I. Enchaînement au tuyau : le 3e coup (contondant) renverse l'ennemi.
	_heal()
	var dummy := _spawn("walker", Vector3(0, 0, -1.7))
	dummy.max_hp = 5000.0
	dummy.hp = 5000.0
	await _wait(0.2)
	dummy._alert(player, false)
	var downed := await _hold_attack(dummy, 5.0, func() -> bool: return dummy.state == Enemy.State.KNOCKDOWN)
	await _shot("knockdown")
	_check("Coup final contondant : ennemi renversé", downed, Enemy.State.keys()[dummy.state])
	_clear_enemies()
	await _wait(0.4)

	# J. Esquive au dernier moment : l'attaquant est déséquilibré, riposte possible.
	_heal()
	var biter := _spawn("walker", Vector3(0, 0, -1.5))
	await _wait(0.2)
	biter._alert(player, false)
	var windup := float(biter.def["windup"])
	await _until(func() -> bool: return biter.state == Enemy.State.ATTACK and biter._state_t >= windup - 0.1, 6.0)
	player.dodge()
	await _wait(0.45)
	_check("Esquive parfaite : attaquant déséquilibré", player._riposte_t > 0.0 and biter.state == Enemy.State.STAGGER, "riposte %.2f s, ennemi %s" % [player._riposte_t, Enemy.State.keys()[biter.state]])
	_clear_enemies()
	await _wait(0.4)

	# G. Mort du joueur, écran de mort, réapparition.
	player.global_position = Vector3(1, 0, 20)
	Game.player.stats.health = 6.0
	var runner := _spawn("runner", Vector3(0, 0, -3))
	runner._alert(player, false)
	await _until(func() -> bool: return player.is_dead(), 10.0)
	_check("Le joueur peut mourir", player.is_dead(), "")
	await _wait(2.2)
	_check("Écran de mort affiché", world.ui.current != null and world.ui.current.screen_id == "death", "")
	await _shot("death")
	world.ui.close_screen()
	world.respawn()
	await _wait(2.0)
	_check("Réapparition : joueur vivant", not player.is_dead() and Game.player.stats.health > 0.0, "PV %.0f" % Game.player.stats.health)
	var bag_found := world.zone.bags_root.get_children().any(func(b: Node) -> bool: return b is LootBag and b.is_death_bag)
	_check("Sac « Vos affaires » laissé sur le lieu de la mort", bag_found, "")


# --- Outils ---------------------------------------------------------------------------

func _spawn(id: String, offset: Vector3) -> Enemy:
	_n += 1
	return world._spawn_enemy({"id": id, "pos": player.global_position + offset, "key": "test_%d" % _n, "night": false})


func _clear_enemies() -> void:
	for e in world.zone.enemies_root.get_children():
		e.queue_free()


func _select(item_id: String) -> void:
	# On ne change pas d'arme au milieu d'un coup : attendre la fin de l'action en cours.
	await _until(func() -> bool: return player.state == Player.State.FREE, 2.0)
	var inv := Game.player.inventory
	for i in PlayerData.HOTBAR_SIZE:
		var s := inv.get_slot(i)
		if s and s.id == item_id:
			if Game.player.active_slot != i:
				player.select_hotbar(i)
			return
	push_warning("Objet absent de la ceinture : " + item_id)


func _ammo_total() -> int:
	var held := Game.player.held_stack()
	return Game.player.inventory.count_item("ammo_9mm") + (held.ammo if held and held.def().is_firearm() else 0)


var _blast_dist := -1.0


func _on_killed(_id: String, _pos: Vector3, bloater: Enemy, neighbour: Enemy) -> void:
	_blast_dist = bloater.global_position.distance_to(neighbour.global_position)


func _refill_ammo() -> void:
	var inv := Game.player.inventory
	inv.remove_item("ammo_9mm", inv.count_item("ammo_9mm"))
	Game.player.give("ammo_9mm", 48)


func _heal() -> void:
	Game.player.stats.health = Game.player.stats.max_health
	Game.player.stats.stamina = Game.player.stats.max_stamina()
	Game.player.stats.effects.erase("bleeding")
	Game.player.stats.effects.erase("infection")


## Combat : souris sur la cible et bouton d'attaque maintenu jusqu'à sa mort.
func _fight(enemy: Enemy, timeout: float, keep_alive: bool = false) -> bool:
	var t := 0.0
	var cam := world.camera_rig.camera
	while t < timeout and is_instance_valid(enemy) and enemy.is_alive() and not player.is_dead():
		if enemy.state == Enemy.State.FLEE and enemy.global_position.distance_to(player.global_position) > 14.0:
			break
		var screen := cam.unproject_position(enemy.global_position + Vector3.UP * 0.9)
		get_viewport().warp_mouse(screen)
		Input.action_press("attack")
		if keep_alive:
			Game.player.stats.health = maxf(Game.player.stats.health, 60.0)
			Game.player.stats.stamina = Game.player.stats.max_stamina()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	Input.action_release("attack")
	await _wait(0.2)
	return is_instance_valid(enemy) and not enemy.is_alive()


## Bouton d'attaque maintenu sur `enemy` jusqu'à ce que `cond` soit vraie.
func _hold_attack(enemy: Enemy, timeout: float, cond: Callable) -> bool:
	var t := 0.0
	var cam := world.camera_rig.camera
	var ok := false
	while t < timeout and is_instance_valid(enemy) and enemy.is_alive():
		if cond.call():
			ok = true
			break
		get_viewport().warp_mouse(cam.unproject_position(enemy.global_position + Vector3.UP * 0.9))
		Input.action_press("attack")
		Game.player.stats.health = maxf(Game.player.stats.health, 60.0)
		Game.player.stats.stamina = Game.player.stats.max_stamina()
		await get_tree().physics_frame
		t += get_physics_process_delta_time()
	Input.action_release("attack")
	return ok


func _until(cond: Callable, timeout: float) -> void:
	var t := 0.0
	while t < timeout and not cond.call():
		await get_tree().physics_frame
		t += get_physics_process_delta_time()


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout


func _check(label: String, ok: bool, detail: String) -> void:
	results.append([label, ok, detail])
	print(("  ✓ " if ok else "  ✗ ") + label + ("  (" + detail + ")" if detail != "" else ""))


func _shot(label: String) -> void:
	if out_dir == "":
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/combat_%s.png" % [out_dir, label])
