extends Node3D
## Planche de vérification des corps des personnages, vus de près : chaque corps du pack
## (CharacterBodies) en survivant, en infecté et en pillard.
## Usage : xvfb-run godot --path . res://tests/character_showcase.tscn -- <dossier> [variante] [premier] [nombre]
## variante : survivor | zombie | bandit | all (une rangée par variante pour quelques corps)

func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	var out := args[0] if args.size() > 0 else "user://characters"
	var variant := args[1] if args.size() > 1 else "all"
	var first := int(args[2]) if args.size() > 2 else 0
	var count := int(args[3]) if args.size() > 3 else 6
	DirAccess.make_dir_recursive_absolute(out)
	var dn := DayNight.new()
	dn.forced_hour = 11.0
	add_child(dn)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(40, 40)
	ground.mesh = pm
	ground.material_override = Materials.unshaded(Color("3a4030"))
	add_child(ground)
	var ids: Array = _all_ids()
	ids = ids.slice(first, first + count)
	var rows: Array = ["survivor", "zombie", "bandit"] if variant == "all" else [variant]
	var cam := Camera3D.new()
	cam.fov = float(OS.get_environment("SHOW_FOV")) if OS.get_environment("SHOW_FOV") != "" else 30.0
	add_child(cam)
	var width := ids.size() * 0.9
	cam.position = Vector3(0, 1.9 + rows.size() * 0.75, 3.6 + rows.size() * 1.2 + width * 0.35)
	cam.look_at(Vector3(0, 0.9, -rows.size() * 0.6))
	for r in rows.size():
		for i in ids.size():
			var m := HumanoidModel.new()
			m.body_id = ids[i]
			match rows[r]:
				"zombie":
					m.style = HumanoidModel.Style.ZOMBIE
					m.skin_color = Color("6f7a62")
					m.shirt_color = Color("4d4a3f")
					m.pants_color = Color("33363a")
					m.cloth_tint = Vector2(0.45, 0.35)
					m.grime = 0.75
					m.blood = 0.6
					m.hunch = 10.0
				"bandit":
					m.shirt_color = Color("3d3328")
					m.pants_color = Color("2d3136")
					m.cloth_tint = Vector2(0.75, 0.6)
					m.grime = 0.5
					m.blood = 0.1
					m.masked = true
					m.mask_color = Color("5a2a24")
					m.set_held_item("machete")
				_:
					m.grime = 0.3
			add_child(m)
			m.position = Vector3((i - (ids.size() - 1) * 0.5) * 0.9 + r * 0.3, 0, -r * 1.6)
			m.rotation.y = PI + deg_to_rad(-12.0 + i * 5.0)
	await get_tree().create_timer(0.8).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/characters_%s_%d.png" % [out, variant, first])
	get_tree().quit()


func _all_ids() -> Array:
	CharacterBodies.meta("")
	return CharacterBodies._meta.keys()
