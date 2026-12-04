extends Node3D
## Planche de vérification des ennemis : chaque type d'ennemi avec son modèle,
## dans une animation caractéristique.
## Usage : xvfb-run godot --path . res://tests/enemy_showcase.tscn -- <dossier>

const SETUPS := [
	["walker", "", 1.0], ["runner", "run", 0.0], ["brute", "slam", 0.0], ["bloater", "", 0.0], ["screamer", "scream", 0.0],
	["soldier_zombie", "claw", 0.0], ["wolf", "walk", 0.0], ["wolf", "bite", 0.0], ["bandit", "swing", 0.0], ["bandit_gunner", "aim", 0.0],
]


func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://enemies"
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
	cam.position = Vector3(0, 6.0, 10.5)
	cam.look_at(Vector3(0, 0.9, 0.4))
	var models: Array = []
	for i in SETUPS.size():
		var cfg: Array = SETUPS[i]
		var e := Enemy.new()
		e.setup(cfg[0], "", null)
		var m: Node3D = e._make_model()
		e.free()
		add_child(m)
		m.position = Vector3((i % 5) * 2.4 - 4.8, 0, floori(i / 5.0) * 2.8 - 1.6)
		m.rotation.y = deg_to_rad(155)
		if cfg[1] == "walk":
			m.move_velocity = Vector3(0, 0, -2.0).rotated(Vector3.UP, m.rotation.y)
		elif cfg[1] == "run":
			m.move_velocity = Vector3(0, 0, -5.0).rotated(Vector3.UP, m.rotation.y)
			m.sprinting = true
		elif cfg[1] == "aim":
			m.aiming = true
		models.append([m, cfg])
	await get_tree().create_timer(0.6).timeout
	for e in models:
		if not (e[1][1] in ["", "walk", "run", "aim"]):
			e[0].play_action(e[1][1], 1.4)
	for k in 3:
		await get_tree().create_timer(0.33).timeout
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png("%s/enemies_%d.png" % [out, k])
	get_tree().quit()
