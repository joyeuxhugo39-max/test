class_name BuildController
extends Node3D
## Mode placement : un fantôme suit la souris (grille de 2 m pour planchers,
## murs et portes ; pas de 0,5 m pour le mobilier), vert si l'emplacement est
## valide. Clic gauche : construire ; R : pivoter ; clic droit / Échap : quitter.
## La construction n'est permise que dans la zone constructible du refuge.
## Autour du curseur, une grille au sol montre les cases de 2 m et l'emprise de
## l'élément (verte ou rouge) ; le fantôme glisse et pivote en douceur d'une
## position à l'autre, l'élément construit sort de terre (Structure.play_build_anim).

const GRID := 2.0
const MAX_DIST := 9.0
## Vitesse de rattrapage du fantôme (plus grand = plus vif).
const GHOST_FOLLOW := 22.0

var active := false
var struct_id := ""
var tier := 0
var kit_inventory: Inventory = null
var kit_item := ""
var rot_steps := 0
var _ghost: Node3D
var _valid := false
var _reason := ""
var _label: Label3D
var _area_marker: MeshInstance3D
var _grid: MeshInstance3D
## Emplacement visé (le fantôme le rejoint en douceur).
var _target := Transform3D.IDENTITY
var _snap_ghost := true
var _pulse := 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE


## Commence le placement d'un élément de structure (payé en ressources).
func start_piece(id: String) -> void:
	_begin(id)
	kit_inventory = null
	kit_item = ""


## Commence le placement d'un meuble depuis un kit de l'inventaire.
func start_kit(inv: Inventory, slot: int) -> void:
	var s := inv.get_slot(slot)
	if s == null or not s.def().is_placeable():
		return
	_begin(str(s.def().place.get("structure", "")))
	kit_inventory = inv
	kit_item = s.id


func _begin(id: String) -> void:
	stop()
	var world: GameWorld = Game.world
	if world == null or world.zone == null:
		return
	if world.zone.build_area == Rect2():
		Events.notify.emit("On ne peut construire qu'au refuge.", "warn")
		return
	struct_id = id
	tier = 0
	active = true
	var def := Database.get_structure(id)
	var kind := str(def.get("kind", "furniture"))
	var variant := 0 if kind in ["floor", "wall", "door"] else 0
	_ghost = Node3D.new()
	add_child(_ghost)
	var vis := ModelFactory.instantiate(id, variant, false)
	_ghost.add_child(vis)
	if kind == "door":
		var leaf := ModelFactory.instantiate("door_leaf", 0, false)
		leaf.position = Vector3(-0.7, 0, 0)
		_ghost.add_child(leaf)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.no_depth_test = true
	_label.font = UITheme.font_bold
	_label.font_size = 42
	_label.outline_size = 10
	_label.pixel_size = 0.005
	_label.position = Vector3(0, 3.0, 0)
	_ghost.add_child(_label)
	_show_area(world.zone.build_area)
	_show_grid(world.zone.build_area)
	_snap_ghost = true
	world.player.build_mode = true
	Events.notify.emit("Clic gauche : construire  ·  %s : pivoter  ·  Clic droit : terminer" % Settings.action_label("rotate"), "info")


func stop() -> void:
	if _ghost:
		_ghost.queue_free()
		_ghost = null
	if _area_marker:
		_area_marker.queue_free()
		_area_marker = null
	if _grid:
		_grid.queue_free()
		_grid = null
	if active and Game.world and Game.world.player:
		# Laisse passer le clic qui a fermé le mode avant de réautoriser l'attaque.
		var p: Player = Game.world.player
		get_tree().create_timer(0.2).timeout.connect(func() -> void:
			if is_instance_valid(p) and not active:
				p.build_mode = false)
	active = false


func _show_area(area: Rect2) -> void:
	_area_marker = MeshInstance3D.new()
	var im := ImmediateMesh.new()
	im.surface_begin(Mesh.PRIMITIVE_LINE_STRIP)
	var y := 0.06
	for p in [area.position, Vector2(area.end.x, area.position.y), area.end, Vector2(area.position.x, area.end.y), area.position]:
		im.surface_add_vertex(Vector3(p.x, y, p.y))
	im.surface_end()
	_area_marker.mesh = im
	_area_marker.material_override = Materials.unshaded(Color(0.95, 0.7, 0.3, 0.8))
	add_child(_area_marker)


