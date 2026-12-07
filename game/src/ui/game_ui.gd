class_name GameUI
extends CanvasLayer
## Interface de la scène de jeu : HUD permanent et écrans (inventaire,
## fabrication, construction, carte, personnage, pause, mort).
## Un seul écran est ouvert à la fois ; tant qu'il l'est, les commandes du
## personnage sont suspendues.

var hud: Hud
var coop_hud: CoopHud
var markers: WorldMarkers
var screens: Dictionary = {}
var current: UIScreen = null
var _root: Control
var _cursor_game: Image
var _cursor_menu: Image

const TOGGLES := {
	"inventory": "inventory",
	"crafting": "crafting",
	"build": "build",
	"map": "map",
	"character": "character",
	"multiplayer": "multiplayer",
}


func _ready() -> void:
	layer = 10
	process_mode = Node.PROCESS_MODE_ALWAYS
	_root = Control.new()
	_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# Un CanvasLayer interrompt la propagation du thème de la fenêtre : on le réapplique.
	_root.theme = UITheme.theme
	add_child(_root)
	markers = WorldMarkers.new()
	markers.process_mode = Node.PROCESS_MODE_PAUSABLE
	_root.add_child(markers)
	hud = Hud.new()
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	_root.add_child(hud)
	coop_hud = CoopHud.new()
	_root.add_child(coop_hud)
	_register(InventoryScreen.new())
	_register(CraftingScreen.new())
	_register(BuildScreen.new())
	_register(MapScreen.new())
	_register(CharacterScreen.new())
	_register(PauseScreen.new())
	_register(DeathScreen.new())
	_register(SleepScreen.new())
	_register(MultiplayerScreen.new())
	Events.ui_request.connect(open_screen)
	Events.container_opened.connect(_on_container_opened)
	Events.player_died.connect(_on_player_died)
	_cursor_game = _cursor_image("cursor_crosshair", 44)
	_cursor_menu = _cursor_image("cursor_arrow", 30)
	_apply_cursor()


func _exit_tree() -> void:
	Input.set_custom_mouse_cursor(null)


func bind_world(world: GameWorld) -> void:
	hud.bind_player(world.player)


func _register(s: UIScreen) -> void:
	screens[s.screen_id] = s
	_root.add_child(s)
	s.closed.connect(_on_screen_closed.bind(s))


func _cursor_image(icon_name: String, px: int) -> Image:
	var img := Image.new()
	var path := "res://assets/ui/%s.svg" % icon_name
	if not FileAccess.file_exists(path):
		return null
	img.load_svg_from_string(FileAccess.get_file_as_string(path), px / 128.0)
	return img


func _apply_cursor() -> void:
	var in_game := current == null
	var img := _cursor_game if in_game else _cursor_menu
	if img:
		var hotspot := Vector2(img.get_width() * 0.5, img.get_height() * 0.5) if in_game else Vector2(2, 1)
		Input.set_custom_mouse_cursor(ImageTexture.create_from_image(img), Input.CURSOR_ARROW, hotspot)


# --- Ouverture / fermeture des écrans ---------------------------------------------------

func open_screen(id: String) -> void:
	if not screens.has(id):
		return
	var player := _player()
	if player and player.is_dead() and id != "death":
		return
	if current and current.screen_id == id:
		return
	var switching := current != null
	if current:
		if current.screen_id == "death":
			return
		_close_current(false, false)
	current = screens[id]
	current.open(switching)
	hud.set_screen_open(true)
	# En multijoueur, le monde continue de tourner pendant les menus.
	if current.pauses and not Net.is_active():
		get_tree().paused = true
	if player:
		player.input_blocked = true
	Audio.ui("ui_open")
	_apply_cursor()


func close_screen() -> void:
	if current:
		_close_current(true)


func _close_current(play_sound: bool, animated: bool = true) -> void:
	var s := current
	current = null
	s.request_close(animated)
	if play_sound:
		Audio.ui("ui_close")


func _on_screen_closed(s: UIScreen) -> void:
	if current == s:
		current = null
	if s.pauses:
		get_tree().paused = false
	if current == null:
		hud.set_screen_open(false)
		var player := _player()
		if player:
			player.input_blocked = false
		_apply_cursor()


func _player() -> Player:
	return Game.world.player if Game.world and is_instance_valid(Game.world.player) else null


func _on_container_opened(inv: Inventory, container_title: String) -> void:
	var inv_screen: InventoryScreen = screens["inventory"]
	if current:
		_close_current(false, false)
	inv_screen.set_container(inv, container_title)
	open_screen("inventory")


func _on_player_died(cause: String) -> void:
	if current:
		_close_current(false)
	(screens["death"] as DeathScreen).cause = cause
	await get_tree().create_timer(1.6).timeout
	open_screen("death")


# --- Raccourcis clavier ------------------------------------------------------------------

func _unhandled_input(event: InputEvent) -> void:
	if not event.is_pressed() or event.is_echo():
		return
	if event.is_action_pressed("pause"):
		if current:
			if current.screen_id != "death" and not current.handle_back():
				close_screen()
		else:
			open_screen("pause")
		get_viewport().set_input_as_handled()
		return
	if get_tree().paused:
		return
	for action in TOGGLES:
		if event.is_action_pressed(action):
			var id: String = TOGGLES[action]
			if current and current.screen_id == id:
				close_screen()
			elif current == null or current.screen_id != "death":
				open_screen(id)
			get_viewport().set_input_as_handled()
			return
	if event.is_action_pressed("quick_save") and current == null:
		var player := _player()
		if player and not player.is_dead() and SaveSystem.save_game(Game.slot):
			Events.notify.emit("Partie sauvegardée", "good")
		get_viewport().set_input_as_handled()
