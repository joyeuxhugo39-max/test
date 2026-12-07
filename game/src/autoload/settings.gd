extends Node
## Paramètres du joueur (affichage, graphismes, audio, jeu) et configuration des touches.
##
## Les touches de déplacement sont liées aux codes PHYSIQUES (position sur le clavier) :
## la même configuration donne ZQSD sur un clavier AZERTY et WASD sur un clavier QWERTY.
## Les paramètres sont enregistrés dans user://settings.cfg.

signal changed

const PATH := "user://settings.cfg"

const WINDOW_MODES := ["Fenêtré", "Plein écran", "Plein écran exclusif"]
const RESOLUTIONS := [Vector2i(1280, 720), Vector2i(1366, 768), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160)]
const QUALITY_NAMES := ["Faible", "Moyen", "Élevé", "Ultra", "Personnalisé"]
const CUSTOM_QUALITY := 4
## Réglages graphiques indépendants (valeurs 0..n), fixés ensemble par les préréglages.
const GRAPHICS_OPTIONS := {
	"shadows": {"name": "Ombres", "choices": ["Désactivées", "Basses", "Moyennes", "Hautes"]},
	"view_distance": {"name": "Distance d'affichage", "choices": ["Courte", "Moyenne", "Longue", "Très longue"]},
	"vegetation": {"name": "Densité de la végétation", "choices": ["Clairsemée", "Normale", "Dense", "Très dense"]},
	"effects": {"name": "Effets visuels", "choices": ["Faibles", "Moyens", "Élevés", "Ultra"]},
	"particles": {"name": "Particules", "choices": ["Réduites", "Moyennes", "Élevées", "Ultra"]},
	"antialiasing": {"name": "Anticrénelage", "choices": ["Désactivé", "MSAA 2x", "MSAA 4x"]},
	"textures": {"name": "Qualité des textures", "choices": ["Basse", "Moyenne", "Haute"]},
	# Style rétro 32 bits : taille des pixels de l'image 3D (voir Retro).
	"pixels": {"name": "Pixellisation", "choices": ["Légère", "Moyenne", "Forte"]},
}
## Préréglages Faible, Moyen, Élevé, Ultra.
const PRESETS := [
	{"shadows": 1, "view_distance": 0, "vegetation": 0, "effects": 0, "particles": 0, "antialiasing": 0, "textures": 0},
	{"shadows": 2, "view_distance": 1, "vegetation": 1, "effects": 1, "particles": 1, "antialiasing": 1, "textures": 1},
	{"shadows": 2, "view_distance": 2, "vegetation": 2, "effects": 2, "particles": 2, "antialiasing": 2, "textures": 2},
	{"shadows": 3, "view_distance": 3, "vegetation": 3, "effects": 3, "particles": 3, "antialiasing": 2, "textures": 2},
]
const DEFAULT_PRESET := 1
const FPS_LIMITS := [30, 60, 90, 120, 144, 165, 240, 0]

## Valeurs par défaut. Toute nouvelle option doit être ajoutée ici.
const DEFAULTS := {
	"display": {"window_mode": 0, "resolution": 2, "vsync": true, "max_fps": 7},
	"graphics": {"quality": 1, "shadows": 2, "view_distance": 1, "vegetation": 1, "effects": 1, "particles": 1,
		"antialiasing": 1, "textures": 1, "pixels": 1, "brightness": 1.0},
	"audio": {"master": 0.8, "music": 0.55, "sfx": 0.85, "ambience": 0.7},
	"game": {"camera_shake": true, "damage_numbers": true, "show_tutorial": true, "show_performance": false},
}

## Actions : nom -> [codes physiques / boutons]. Les entiers < 10 sont des boutons de souris.
const BINDINGS := {
	"move_forward": [KEY_W, KEY_UP],
	"move_back": [KEY_S, KEY_DOWN],
	"move_left": [KEY_A, KEY_LEFT],
	"move_right": [KEY_D, KEY_RIGHT],
	"sprint": [KEY_SHIFT],
	"sneak": [KEY_CTRL],
	"dodge": [KEY_SPACE],
	"interact": [KEY_E],
	"attack": [MOUSE_BUTTON_LEFT],
	"aim": [MOUSE_BUTTON_RIGHT],
	"reload": [KEY_R],
	"rotate": [KEY_R],
	"flashlight": [KEY_F],
	"inventory": [KEY_TAB, KEY_I],
	"crafting": [KEY_C],
	"build": [KEY_B],
	"map": [KEY_M],
	"character": [KEY_P],
	"pause": [KEY_ESCAPE],
	"quick_save": [KEY_F5],
	"chat": [KEY_T, KEY_ENTER],
	"multiplayer": [KEY_F2],
	"toggle_fullscreen": [KEY_F11],
	"screenshot": [KEY_F12],
	"performance_overlay": [KEY_F3],
	"hotbar_1": [KEY_1],
	"hotbar_2": [KEY_2],
	"hotbar_3": [KEY_3],
	"hotbar_4": [KEY_4],
	"hotbar_5": [KEY_5],
	"hotbar_6": [KEY_6],
	"zoom_in": [MOUSE_BUTTON_WHEEL_UP],
	"zoom_out": [MOUSE_BUTTON_WHEEL_DOWN],
}

