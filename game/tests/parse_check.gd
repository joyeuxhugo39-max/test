extends Node
## Charge tous les scripts du projet et signale ceux qui ne compilent pas.


func _ready() -> void:
	var failed := 0
	var files := _collect("res://src")
	files.append_array(_collect("res://tests"))
	for f in files:
		var s: Script = load(f)
		if s == null or not s.can_instantiate():
			failed += 1
			printerr("ÉCHEC : ", f)
	print("Scripts vérifiés : %d, en échec : %d" % [files.size(), failed])
	get_tree().quit(1 if failed > 0 else 0)


func _collect(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir + "/" + f)
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_collect(dir + "/" + d))
	return out
