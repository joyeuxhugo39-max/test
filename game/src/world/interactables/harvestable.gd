class_name Harvestable
extends Interactable
## Ressource récoltable : arbre, rocher, filon, buisson, orties, ferraille...
##
## Définie dans data/resources.json. Chaque coup (animation du joueur) retire
## des points de « solidité » et donne des objets ; épuisée, la ressource laisse
## une souche / des débris puis repousse après `respawn_hours` heures de jeu.

const DEPLETED_MODEL := {
	"pine": "stump", "birch": "stump", "dead_tree": "stump", "rock": "rubble", "ore": "rubble", "ore_rich": "rubble",
}

var res_id := ""
var res_def: Dictionary = {}
var key := ""
var zone: Zone
var hits_left := 1.0
var depleted := false
var model_variant := 0
var _body: StaticBody3D
var _depleted_visual: Node3D


func setup(id: String, state_key: String, owner_zone: Zone, variant: int) -> void:
	res_id = id
	res_def = Database.get_resource_def(id)
	key = state_key
	zone = owner_zone
	model_variant = variant
	name = "%s_%s" % [id, key]
	interact_range = 1.4
	hits_left = float(res_def.get("hits", 1))


func _ready() -> void:
	var respawn_at := float(zone.state["harvested"].get(key, -1.0))
	if respawn_at > Game.world_minutes:
		_set_depleted(false)
	else:
		zone.state["harvested"].erase(key)
		_spawn_full()


func _spawn_full() -> void:
	depleted = false
	hits_left = float(res_def.get("hits", 1))
	if _depleted_visual:
		_depleted_visual.queue_free()
		_depleted_visual = null
	var model := str(res_def.get("model", "rock"))
	_visual = ModelFactory.instantiate(model, model_variant)
	add_child(_visual)
	_body = ModelFactory.add_collision(self, model, model_variant)
	visible = true


func _set_depleted(animate: bool) -> void:
	depleted = true
	var model := str(res_def.get("model", ""))
	if _body:
		_body.queue_free()
		_body = null
	var old_visual := _visual
	_visual = null
	if old_visual:
		if animate and DEPLETED_MODEL.has(model) and not model in ["rock", "ore", "ore_rich"]:
			_fall_tree(old_visual)
		else:
			old_visual.queue_free()
	if DEPLETED_MODEL.has(model):
		var dm: String = DEPLETED_MODEL[model]
		_depleted_visual = ModelFactory.instantiate(dm, model_variant)
		add_child(_depleted_visual)
		if dm == "stump":
			_body = ModelFactory.add_collision(self, dm, model_variant)
	elif model in ["berry_bush", "fiber_plant", "mushrooms", "herbs"]:
		# Plante cueillie : version clairsemée
		_depleted_visual = ModelFactory.instantiate(model, 1)
		add_child(_depleted_visual)


func _fall_tree(tree: Node3D) -> void:
	var player_pos: Vector3 = Game.world.player.global_position if Game.world and Game.world.player else global_position + Vector3.BACK
	var away: Vector3 = global_position - player_pos
	away.y = 0
	if away.length() < 0.1:
		away = Vector3.FORWARD
	away = away.normalized()
	var axis := Vector3.UP.cross(away).normalized()
	var start := tree.transform
	var fall := func(t: float) -> void:
		tree.transform = Transform3D(Basis(axis, t * t * deg_to_rad(88.0)), Vector3.ZERO) * start
	var landed := func() -> void:
		Audio.play_3d("tree_fall", global_position, 0.0)
		Effects.burst(zone.effects_root, global_position + away * 3.0 + Vector3.UP * 0.3, "leaves", 30)
		Events.camera_shake.emit(0.25)
	var tw := create_tween()
	tw.tween_method(fall, 0.0, 1.0, 1.1)
	tw.tween_callback(landed)
	tw.tween_property(tree, "scale", Vector3(1, 0.01, 1), 0.6).set_delay(0.6)
	tw.tween_callback(tree.queue_free)


func check_respawn() -> void:
	if not depleted:
		return
	var respawn_at := float(zone.state["harvested"].get(key, -1.0))
	if Game.world_minutes >= respawn_at:
		zone.state["harvested"].erase(key)
		_spawn_full()
		_visual.scale = Vector3.ONE * 0.05
		create_tween().tween_property(_visual, "scale", Vector3.ONE, 1.5).set_trans(Tween.TRANS_BACK)


# --- Interaction -----------------------------------------------------------------

