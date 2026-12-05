extends Node
## Parcours sonore enregistré : la sortie du bus principal est capturée pendant
## une promenade (étang et oiseaux le jour, pas sur l'herbe, sur un plancher en bois
## puis en métal, nuit avec grillons et chouette, rue de la ville, horde qui approche,
## tirs au fusil à pompe et rechargement). Produit
## sound_tour.wav et sound_tour.txt (horodatage des étapes) pour analyse.
## Usage : xvfb-run godot --path . res://tests/sound_tour.tscn -- <dossier>

var out := ""
var world: GameWorld
var _record: AudioEffectRecord
var _t0 := 0
var _log: PackedStringArray = []


func _ready() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://sound"
	DirAccess.make_dir_recursive_absolute(out)
	_record = AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, _record)
	Game.new_game(6, "survival")
	Game.world_minutes = (10.0 - Game.START_HOUR) * 60.0
	Settings.set_value("audio", "master", 1.0)
	world = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(world)
	await _wait(2.0)
	_clear_enemies()
	var player := world.player
	# Rangées de planchers (bois puis métal) dans la clairière du point d'arrivée, sans obstacle.
	var base := world.zone.spawn_point + Vector3(-2, 0, -1.5)
	for i in 3:
		for tier_row in [[0, 0.0], [2, 3.0]]:
			var s := Structure.new().setup("floor", int(tier_row[0]), world.zone)
			s.position = base + Vector3(i * 2.0, 0, float(tier_row[1]))
			world.zone.structures_root.add_child(s)
	_quiet_director()
	_record.set_recording_active(true)
	_t0 = Time.get_ticks_msec()

	# 1. Bord de l'étang, en plein jour : fond de forêt, clapotis, oiseaux.
	var pond: Node3D = null
	for c in world.zone.get_children():
		if c is WaterSource:
			pond = c
	if pond:
		player.global_position = pond.global_position + Vector3((pond as WaterSource).radius + 1.0, 0, 0)
	_mark("étang, jour (%s)" % world.zone.footstep_surface(player.global_position))
	for ev in ["bird", "woodpecker", "bird"]:
		await _wait(1.6)
		_force(ev)
	await _wait(2.0)

	# 2. Marche sur l'herbe, puis sur un plancher en bois et en métal (6 m chacun).
	for row in [-3.0, 0.0, 3.0]:
		player.global_position = base + Vector3(-1.4, 0, row)
		await _wait(0.3)
		_mark("marche, %s" % world.zone.footstep_surface(base + Vector3(1, 0, row)))
		await _walk("move_right", 1.4)

	# 3. La nuit tombe (saut de 13 h), retour à l'étang : grillons, chouette, grenouilles.
	Game.world_minutes += fposmod(23.0 - Game.hour(), 24.0) * 60.0
	if pond:
		player.global_position = pond.global_position + Vector3((pond as WaterSource).radius + 1.0, 0, 0)
	_mark("nuit")
	for ev in ["owl", "frog", "branch", "frog", "owl"]:
		await _wait(1.8)
		_force(ev)
	await _wait(2.0)

	# 4. La ville, de jour : vent dans les ruines, pas sur la chaussée.
	Game.world_minutes += fposmod(11.0 - Game.hour(), 24.0) * 60.0
	world.load_zone("town")
	await _wait(0.5)
	_clear_enemies()
	_quiet_director()
	world.player.global_position = Vector3(0, 0, 10)
	_mark("%s, %s" % [world.zone.zone_id, world.zone.footstep_surface(world.player.global_position)])
	await _walk("move_forward", 2.5)
	for ev in ["shutter", "creak_wood", "debris", "glass"]:
		_force(ev)
		await _wait(1.6)

	# 5. Une horde approche (pas traînés, pas lourds du colosse, pattes des loups),
	#    deux tirs au fusil à pompe (pompe, douilles) puis rechargement.
	var me := world.player
	Game.player.give("shotgun", 1)
	Game.player.give("ammo_shells", 12)
	for i in PlayerData.HOTBAR_SIZE:
		var st := Game.player.inventory.get_slot(i)
		if st and st.id == "shotgun":
			me.select_hotbar(i)
	# Arme donnée chargée : le premier appui tire (sinon clic à vide puis rechargement).
	var held := Game.player.held_stack()
	if held:
		held.ammo = int(held.def().weapon.get("mag", 6))
	var horde: Array = []
	var n := 0
	for spec in [["walker", Vector3(-6, 0, -12)], ["walker", Vector3(5, 0, -13)], ["walker", Vector3(0, 0, -15)],
			["brute", Vector3(-3, 0, -16)], ["wolf", Vector3(8, 0, -18)], ["wolf", Vector3(-9, 0, -18)]]:
		n += 1
		horde.append(world._spawn_enemy({"id": spec[0], "pos": me.global_position + spec[1], "key": "tour_%d" % n, "night": false}))
	me.emit_noise(40.0)
	_mark("horde en approche")
	await _wait(3.0)
	var cam := world.camera_rig.camera
	for shot in 2:
		var target: Node3D = null
		for e in horde:
			if is_instance_valid(e) and e.is_alive() and (target == null or e.global_position.distance_to(me.global_position) < target.global_position.distance_to(me.global_position)):
				target = e
		if target:
			get_viewport().warp_mouse(cam.unproject_position(target.global_position + Vector3.UP * 0.9))
		_mark("  tir %d" % (shot + 1))
		Input.action_press("attack")
		await _wait(0.15)
		Input.action_release("attack")
		Game.player.stats.health = Game.player.stats.max_health
		await _wait(1.1)
	_mark("rechargement")
	me.start_reload()
	await _wait(2.9)
	for e in horde:
		if is_instance_valid(e):
			e.queue_free()

	_record.set_recording_active(false)
	var wav := _record.get_recording()
	var ok := wav != null and wav.data.size() > 0
	if ok:
		wav.save_to_wav(out.path_join("sound_tour.wav"))
	var f := FileAccess.open(out.path_join("sound_tour.txt"), FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_log) + "\n")
	print("\n".join(_log))
	print("Enregistrement : %s (%d octets, %d Hz, stéréo %s)" % ["ok" if ok else "VIDE", wav.data.size() if wav else 0, wav.mix_rate if wav else 0, wav.stereo if wav else false])
	get_tree().quit(0 if ok else 1)


func _force(ev: String) -> void:
	var e: Dictionary = AmbienceDirector.EVENTS[ev]
	var pos: Variant = world.ambience._event_position(e)
	if pos != null:
		Audio.play_ambient_3d(str(e["sound"]), pos, float(e.get("db", -8.0)))
		_mark("  événement %s" % ev)
	else:
		_mark("  événement %s : aucun ancrage à portée" % ev)


## Les événements d'ambiance ne partent qu'à la demande : mesures sans recouvrement.
func _quiet_director() -> void:
	world.ambience._interval = Vector2(9999, 9999)
	world.ambience._timer = 9999.0


func _walk(action: String, seconds: float) -> void:
	var p0 := world.player.global_position
	Input.action_press(action)
	await _wait(seconds)
	Input.action_release(action)
	await _wait(0.4)
	_mark("  %.1f m parcourus" % world.player.global_position.distance_to(p0))


func _clear_enemies() -> void:
	for e in world.zone.enemies_root.get_children():
		e.queue_free()


func _mark(text: String) -> void:
	_log.append("%6.2f s  %s" % [(Time.get_ticks_msec() - _t0) / 1000.0, text])


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
