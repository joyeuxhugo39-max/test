extends Node
## Sauvegarde et chargement des parties (JSON dans user://saves/).
##
## Sous Windows, user:// correspond à %APPDATA%\Cendres\.
## L'écriture est atomique (fichier temporaire puis renommage) et la sauvegarde
## précédente est conservée en .bak : une coupure pendant l'écriture ne peut
## pas corrompre la partie.

signal saved(slot: int)

const SAVE_DIR := "user://saves/"
## Les tests automatisés utilisent un dossier séparé (ne touchent jamais aux vraies parties).
const TEST_SAVE_DIR := "user://saves_test/"
const VERSION := 1
const SLOT_COUNT := 3
## Survivant utilisé pour rejoindre les parties des autres (multijoueur).
const COOP_FILE := "coop_character.json"
const AUTOSAVE_INTERVAL := 180.0   ## secondes réelles

var _autosave_timer := 0.0
## Suspend la sauvegarde automatique (écran de mort...).
var cancel_autosave := false
## Désactive toute écriture (banc d'essai) : ni sauvegarde ni sauvegarde automatique.
var disabled := false
var save_dir := SAVE_DIR


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_PAUSABLE
	# Scène de test lancée en ligne de commande : sauvegardes isolées.
	for arg in OS.get_cmdline_args():
		if arg.begins_with("res://tests/"):
			save_dir = TEST_SAVE_DIR
			break
	DirAccess.make_dir_recursive_absolute(save_dir)


func _process(delta: float) -> void:
	if not Game.active or Game.world == null:
		return
	_autosave_timer += delta
	if _autosave_timer >= AUTOSAVE_INTERVAL:
		_autosave_timer = 0.0
		if not cancel_autosave and not disabled and Game.world.has_method("can_autosave") and Game.world.can_autosave():
			save_game()


func slot_path(slot: int) -> String:
	return save_dir + "slot_%d.json" % slot


func has_save(slot: int) -> bool:
	return FileAccess.file_exists(slot_path(slot))


func save_game(slot: int = -1) -> bool:
	if not Game.active or disabled:
		return false
	# Invité : le monde appartient à l'hôte ; seul son survivant est enregistré ici.
	if Net.is_guest() or Game.slot < 0:
		return save_coop_character()
	if slot < 0:
		slot = Game.slot
	# Mode Extrême : une fois mort, la partie est perdue et ne peut plus être enregistrée.
	if Game.mode == "hardcore" and Game.player.stats.health <= 0.0:
		return false
	var data := {
		"version": VERSION,
		"meta": {
			"name": Game.player.name,
			"level": Game.player.progression.level,
			"day": Game.day(),
			"time": Game.time_string(),
			"zone": str(Database.get_zone(Game.current_zone).get("name", Game.current_zone)),
			"mode": Game.mode,
			"play_time": Game.play_time,
			"saved_at": Time.get_datetime_string_from_system(false, true),
		},
		"game": Game.to_dict(),
	}
	if not _write_atomic(slot_path(slot), data):
		return false
	_autosave_timer = 0.0
	saved.emit(slot)
	return true


## Écriture sûre : fichier temporaire, copie .bak de l'ancien, puis renommage.
func _write_atomic(path: String, data: Dictionary) -> bool:
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("Sauvegarde impossible : %s" % error_string(FileAccess.get_open_error()))
		Events.notify.emit("Échec de la sauvegarde", "bad")
		return false
	f.store_string(JSON.stringify(data, "\t"))
	f.close()
	if FileAccess.file_exists(path):
		DirAccess.copy_absolute(path, path + ".bak")
	var err := DirAccess.rename_absolute(tmp, path)
	if err != OK:
		push_error("Renommage de la sauvegarde impossible : %s" % error_string(err))
		return false
	return true


# --- Survivant coop ---------------------------------------------------------------------

func coop_path() -> String:
	return save_dir + COOP_FILE


func save_coop_character() -> bool:
	if not Game.active or Game.slot >= 0:
		return false
	var data := {
		"version": VERSION,
		"name": Game.player.name,
		"level": Game.player.progression.level,
		"play_time": Game.play_time,
		"saved_at": Time.get_datetime_string_from_system(false, true),
		"player": Game.player.to_dict(),
	}
	if not _write_atomic(coop_path(), data):
		return false
	_autosave_timer = 0.0
	saved.emit(0)
	return true


func load_coop_character() -> Dictionary:
	for path in [coop_path(), coop_path() + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary and data.has("player"):
			return data
	return {}


func read_save(slot: int) -> Dictionary:
	for path in [slot_path(slot), slot_path(slot) + ".bak"]:
		if not FileAccess.file_exists(path):
			continue
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary and data.has("game"):
			return data
		push_warning("Sauvegarde illisible : " + path)
	return {}


func load_game(slot: int) -> bool:
	var data := read_save(slot)
	if data.is_empty():
		return false
	Game.load_dict(data["game"], slot)
	_autosave_timer = 0.0
	return true


func delete_save(slot: int) -> void:
	for suffix in ["", ".bak", ".tmp"]:
		var p: String = slot_path(slot) + str(suffix)
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(p)


## Informations affichées dans le menu de chargement.
func slot_meta(slot: int) -> Dictionary:
	var data := read_save(slot)
	return data.get("meta", {})


## Emplacement de la sauvegarde la plus récente (-1 si aucune).
func latest_slot() -> int:
	var best := -1
	var best_time := 0
	for s in range(1, SLOT_COUNT + 1):
		if has_save(s):
			var t := FileAccess.get_modified_time(slot_path(s))
			if t >= best_time:
				best_time = t
				best = s
	return best
