extends Node
## Captures de l'interface en jeu : HUD (barres, ceinture, notifications, aide
## contextuelle) puis chaque écran (inventaire avec coffre et infobulle, fabrication,
## construction, carte, personnage, pause, sommeil, mort).
## Usage : xvfb-run godot --path . --resolution 1600x900 res://tests/ui_shot.tscn -- <dossier>

var out := ""
var world: GameWorld


func _ready() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://ui"
	DirAccess.make_dir_recursive_absolute(out)
	Game.new_game(5, "survival")
	Game.world_minutes = (15.0 - Game.START_HOUR) * 60.0
	for e in [["machete", 1], ["pistol", 1], ["ammo_9mm", 24], ["bandage", 3], ["canned_food", 2],
			["clean_water", 2], ["wood", 34], ["stone", 18], ["scrap_metal", 6], ["cloth", 5],
			["military_helmet", 1], ["leather_jacket", 1], ["medkit", 1]]:
		Game.player.give(e[0], e[1])
	Game.player.stats.health = 64.0
	Game.player.stats.hunger = 41.0
	Game.player.stats.stamina = 70.0
	world = load("res://scenes/game.tscn").instantiate()
	get_tree().root.add_child.call_deferred(world)
	await _wait(4.0)
	# Écran noir tant que les shaders se préparent (plus ou moins long selon la machine).
	var waited := 0.0
	while waited < 30.0 and float((world.screen_fx.material as ShaderMaterial).get_shader_parameter("fade")) > 0.01:
		await _wait(0.25)
		waited += 0.25
	# Casque porté, pistolet en main : silhouette d'équipement et compteur de munitions.
	var inv := Game.player.inventory
	for i in inv.size():
		var st := inv.get_slot(i)
		if st and st.id == "military_helmet":
			world.player.equip_from(inv, i)
			break
	for i in PlayerData.HOTBAR_SIZE:
		var st := inv.get_slot(i)
		if st and st.id == "pistol":
			world.player.select_hotbar(i)
	await _wait(0.3)
	Events.notify.emit("Partie sauvegardée", "good")
	Events.item_received.emit("wood", 4)
	Events.notify.emit("Vous saignez ! Utilisez un bandage.", "bad")
	await _wait(0.6)
	await _shot("hud")
	for id in ["inventory", "crafting", "build", "map", "character", "pause", "sleep"]:
		world.ui.open_screen(id)
		await _wait(0.7)
		if id == "inventory":
			_hover_item("leather_jacket")
			await _wait(0.3)
		await _shot("screen_" + id)
		world.ui.close_screen()
		await _wait(0.4)
	# Inventaire ouvert sur un coffre, infobulle d'une arme.
	var chest := Inventory.new(12)
	chest.add_item("canned_food", 3)
	chest.add_item("nails", 20)
	chest.add_item("spear", 1)
	Events.container_opened.emit(chest, "Coffre")
	await _wait(0.7)
	_hover_item("spear")
	await _wait(0.6)
	await _shot("screen_container")
	world.ui.close_screen()
	await _wait(0.4)
	world.player.die("Test")
	await _wait(3.0)
	await _shot("screen_death")
	get_tree().quit()


## Simule le survol de la case contenant cet objet (écran d'inventaire).
func _hover_item(id: String) -> void:
	var inv_screen: InventoryScreen = world.ui.screens["inventory"]
	for slot in inv_screen.find_children("*", "ItemSlot", true, false):
		var st: ItemStack = (slot as ItemSlot).stack()
		if st and st.id == id:
			slot.mouse_entered.emit()
			return


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, true, false, true).timeout


func _shot(label: String) -> void:
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png("%s/ui_%s.png" % [out, label])