func _show_grid(area: Rect2) -> void:
	_grid = MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(18, 18)
	_grid.mesh = plane
	_grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var mat := Materials.build_grid()
	mat.set_shader_parameter("area_min", area.position)
	mat.set_shader_parameter("area_max", area.end)
	_grid.material_override = mat
	add_child(_grid)


func _physics_process(_delta: float) -> void:
	if not active or _ghost == null:
		return
	var world: GameWorld = Game.world
	if world == null or world.player.is_dead():
		stop()
		return
	var mouse := world.camera_rig.mouse_ground_point(0.0)
	var t := _snap(mouse)
	_target = t
	if _snap_ghost:
		_snap_ghost = false
		_ghost.transform = t
	_reason = _check(t, world)
	_valid = _reason == ""
	_apply_ghost_material()
	var cost := _cost_text()
	_label.text = (cost if _valid else _reason)
	_label.modulate = Color("c8f0a0") if _valid else Color("ff9a8a")
	if _grid:
		_grid.position = Vector3(snappedf(mouse.x, GRID), 0.22, snappedf(mouse.z, GRID))
		var mat := _grid.material_override as ShaderMaterial
		mat.set_shader_parameter("cursor", Vector2(t.origin.x, t.origin.z))
		mat.set_shader_parameter("cell_rect", _footprint_rect(t))
		mat.set_shader_parameter("cell_color", Color(0.45, 0.95, 0.4, 0.28) if _valid else Color(0.95, 0.3, 0.22, 0.3))


## Le fantôme rejoint l'emplacement visé (glissement et rotation lissés).
func _process(delta: float) -> void:
	if not active or _ghost == null:
		return
	var k := 1.0 - exp(-GHOST_FOLLOW * delta)
	if _ghost.position.distance_to(_target.origin) > 8.0:
		_ghost.transform = _target
	else:
		_ghost.position = _ghost.position.lerp(_target.origin, k)
		var q := _ghost.basis.get_rotation_quaternion().slerp(_target.basis.get_rotation_quaternion(), k)
		_ghost.basis = Basis(q)
	_pulse = fmod(_pulse + delta * 2.2, TAU)
	if _grid:
		(_grid.material_override as ShaderMaterial).set_shader_parameter("pulse", 0.5 + 0.5 * sin(_pulse))


## Emprise au sol de l'élément visé : (x min, z min, x max, z max).
func _footprint_rect(t: Transform3D) -> Vector4:
	var half := Vector2(GRID * 0.5, GRID * 0.5)
	match _kind():
		"floor":
			pass
		"wall", "door":
			var along_x := absf(t.basis.x.x) > 0.5
			half = Vector2(GRID * 0.5, 0.16) if along_x else Vector2(0.16, GRID * 0.5)
		_:
			var fp: Array = Database.get_structure(struct_id).get("footprint", [1, 1])
			half = Vector2(float(fp[0]), float(fp[1])) * 0.5
			if rot_steps % 2 == 1:
				half = Vector2(half.y, half.x)
	var o := t.origin
	return Vector4(o.x - half.x, o.z - half.y, o.x + half.x, o.z + half.y)


func _kind() -> String:
	return str(Database.get_structure(struct_id).get("kind", "furniture"))


## Calage sur la grille. Murs et portes se placent sur les bords des cases.
func _snap(p: Vector3) -> Transform3D:
	var kind := _kind()
	var basis := Basis(Vector3.UP, rot_steps * PI * 0.5)
	match kind:
		"floor":
			return Transform3D(Basis.IDENTITY, Vector3(floorf(p.x / GRID) * GRID + GRID * 0.5, 0, floorf(p.z / GRID) * GRID + GRID * 0.5))
		"wall", "door":
			var cx := floorf(p.x / GRID) * GRID + GRID * 0.5
			var cz := floorf(p.z / GRID) * GRID + GRID * 0.5
			var lx := p.x - cx
			var lz := p.z - cz
			if absf(lx) > absf(lz):
				# bord vertical (mur orienté nord-sud)
				return Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(cx + signf(lx) * GRID * 0.5, 0, cz))
			return Transform3D(Basis.IDENTITY, Vector3(cx, 0, cz + signf(lz) * GRID * 0.5))
	return Transform3D(basis, Vector3(snappedf(p.x, 0.5), 0, snappedf(p.z, 0.5)))


