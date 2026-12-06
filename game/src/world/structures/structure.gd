class_name Structure
extends Interactable
## Élément construit par le joueur : plancher, mur, porte (3 niveaux : bois,
## pierre, métal) ou mobilier (feu de camp, établi, coffres, fourneau, lit,
## récupérateur d'eau). Possède des points de vie : les infectés qui ne peuvent
## pas atteindre le joueur s'en prennent aux murs et aux portes.
##
## Son état complet est sérialisé par to_state() dans Game.zone_state().structures.

signal destroyed

const LAYER := 16   ## couche physique 5 : constructions

var struct_id := ""
## Identifiant unique (synchronisation multijoueur, conservé dans la sauvegarde).
var uid := ""
var def: Dictionary = {}
var tier := 0
var hp := 100.0
var zone: Zone
var storage: Inventory = null
var door_open := false
var water := 0
var water_timer := 0.0   ## minutes de jeu accumulées
var _body: StaticBody3D
var _leaf_pivot: Node3D
var _leaf_body: StaticBody3D
var _light: OmniLight3D
var _cells: Array[Vector3] = []


func setup(id: String, struct_tier: int, owner_zone: Zone, state: Dictionary = {}) -> Structure:
	struct_id = id
	def = Database.get_structure(id)
	tier = clampi(struct_tier, 0, def.get("tiers", [{}]).size() - 1)
	zone = owner_zone
	uid = str(state.get("uid", ""))
	if uid == "":
		uid = NetSync.new_uid()
	hp = float(state.get("hp", max_hp()))
	if def.has("storage"):
		storage = Inventory.new(int(def["storage"]), str(def.get("name", "Coffre")))
		storage.load_array(state.get("items", []))
	door_open = bool(state.get("open", false))
	water = int(state.get("water", 0))
	water_timer = float(state.get("water_timer", 0.0))
	interact_range = 1.6
	return self


func kind() -> String:
	return str(def.get("kind", "furniture"))


## Son de pose (et de réparation) : clouage, pierre posée ou tôle selon le matériau.
static func place_sound(id: String, struct_tier: int) -> String:
	var d := Database.get_structure(id)
	if str(d.get("kind", "furniture")) in ["floor", "wall", "door"]:
		return ["build_wood", "build_stone", "build_metal"][clampi(struct_tier, 0, 2)]
	if id in ["campfire", "furnace"]:
		return "build_stone"
	if id in ["workbench", "chest", "large_chest", "bed"]:
		return "build_wood"
	return "build_place"


func max_hp() -> float:
	var tiers: Array = def.get("tiers", [{"hp": 100}])
	return float(tiers[tier].get("hp", 100))


func tier_name() -> String:
	var tiers: Array = def.get("tiers", [])
	return str(tiers[tier].get("name", "")) if tier < tiers.size() else ""


func display_name() -> String:
	var n := str(def.get("name", struct_id))
	var t := tier_name()
	return n + (" (%s)" % t.to_lower() if t != "" else "")


func _ready() -> void:
	add_to_group("structures")
	if storage:
		Net.sync.register_inventory("s:" + uid, storage, self)
	_build_visual()
	_occupy(true)
	if def.get("light", false):
		_light = OmniLight3D.new()
		_light.light_color = Color("ff9a4a")
		_light.light_energy = 1.6
		_light.omni_range = 7.0
		_light.shadow_enabled = Settings.graphics("shadows") >= 3
		_light.position = Vector3(0, 0.9, 0)
		add_child(_light)
		var fire := Effects.make_fire(1.0 if struct_id == "campfire" else 0.6)
		fire.position = Vector3(0, 0.25, 0) if struct_id == "campfire" else Vector3(0, 0.55, 0.25)
		add_child(fire)
		Audio.attach_loop(self, "loop_fire", 0.0 if struct_id == "campfire" else -4.0, 16.0, fire.position)


func _exit_tree() -> void:
	_occupy(false)
	if storage:
		Net.sync.unregister_inventory("s:" + uid)


func _process(delta: float) -> void:
	if _light:
		_light.light_energy = 1.5 + sin(Time.get_ticks_msec() * 0.011) * 0.15 + sin(Time.get_ticks_msec() * 0.023) * 0.1
	if def.get("water", false) and water < 5:
		water_timer += delta * Game.MINUTES_PER_SECOND
		if water_timer >= 180.0:
			water_timer -= 180.0
			water += 1


