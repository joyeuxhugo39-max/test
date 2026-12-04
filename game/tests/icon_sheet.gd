extends Node
## Assemble toutes les icônes d'objets dans une planche PNG (contrôle visuel).
## Usage : godot --headless --path . res://tests/icon_sheet.tscn -- <fichier.png>


func _ready() -> void:
	var out := OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() > 0 else "user://icons.png"
	var files: Array = []
	for f in DirAccess.get_files_at("res://assets/icons"):
		if f.ends_with(".svg"):
			files.append(f)
	files.sort()
	var cols := 10
	var cell := 132
	var rows := ceili(files.size() / float(cols))
	var sheet := Image.create(cols * cell, rows * cell, false, Image.FORMAT_RGBA8)
	sheet.fill(Color("1c1a16"))
	for i in files.size():
		var img := Image.new()
		img.load_svg_from_string(FileAccess.get_file_as_string("res://assets/icons/" + files[i]), 1.0)
		img.convert(Image.FORMAT_RGBA8)
		var x := (i % cols) * cell + 2
		var y := (i / cols) * cell + 2
		sheet.fill_rect(Rect2i(x, y, 128, 128), Color("2a2720"))
		sheet.blend_rect(img, Rect2i(0, 0, img.get_width(), img.get_height()), Vector2i(x, y))
	sheet.save_png(out)
	print("Icônes : ", files.size())
	get_tree().quit()
