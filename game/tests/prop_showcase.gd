extends Node3D
## Planche de vérification des modèles du décor et de leurs matériaux de surface.
## Usage : xvfb-run godot --path . res://tests/prop_showcase.tscn -- <dossier> [heure]
## Produit props_<n>.png : quatre rangées de modèles sur un sol texturé, vues de près.

const ROWS := [
	[["pine", 0], ["pine", 3], ["birch", 0], ["dead_tree", 0], ["stump", 0], ["rock", 0], ["ore", 0]],
	[["crate", 0], ["military", 0], ["cabinet", 0], ["fridge", 0], ["locker", 0], ["barrel", 0], ["scrap_pile", 0]],
	[["car", 0], ["car", 1], ["machinery", 0], ["hunter_stand", 0], ["tent", 0], ["sandbags", 0], ["concrete_block", 0]],
	[["wall", 0], ["wall", 1], ["wall", 2], ["log_wall", 0], ["brick_wall", 1], ["metal_wall", 0], ["fence", 0]],
	[["fern", 0], ["fern", 1], ["log_fallen", 0], ["watchtower", 0], ["hedgehog", 0], ["barbed_wire", 0], ["tank", 0]],
	[["toxic_barrel", 0], ["toxic_barrel", 1], ["hazard_sign", 0], ["hazard_sign", 1], ["gravel_pile", 0], ["lantern_post", 0], ["bones", 0]],
	[["pine", 1], ["pine", 2], ["berry_bush", 0], ["berry_bush", 1], ["fiber_plant", 0], ["rubble", 0], ["campfire", 0]],
	[["car", 0], ["car", 1], ["car_burnt", 0], ["car", 2], ["car", 3]],
]
const SPACING := Vector2(4.2, 0.0)


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://props"
	DirAccess.make_dir_recursive_absolute(out)
	var dn := DayNight.new()
	dn.forced_hour = float(args[1]) if args.size() > 1 else 10.5
	add_child(dn)
	add_child(_ground())
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	var rows: Array[Node3D] = []
	for r in ROWS.size():
		var row: Array = ROWS[r]
		var holder := Node3D.new()
		add_child(holder)
		rows.append(holder)
		for i in row.size():
			var m := ModelFactory.instantiate(row[i][0], row[i][1])
			holder.add_child(m)
			m.position = Vector3((i - (row.size() - 1) * 0.5) * SPACING.x, 0, 0)
			m.rotation.y = deg_to_rad(20)
	# Joueur fictif loin des modèles : pas d'ajourage des objets hauts.
	RenderingServer.global_shader_parameter_set("player_position", Vector3(0, 0, -100))
	cam.position = Vector3(0, 9.0, 13.0)
	cam.look_at(Vector3(0, 1.2, 0))
	await get_tree().create_timer(0.5).timeout
	for r in ROWS.size():
		for k in rows.size():
			rows[k].visible = k == r
		await get_tree().create_timer(0.3).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/props_%d.png" % [out, r])
	get_tree().quit()


## Sol de la forêt : même matériau que dans les zones.
func _ground() -> MeshInstance3D:
	var splat := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	splat.fill(Color(0, 0, 0, 0))
	for y in 64:
		for x in range(28, 36):
			splat.set_pixel(x, y, Color(1, 0, 0, 0))
	var mat := ShaderMaterial.new()
	mat.shader = Materials.GROUND_SHADER
	mat.set_shader_parameter("splat", ImageTexture.create_from_image(splat))
	mat.set_shader_parameter("noise_tex", Materials.noise_texture())
	mat.set_shader_parameter("albedo_arr", Materials.GROUND_ALBEDO)
	mat.set_shader_parameter("normal_arr", Materials.GROUND_NORMAL)
	mat.set_shader_parameter("zone_size", 64.0)
	var biome: Dictionary = ZoneBuilder.BIOMES["forest"]
	for k in ["grass_a", "grass_b", "dirt", "road", "gravel", "special", "outside"]:
		mat.set_shader_parameter(k, Color(str(biome[k])))
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(64, 64)
	mi.mesh = pm
	mi.material_override = mat
	return mi