func _build_visual() -> void:
	if _visual:
		_visual.queue_free()
	if _body:
		_body.queue_free()
		_body = null
	var model := struct_id
	var variant := tier if kind() in ["floor", "wall", "door"] else 0
	if struct_id == "bed":
		model = "bed"
	_visual = ModelFactory.instantiate(model, variant)
	add_child(_visual)
	match kind():
		"floor":
			pass   # on marche dessus : pas de collision
		"door":
			_body = StaticBody3D.new()
			_body.collision_layer = LAYER
			_body.collision_mask = 0
			for x in [-0.85, 0.85]:
				var cs := CollisionShape3D.new()
				var box := BoxShape3D.new()
				box.size = Vector3(0.3, 2.4, 0.34)
				cs.shape = box
				cs.position = Vector3(x, 1.2, 0)
				_body.add_child(cs)
			add_child(_body)
			if _leaf_pivot:
				_leaf_pivot.queue_free()
			_leaf_pivot = Node3D.new()
			_leaf_pivot.position = Vector3(-0.7, 0, 0)
			add_child(_leaf_pivot)
			var leaf := ModelFactory.instantiate("door_leaf", tier)
			_leaf_pivot.add_child(leaf)
			_leaf_body = StaticBody3D.new()
			_leaf_body.collision_layer = LAYER
			_leaf_body.collision_mask = 0
			var lcs := CollisionShape3D.new()
			var lbox := BoxShape3D.new()
			lbox.size = Vector3(1.4, 2.1, 0.14)
			lcs.shape = lbox
			lcs.position = Vector3(0.7, 1.05, 0)
			_leaf_body.add_child(lcs)
			_leaf_pivot.add_child(_leaf_body)
			_apply_door(false)
		_:
			_body = ModelFactory.add_collision(self, model, variant, LAYER)


## Apparition : l'élément sort de terre (murs, portes, meubles) ou se déplie (planchers).
func play_build_anim() -> void:
	var flat := kind() == "floor"
	for n in [_visual, _leaf_pivot]:
		if n == null or not is_instance_valid(n):
			continue
		var node := n as Node3D
		node.scale = Vector3(0.55, 1.0, 0.55) if flat else Vector3(1.0, 0.04, 1.0)
		node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.3 if flat else 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## Amélioration : léger rebond du nouveau modèle et poussière.
func play_upgrade_anim() -> void:
	for n in [_visual, _leaf_pivot]:
		if n == null or not is_instance_valid(n):
			continue
		var node := n as Node3D
		node.scale = Vector3(1.1, 1.14, 1.1)
		node.create_tween().tween_property(node, "scale", Vector3.ONE, 0.4).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
	if zone:
		Effects.burst(zone.effects_root, global_position + Vector3.UP * 0.6, "dust", 14)


## Cellules de navigation bloquées (les infectés contournent les constructions).
func _occupy(on: bool) -> void:
	if zone == null:
		return
	if kind() == "floor":
		# Pas de collision, mais le son des pas change sur un plancher.
		zone.set_floor(position, tier if on else -1)
		return
	if on:
		_cells.clear()
		var basis := Basis(Vector3.UP, rotation.y)
		var ext := Vector2(1.0, 0.2) if kind() in ["wall", "door"] else Vector2(def.get("footprint", [1, 1])[0], def.get("footprint", [1, 1])[1]) * 0.5
		var x := -ext.x + 0.25
		while x <= ext.x:
			var z := -ext.y
			while z <= ext.y:
				_cells.append(position + basis * Vector3(x, 0, z))
				z += 0.5
			x += 0.5
	for c in _cells:
		if kind() == "door" and door_open:
			continue
		zone.set_cell_solid(c, on)