func can_be_targeted() -> bool:
	return not depleted


func interaction_radius() -> float:
	return float(res_def.get("radius", 0.5))


func get_title() -> String:
	return str(res_def.get("name", res_id))


func required_tool() -> String:
	return str(res_def.get("tool", ""))


func get_prompt(player: Node) -> String:
	var verb := str(res_def.get("verb", "Récolter"))
	var tool_kind := required_tool()
	if tool_kind != "":
		var tool: ItemStack = player.find_tool(tool_kind, int(res_def.get("tier", 1)))
		if tool:
			return "%s (%s)" % [verb, tool.def().name]
	return verb


func get_block_reason(player: Node) -> String:
	if depleted:
		return "Épuisé"
	var tool_kind := required_tool()
	if tool_kind != "" and player.find_tool(tool_kind, int(res_def.get("tier", 1))) == null:
		return "Nécessite : %s" % ("une hache" if tool_kind == "axe" else ("une pioche" if tool_kind == "pickaxe" else tool_kind))
	return ""


func get_action(player: Node) -> Dictionary:
	var tool_kind := required_tool()
	var tool: ItemStack = player.find_tool(tool_kind, int(res_def.get("tier", 1))) if tool_kind != "" else null
	var duration := 0.95 if tool_kind != "" else 0.8
	if tool:
		duration = maxf(0.55, float(tool.def().weapon.get("cooldown", 0.9)) * 1.05)
	return {"kind": "harvest", "anim": str(res_def.get("anim", "gather")), "duration": duration, "tool": tool}


func on_harvest_hit(player: Node, tool: ItemStack) -> bool:
	if depleted:
		return false
	var rng := Game.rng
	var power := 1.0
	if tool and tool.def().is_tool():
		power += 0.5 * maxi(0, int(tool.def().tool.get("tier", 1)) - int(res_def.get("tier", 1)))
	hits_left -= power
	var data: PlayerData = Game.player
	var bonus_chance := data.progression.bonus("harvest_yield")
	var first := true
	for y in res_def.get("yield", []):
		var count := _roll(y, rng)
		if first and count > 0 and rng.randf() < bonus_chance:
			count += 1
		first = false
		if count > 0:
			player.receive_items(str(y["id"]), count)
	Game.add_xp(int(res_def.get("xp", 1)), "")
	data.counters["harvested"] = int(data.counters.get("harvested", 0)) + 1
	var sound := str(res_def.get("sound", "gather_leaves"))
	Audio.play_3d(sound, global_position + Vector3.UP, -2.0)
	player.emit_noise(float(res_def.get("noise", 5)))
	var model := str(res_def.get("model", ""))
	var kind := "wood" if model in ["pine", "birch", "dead_tree"] else ("stone" if model in ["rock", "ore"] else ("sparks" if model in ["scrap_pile", "electronics_pile"] else "leaves"))
	Effects.burst(zone.effects_root, interaction_point() + Vector3.UP * 0.9, kind, 12)
	shake_visual(1.0)
	if hits_left <= 0.0:
		for y in res_def.get("final_yield", []):
			var count := _roll(y, rng)
			if count > 0:
				player.receive_items(str(y["id"]), count)
		zone.state["harvested"][key] = Game.world_minutes + float(res_def.get("respawn_hours", 24)) * 60.0
		_set_depleted(true)
		Net.sync.res_hit(self)
		return false
	Net.sync.res_hit(self)
	return true


## Coup porté par un autre joueur : même effet visuel, sans butin.
func apply_remote_hit(left: float, respawn_at: float) -> void:
	if depleted:
		return
	var model := str(res_def.get("model", ""))
	var kind := "wood" if model in ["pine", "birch", "dead_tree"] else ("stone" if model in ["rock", "ore"] else ("sparks" if model in ["scrap_pile", "electronics_pile"] else "leaves"))
	Effects.burst(zone.effects_root, interaction_point() + Vector3.UP * 0.9, kind, 8)
	Audio.play_3d(str(res_def.get("sound", "gather_leaves")), global_position + Vector3.UP, -5.0)
	if respawn_at >= 0.0:
		zone.state["harvested"][key] = respawn_at
		hits_left = 0.0
		_set_depleted(true)
	else:
		hits_left = left
		shake_visual(0.8)


func _roll(entry: Dictionary, rng: RandomNumberGenerator) -> int:
	var c: Variant = entry.get("count", 1)
	if c is Array:
		return rng.randi_range(int(c[0]), int(c[1]))
	return int(c)