func _check(t: Transform3D, world: GameWorld) -> String:
	var zone := world.zone
	var pos := t.origin
	var area := zone.build_area.grow(0.05)
	if not area.has_point(Vector2(pos.x, pos.z)):
		return "Hors de la zone constructible"
	if pos.distance_to(world.player.global_position) > MAX_DIST:
		return "Trop loin"
	var kind := _kind()
	for s in zone.structures_root.get_children():
		var st := s as Structure
		if st == null or st.is_queued_for_deletion():
			continue
		var same_kind := st.kind() == kind or (st.kind() in ["wall", "door"] and kind in ["wall", "door"])
		if same_kind and kind != "furniture" and st.position.distance_to(pos) < 0.3:
			return "Emplacement déjà occupé"
	if kind == "floor":
		return _cost_reason()
	# Collision avec le décor, les constructions et le joueur.
	var shape := BoxShape3D.new()
	var def := Database.get_structure(struct_id)
	if kind in ["wall", "door"]:
		# Plus court que le mur réel : deux murs qui se rejoignent en angle ne se gênent pas.
		shape.size = Vector3(1.5, 2.0, 0.24)
	else:
		var fp: Array = def.get("footprint", [1, 1])
		shape.size = Vector3(float(fp[0]) - 0.1, 1.0, float(fp[1]) - 0.1)
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = shape
	q.transform = Transform3D(t.basis, pos + Vector3.UP * (shape.size.y * 0.5 + 0.05))
	q.collision_mask = 1 | 2 | 4 | 16
	var hits := get_world_3d().direct_space_state.intersect_shape(q, 4)
	for h in hits:
		var col: Object = h["collider"]
		if col is StaticBody3D and (col as Node).get_parent() is Structure and (col as Node).get_parent().kind() == "floor":
			continue
		if col == world.player:
			return "Vous gênez le passage"
		return "Emplacement obstrué"
	return _cost_reason()


func _cost_reason() -> String:
	if kit_item != "":
		return "" if Game.player.inventory.count_item(kit_item) > 0 else "Plus de kit dans l'inventaire"
	var def := Database.get_structure(struct_id)
	if Game.player.progression.level < int(def.get("level", 1)):
		return "Niveau %d requis" % int(def.get("level", 1))
	var cost: Array = def["tiers"][0].get("cost", [])
	if not Game.player.inventory.has_all(cost):
		return "Ressources insuffisantes"
	return ""


func _cost_text() -> String:
	if kit_item != "":
		return Database.item_name(kit_item)
	var parts := PackedStringArray()
	for c in Database.get_structure(struct_id)["tiers"][0].get("cost", []):
		parts.append("%d %s" % [int(c["count"]), Database.item_name(str(c["id"]))])
	return ", ".join(parts)


func _apply_ghost_material() -> void:
	var mat := Materials.ghost(_valid)
	for mi in _ghost.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_override = mat


func _unhandled_input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("pause") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT):
		stop()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("rotate"):
		rot_steps = (rot_steps + 1) % 4
		Audio.ui("ui_click")
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		get_viewport().set_input_as_handled()
		_place()


func _place() -> void:
	if not _valid:
		Events.notify.emit(_reason, "warn")
		Audio.ui("ui_error")
		return
	var world: GameWorld = Game.world
	var inv := Game.player.inventory
	if kit_item != "":
		inv.remove_item(kit_item, 1)
	else:
		inv.remove_all(Database.get_structure(struct_id)["tiers"][0].get("cost", []))
	var s := Structure.new().setup(struct_id, 0, world.zone)
	s.position = _target.origin
	s.basis = _target.basis
	world.zone.structures_root.add_child(s)
	s.play_build_anim()
	Net.sync.struct_added(s)
	Effects.burst(world.zone.effects_root, s.position + Vector3.UP * 0.4, "dust", 10)
	Audio.play_3d(Structure.place_sound(struct_id, 0), s.position, 0.0, 0.04)
	Game.add_xp(4, "Construction")
	world.player.emit_noise(8.0)
	if kit_item != "" and inv.count_item(kit_item) <= 0:
		stop()
