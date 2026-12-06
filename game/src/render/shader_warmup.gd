class_name ShaderWarmup
extends RefCounted
## Préchauffage des shaders, derrière l'écran noir d'un chargement de zone.
##
## Le rendu Compatibilité (WebGL 2) compile une variante de shader la première fois
## qu'un objet est éclairé par une lampe ponctuelle (éclair de bouche, feu), par un
## projecteur (lampe torche), par une lampe qui projette des ombres, ou qu'un effet
## apparaît pour la première fois. Dans le navigateur, chaque compilation peut figer
## l'image plusieurs centaines de millisecondes. On provoque ces compilations pendant
## que l'écran est noir : tout ce qui est visible reçoit chaque combinaison de
## lumières, et un exemplaire de chaque effet est affiché.

## Combinaisons de lumières : [ponctuelle, projecteur, ombres de la ponctuelle, ombres du projecteur].
const LIGHT_SETUPS := [
	[true, false, false, false],
	[false, true, false, false],
	[true, true, false, false],
	[false, true, false, true],
	[true, true, false, true],
	[true, false, true, false],
]


## Lance le préchauffage (quelques images). `world` doit avoir chargé sa zone.
static func run(world: GameWorld) -> void:
	if world == null or world.zone == null or world.player == null or DisplayServer.get_name() == "headless":
		return
	var tree := world.get_tree()
	var center := world.player.global_position
	var root := Node3D.new()
	root.name = "PrechauffageShaders"
	world.add_child(root)
	_material_samples(world, root, center)
	_effect_samples(root, center)
	var omni := OmniLight3D.new()
	omni.omni_range = 40.0
	omni.light_energy = 0.5
	root.add_child(omni)
	omni.global_position = center + Vector3(0, 3.0, 0)
	var spot := SpotLight3D.new()
	spot.spot_range = 60.0
	spot.spot_angle = 70.0
	spot.light_energy = 0.5
	root.add_child(spot)
	var cam := world.get_viewport().get_camera_3d()
	spot.global_position = cam.global_position if cam else center + Vector3(0, 12, 8)
	spot.look_at(center, Vector3.UP)
	var lamp_shadows := Settings.graphics("shadows") >= 3
	var torch_shadows := Settings.graphics("shadows") >= 2
	for setup in LIGHT_SETUPS:
		if (setup[2] and not lamp_shadows) or (setup[3] and not torch_shadows):
			continue
		omni.visible = setup[0]
		spot.visible = setup[1]
		omni.shadow_enabled = setup[2]
		spot.shadow_enabled = setup[3]
		# Deux images : la première soumet le rendu, la seconde garantit qu'il a eu lieu.
		await tree.process_frame
		await tree.process_frame
		if not is_instance_valid(root):
			return
	root.queue_free()


## Un petit objet par shader utilisé dans la scène (zone, personnages), sous le sol au
## pied du joueur : invisible, mais dessiné, donc compilé pour chaque éclairage. Les
## variantes « instanciées » (herbe en MultiMesh) sont distinctes des autres.
static func _material_samples(world: GameWorld, root: Node3D, center: Vector3) -> void:
	var seen := {}
	var box := BoxMesh.new()
	box.size = Vector3(0.3, 0.3, 0.3)
	var i := 0
	for n in world.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g is CPUParticles3D or g is Label3D or not g.is_visible_in_tree():
			continue
		var instanced := g is MultiMeshInstance3D
		var mats: Array[Material] = []
		if g.material_override:
			mats.append(g.material_override)
		elif g is MeshInstance3D and (g as MeshInstance3D).mesh:
			var mi := g as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var m := mi.get_active_material(s)
				if m:
					mats.append(m)
		for m in mats:
			var key := ""
			if m is ShaderMaterial:
				var sh := (m as ShaderMaterial).shader
				key = "s%d" % (sh.get_instance_id() if sh else 0)
			else:
				key = "m%d" % m.get_instance_id()
			key += "_i" if instanced else ""
			if seen.has(key):
				continue
			seen[key] = true
			var sample: GeometryInstance3D
			if instanced:
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.mesh = box
				mm.instance_count = 1
				mm.set_instance_transform(0, Transform3D.IDENTITY)
				var mmi := MultiMeshInstance3D.new()
				mmi.multimesh = mm
				sample = mmi
			else:
				var mi := MeshInstance3D.new()
				mi.mesh = box
				sample = mi
			sample.material_override = m
			root.add_child(sample)
			sample.global_position = center + Vector3((i % 8) * 0.35 - 1.2, -0.6, (i / 8) * 0.35 - 1.2)
			i += 1


## Un exemplaire de chaque effet ponctuel et de chaque matériau d'interface 3D. Ils restent
## affichés pendant tout le préchauffage (les originaux disparaissent en une fraction de
## seconde, avant la fin des combinaisons de lumières sur une machine lente).
static func _effect_samples(root: Node3D, center: Vector3) -> void:
	var p := center + Vector3(0, 1.0, 0)
	for kind in ["blood", "sparks"]:
		var particles := Effects.burst(root, p, kind, 4)
		if particles:
			particles.one_shot = false
			particles.emitting = true
	var tracer := MeshInstance3D.new()
	var tracer_mesh := BoxMesh.new()
	tracer_mesh.size = Vector3(0.025, 0.025, 1.0)
	tracer.mesh = tracer_mesh
	tracer.material_override = Effects._material(Color("ffe0a0"), true)
	root.add_child(tracer)
	tracer.global_position = p
	Effects.blood_splat(root, center)
	var fire := Effects.make_fire()
	root.add_child(fire)
	fire.global_position = center
	var smoke := Effects.make_smoke()
	root.add_child(smoke)
	smoke.global_position = center
	var grid := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2, 2)
	grid.mesh = plane
	grid.material_override = Materials.build_grid()
	root.add_child(grid)
	grid.global_position = center + Vector3(0, 0.05, 0)
	for valid in [true, false]:
		var ghost := MeshInstance3D.new()
		ghost.mesh = BoxMesh.new()
		ghost.material_override = Materials.ghost(valid)
		root.add_child(ghost)
		ghost.global_position = p
	# Zone d'attaque des ennemis dessinée au sol.
	var tele := MeshInstance3D.new()
	tele.mesh = Effects.telegraph_mesh("sector", 2.0, 65.0)
	var tele_mat := ShaderMaterial.new()
	tele_mat.shader = Effects.telegraph_shader()
	tele.material_override = tele_mat
	root.add_child(tele)
	tele.global_position = center + Vector3(0, 0.04, 0)
	for priority in [0, 1]:
		var bar := MeshInstance3D.new()
		var quad := QuadMesh.new()
		quad.size = Vector2(0.5, 0.1)
		bar.mesh = quad
		bar.material_override = Enemy._bar_material(Color(0.7, 0.2, 0.15, 0.85), priority)
		root.add_child(bar)
		bar.global_position = p + Vector3(0, 1.0, 0)
	# Textes flottants et indicateurs d'alerte : même configuration que Effects.float_text.
	var label := Label3D.new()
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.no_depth_test = true
	label.font = UITheme.font_bold
	label.render_priority = 10
	label.text = "0 !"
	label.outline_size = 10
	root.add_child(label)
	label.global_position = p + Vector3(0, 1.4, 0)