var data: Dictionary = {}
## Touches effectives (BINDINGS + personnalisations du joueur).
var bindings: Dictionary = {}
## Actions que le joueur peut réassigner dans les paramètres.
const REBINDABLE := ["move_forward", "move_back", "move_left", "move_right", "sprint", "sneak", "dodge", "interact",
	"reload", "flashlight", "inventory", "crafting", "build", "map", "character", "quick_save", "chat", "multiplayer", "performance_overlay"]
const ACTION_NAMES := {
	"move_forward": "Avancer", "move_back": "Reculer", "move_left": "Gauche", "move_right": "Droite",
	"sprint": "Courir", "sneak": "Se faufiler", "dodge": "Esquiver", "interact": "Interagir / récolter",
	"reload": "Recharger / pivoter", "flashlight": "Lampe torche", "inventory": "Inventaire", "crafting": "Fabrication",
	"build": "Construction", "map": "Carte", "character": "Personnage", "quick_save": "Sauvegarde rapide",
	"chat": "Discussion (multijoueur)", "multiplayer": "Multijoueur", "performance_overlay": "Afficher les performances",
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	_setup_input_map()
	apply_display()
	# Image 3D en basse résolution : sa taille suit celle de la fenêtre.
	get_window().size_changed.connect(func() -> void: Retro.apply(get_window()))


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("toggle_fullscreen"):
		set_value("display", "window_mode", 0 if get_value("display", "window_mode") != 0 else 1)
		apply_display()
		save_settings()
	elif event.is_action_pressed("screenshot"):
		_take_screenshot()


# --- Valeurs ----------------------------------------------------------------

func get_value(section: String, key: String) -> Variant:
	return data.get(section, {}).get(key, DEFAULTS[section][key])


func set_value(section: String, key: String, value: Variant) -> void:
	if not data.has(section):
		data[section] = {}
	data[section][key] = value
	changed.emit()


func load_settings() -> void:
	data = DEFAULTS.duplicate(true)
	bindings = BINDINGS.duplicate(true)
	var cfg := ConfigFile.new()
	if cfg.load(PATH) == OK:
		for section in DEFAULTS:
			for key in DEFAULTS[section]:
				if cfg.has_section_key(section, key):
					data[section][key] = cfg.get_value(section, key)
		# Ancien fichier (un seul niveau de qualité, 0..3) : réglages détaillés tirés du préréglage.
		if cfg.has_section_key("graphics", "quality") and not cfg.has_section_key("graphics", "shadows"):
			var q := clampi(int(cfg.get_value("graphics", "quality")), 0, PRESETS.size() - 1)
			for key in PRESETS[q]:
				data["graphics"][key] = PRESETS[q][key]
		for action in REBINDABLE:
			if cfg.has_section_key("controls", action):
				var codes: Array = (bindings[action] as Array).duplicate()
				codes[0] = int(cfg.get_value("controls", action))
				bindings[action] = codes


func save_settings() -> void:
	var cfg := ConfigFile.new()
	for section in data:
		for key in data[section]:
			cfg.set_value(section, key, data[section][key])
	for action in REBINDABLE:
		if bindings[action][0] != BINDINGS[action][0]:
			cfg.set_value("controls", action, bindings[action][0])
	cfg.save(PATH)


func reset_to_defaults() -> void:
	data = DEFAULTS.duplicate(true)
	bindings = BINDINGS.duplicate(true)
	_setup_input_map()
	apply_display()
	changed.emit()


# --- Application ------------------------------------------------------------

func apply_display() -> void:
	if DisplayServer.get_name() == "headless":
		return
	var window := get_window()
	if OS.has_feature("web"):
		# Navigateur : la page fixe la taille du jeu (plein écran : touche F11 du navigateur).
		Engine.max_fps = FPS_LIMITS[clampi(int(get_value("display", "max_fps")), 0, FPS_LIMITS.size() - 1)]
		Retro.apply(window)
		return
	var mode := int(get_value("display", "window_mode"))
	match mode:
		1:
			window.mode = Window.MODE_FULLSCREEN
		2:
			window.mode = Window.MODE_EXCLUSIVE_FULLSCREEN
		_:
			if window.mode != Window.MODE_WINDOWED:
				window.mode = Window.MODE_WINDOWED
			var res: Vector2i = RESOLUTIONS[clampi(int(get_value("display", "resolution")), 0, RESOLUTIONS.size() - 1)]
			var screen_size := DisplayServer.screen_get_size(window.current_screen)
			if screen_size.x > 0:
				res = Vector2i(mini(res.x, screen_size.x), mini(res.y, screen_size.y - 60))
			window.size = res
			window.move_to_center()
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if get_value("display", "vsync") else DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = FPS_LIMITS[clampi(int(get_value("display", "max_fps")), 0, FPS_LIMITS.size() - 1)]
	Retro.apply(window)


func quality() -> int:
	return int(get_value("graphics", "quality"))


## Valeur d'un réglage graphique indépendant (voir GRAPHICS_OPTIONS).
func graphics(key: String) -> int:
	return int(get_value("graphics", key))


## Applique un préréglage (Faible, Moyen, Élevé, Ultra) à tous les réglages graphiques.
func apply_preset(index: int) -> void:
	if index < 0 or index >= PRESETS.size():
		return
	for key in PRESETS[index]:
		data["graphics"][key] = PRESETS[index][key]
	data["graphics"]["quality"] = index
	apply_display()
	changed.emit()


## Modifie un réglage graphique : le préréglage affiché devient « Personnalisé »
## s'il ne correspond plus à aucun préréglage.
func set_graphics(key: String, value: Variant) -> void:
	data["graphics"][key] = value
	data["graphics"]["quality"] = _matching_preset()
	if key == "pixels":
		Retro.apply(get_window())
	changed.emit()


func _matching_preset() -> int:
	for i in PRESETS.size():
		var same := true
		for key in PRESETS[i]:
			if int(get_value("graphics", key)) != int(PRESETS[i][key]):
				same = false
				break
		if same:
			return i
	return CUSTOM_QUALITY


## Facteurs dérivés des réglages, lus par les systèmes de rendu.
func view_distance_factor() -> float:
	return [0.6, 0.8, 1.0, 1.35][clampi(graphics("view_distance"), 0, 3)]


## Distance (m, depuis la caméra) au-delà de laquelle l'herbe et les petits débris ne sont
## plus affichés ; 0 : sans limite.
func detail_range() -> float:
	return [32.0, 40.0, 52.0, 0.0][clampi(graphics("view_distance"), 0, 3)]


func particle_factor() -> float:
	return [0.35, 0.65, 1.0, 1.4][clampi(graphics("particles"), 0, 3)]


func vegetation_factor() -> float:
	return [0.35, 0.7, 1.0, 1.3][clampi(graphics("vegetation"), 0, 3)]


# --- Touches ----------------------------------------------------------------

func _setup_input_map() -> void:
	if bindings.is_empty():
		bindings = BINDINGS.duplicate(true)
	for action in bindings:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action, 0.2)
		for code in bindings[action]:
			InputMap.action_add_event(action, _make_event(code))