func _apply_door(animate: bool) -> void:
	if _leaf_pivot == null:
		return
	var target := -1.75 if door_open else 0.0
	if animate:
		var tw := create_tween()
		tw.tween_property(_leaf_pivot, "rotation:y", target, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	else:
		_leaf_pivot.rotation.y = target
	_leaf_body.collision_layer = 0 if door_open else LAYER
	for c in _cells:
		zone.set_cell_solid(c, not door_open)


# --- Interactable ------------------------------------------------------------------------

func interaction_radius() -> float:
	match kind():
		"wall", "door":
			return 0.9
		"floor":
			return 0.9
	var fp: Array = def.get("footprint", [1, 1])
	return maxf(float(fp[0]), float(fp[1])) * 0.45


func can_be_targeted() -> bool:
	return kind() != "floor"


func get_title() -> String:
	var t := display_name()
	if hp < max_hp() * 0.999:
		t += "  ·  %d / %d PV" % [ceili(hp), int(max_hp())]
	return t


func get_prompt(_player: Node) -> String:
	match kind():
		"door":
			return "Fermer" if door_open else "Ouvrir"
		"wall":
			return "Gérer ([%s] Construction)" % Settings.action_label("build")
	if storage:
		return "Ouvrir le coffre"
	if def.has("station"):
		return "Fabriquer"
	if def.get("sleep", false):
		return "Dormir"
	if def.get("water", false):
		return "Remplir (%d / 5 bouteilles)" % water if water > 0 else "Pas encore d'eau (%d min)" % int(180.0 - water_timer)
	return ""


func get_action(_player: Node) -> Dictionary:
	if def.get("water", false) and water > 0:
		return {"kind": "timed", "anim": "gather", "duration": 1.0, "sound": "water_fill"}
	return {"kind": "instant"}


func get_block_reason(_player: Node) -> String:
	if def.get("water", false) and water <= 0:
		return "Le récupérateur est vide"
	return ""


func interact(player: Node) -> void:
	match kind():
		"door":
			door_open = not door_open
			_apply_door(true)
			Audio.play_3d("door_open" if door_open else "door_close", global_position + Vector3.UP, -3.0)
			Net.sync.struct_changed(self)
			return
		"wall":
			Events.ui_request.emit("build")
			return
	if storage:
		Audio.play_3d("chest_open", global_position, -4.0)
		Events.container_opened.emit(storage, str(def.get("name", "Coffre")))
	elif def.has("station"):
		Events.ui_request.emit("crafting")
	elif def.get("sleep", false):
		Events.ui_request.emit("sleep")
	elif def.get("water", false) and water > 0:
		player.receive_items("clean_water", water)
		water = 0
		Audio.play("water_fill", -3.0)
		Net.sync.struct_changed(self)


func station_id() -> String:
	return str(def.get("station", ""))


func warmth_radius() -> float:
	return float(def.get("warmth", 0.0))


# --- Dégâts, amélioration, démontage ----------------------------------------------

func take_damage(amount: float, _source: Node = null) -> void:
	hp -= amount
	shake_visual(0.6)
	Effects.burst(zone.effects_root if zone else get_parent(), global_position + Vector3.UP * 1.0, "wood" if tier == 0 else ("stone" if tier == 1 else "sparks"), 5)
	Audio.play_3d("struct_hit_%d" % tier, global_position, -2.0)
	if hp <= 0.0:
		_destroy()
	else:
		Net.sync.struct_changed(self)


func _destroy() -> void:
	Audio.play_3d("struct_break", global_position, 0.0)
	Effects.burst(zone.effects_root if zone else get_parent(), global_position + Vector3.UP, "dust", 18)
	if storage and not storage.is_empty():
		var items: Array = []
		for s in storage.slots:
			if s != null:
				items.append(s)
		if Game.world is GameWorld and Game.world.zone == zone:
			Game.world.spawn_bag(global_position, items)
	Net.sync.struct_removed(self, true)
	destroyed.emit()
	Events.notify.emit("%s a été détruit !" % display_name(), "bad")
	queue_free()


## Démontage par le joueur (les ressources rendues sont gérées par l'écran de construction).
func dismantle() -> void:
	Net.sync.struct_removed(self, false)
	queue_free()


## Retrait décidé par un autre joueur (destruction par les infectés ou démontage).
func remove_by_network(was_destroyed: bool) -> void:
	if was_destroyed:
		Audio.play_3d("struct_break", global_position, 0.0)
		Effects.burst(zone.effects_root if zone else get_parent(), global_position + Vector3.UP, "dust", 18)
		Events.notify.emit("%s a été détruit !" % display_name(), "bad")
		destroyed.emit()
	queue_free()


## État reçu d'un autre joueur (niveau, PV, porte, eau). Le contenu des coffres
## est synchronisé à part (inventaire partagé).
func apply_net_state(d: Dictionary) -> void:
	var new_tier := clampi(int(d.get("tier", tier)), 0, def.get("tiers", [{}]).size() - 1)
	var new_hp := float(d.get("hp", hp))
	if new_hp < hp - 0.5:
		shake_visual(0.6)
	if new_tier != tier:
		tier = new_tier
		_occupy(false)
		_build_visual()
		_occupy(true)
		if _highlighted:
			_highlighted = false
			set_highlight(true)
		play_upgrade_anim()
	hp = new_hp
	if kind() == "door":
		var open := bool(d.get("open", door_open))
		if open != door_open:
			door_open = open
			_apply_door(true)
			Audio.play_3d("door_open" if door_open else "door_close", global_position + Vector3.UP, -3.0)
	if def.get("water", false):
		water = int(d.get("water", water))
		water_timer = float(d.get("water_timer", water_timer))


func upgrade_cost() -> Array:
	var tiers: Array = def.get("tiers", [])
	if tier + 1 >= tiers.size():
		return []
	return tiers[tier + 1].get("cost", [])


func can_upgrade() -> bool:
	return tier + 1 < def.get("tiers", []).size()


func upgrade() -> void:
	var ratio := hp / max_hp()
	tier += 1
	hp = max_hp() * maxf(ratio, 0.5)
	_occupy(false)
	_build_visual()
	_occupy(true)
	if _highlighted:
		_highlighted = false
		set_highlight(true)
	play_upgrade_anim()
	Net.sync.struct_changed(self)


## Coût de réparation : un tiers du coût du niveau actuel, proportionnel aux dégâts.
func repair_cost() -> Array:
	var missing := 1.0 - hp / max_hp()
	if missing <= 0.01:
		return []
	var out: Array = []
	var tiers: Array = def.get("tiers", [])
	for c in tiers[tier].get("cost", []):
		out.append({"id": c["id"], "count": maxi(1, ceili(int(c["count"]) * missing * 0.5))})
	return out


func repair() -> void:
	hp = max_hp()
	Net.sync.struct_changed(self)


## Ressources rendues au démontage (la moitié du coût total investi).
func refund() -> Array:
	var totals: Dictionary = {}
	var tiers: Array = def.get("tiers", [])
	for t in tier + 1:
		for c in tiers[t].get("cost", []):
			totals[c["id"]] = int(totals.get(c["id"], 0)) + int(c["count"])
	var out: Array = []
	for id in totals:
		var n := int(floor(totals[id] * 0.5 * hp / max_hp()))
		if n > 0:
			out.append({"id": id, "count": n})
	if kind() == "furniture":
		var kit := _kit_item()
		if kit != "" and hp >= max_hp() * 0.5:
			out.append({"id": kit, "count": 1})
	return out


func _kit_item() -> String:
	for id in Database.items:
		var d: ItemDef = Database.items[id]
		if d.is_placeable() and str(d.place.get("structure", "")) == struct_id:
			return id
	return ""


func to_state() -> Dictionary:
	var d := {
		"id": struct_id,
		"uid": uid,
		"tier": tier,
		"pos": [snappedf(position.x, 0.01), snappedf(position.z, 0.01)],
		"rot": snappedf(rotation.y, 0.001),
		"hp": hp,
	}
	if storage:
		d["items"] = storage.to_array()
	if kind() == "door":
		d["open"] = door_open
	if def.get("water", false):
		d["water"] = water
		d["water_timer"] = water_timer
	return d


static func from_state(d: Dictionary, owner_zone: Zone) -> Structure:
	var s := Structure.new()
	s.setup(str(d.get("id", "")), int(d.get("tier", 0)), owner_zone, d)
	var p: Array = d.get("pos", [0, 0])
	s.position = Vector3(float(p[0]), 0, float(p[1]))
	s.rotation.y = float(d.get("rot", 0.0))
	return s
