extends Node3D
## Planche de vérification des animations : plusieurs personnages, chacun dans
## une action différente, photographiés au moment de l'impact.
## Usage : xvfb-run godot --path . res://tests/anim_showcase.tscn -- <dossier>

const SETUPS := [
	["idle", "", ""], ["walk", "", ""], ["run", "", ""], ["chop", "stone_axe", "chop"],
	["mine", "stone_pickaxe", "mine"], ["swing", "spiked_bat", "swing"], ["thrust", "spear", "thrust"], ["shoot", "pistol", "shoot"],
	["rifle", "hunting_rifle", "aim"], ["gather", "", "gather"], ["bandage", "", "bandage"], ["zombie", "", "claw"],
]

var models: Array = []


func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://anim"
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
	var cam := Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.position = Vector3(0, 6.5, 9.5)
	cam.look_at(Vector3(0, 0.9, 0.6))
	for i in SETUPS.size():
		var cfg: Array = SETUPS[i]
		var m := HumanoidModel.new()
		if cfg[0] == "zombie":
			m.style = HumanoidModel.Style.ZOMBIE
			m.skin_color = Color("7d8a6a")
			m.shirt_color = Color("4a3a32")
			m.hunch = 0.4
		add_child(m)
		m.position = Vector3((i % 4) * 2.4 - 3.6, 0, floori(i / 4.0) * 2.6 - 2.2)
		m.rotation.y = deg_to_rad(-35)
		if cfg[1] != "":
			m.set_held_item(cfg[1])
		if cfg[0] == "walk":
			m.move_velocity = Vector3(0, 0, -4.1).rotated(Vector3.UP, m.rotation.y)
		elif cfg[0] == "run":
			m.move_velocity = Vector3(0, 0, -6.7).rotated(Vector3.UP, m.rotation.y)
			m.sprinting = true
		elif cfg[0] == "rifle":
			m.aiming = true
		models.append([m, cfg])
	await get_tree().create_timer(0.6).timeout
	for e in models:
		if e[1][2] != "" and e[1][2] != "aim":
			e[0].play_action(e[1][2], 1.6)
	for k in 3:
		await get_tree().create_timer(0.38).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/anim_%d.png" % [out, k])
	get_tree().quit()