## Réassigne la touche principale d'une action (code physique de touche ou bouton de souris).
func rebind(action: String, code: int) -> void:
	if not REBINDABLE.has(action):
		return
	# Une autre action utilisait cette touche : les deux touches sont échangées.
	var previous: int = bindings[action][0]
	for other in REBINDABLE:
		if other != action and bindings[other][0] == code:
			var codes: Array = (bindings[other] as Array).duplicate()
			codes[0] = previous
			bindings[other] = codes
	var mine: Array = (bindings[action] as Array).duplicate()
	mine[0] = code
	bindings[action] = mine
	_setup_input_map()
	save_settings()
	changed.emit()


func _make_event(code: int) -> InputEvent:
	if code <= MOUSE_BUTTON_WHEEL_RIGHT and code > 0 and code < 10:
		var mb := InputEventMouseButton.new()
		mb.button_index = code
		return mb
	var key := InputEventKey.new()
	key.physical_keycode = code
	return key


## Libellé de la touche principale d'une action, adapté à la disposition du clavier.
func action_label(action: String) -> String:
	if not bindings.has(action):
		return "?"
	return key_label(int(bindings[action][0]))


func key_label(code: int) -> String:
	if code > 0 and code < 10:
		match code:
			MOUSE_BUTTON_LEFT: return "Clic gauche"
			MOUSE_BUTTON_RIGHT: return "Clic droit"
			MOUSE_BUTTON_MIDDLE: return "Clic milieu"
			MOUSE_BUTTON_WHEEL_UP: return "Molette haut"
			MOUSE_BUTTON_WHEEL_DOWN: return "Molette bas"
		return "Souris %d" % code
	match code:
		KEY_SHIFT: return "Maj"
		KEY_CTRL: return "Ctrl"
		KEY_SPACE: return "Espace"
		KEY_TAB: return "Tab"
		KEY_ESCAPE: return "Échap"
	# (le navigateur ne donne pas la disposition du clavier : touche QWERTY affichée)
	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		var local := DisplayServer.keyboard_get_keycode_from_physical(code)
		return OS.get_keycode_string(local)
	return OS.get_keycode_string(code)


func _take_screenshot() -> void:
	var img := get_viewport().get_texture().get_image()
	DirAccess.make_dir_recursive_absolute("user://screenshots")
	var path := "user://screenshots/cendres_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
	img.save_png(path)
	Events.notify.emit("Capture enregistrée", "info")
