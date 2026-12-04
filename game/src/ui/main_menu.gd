extends Control
## Menu principal (version provisoire de l'étape 1 : lance une partie directement).


func _ready() -> void:
	var b := UITheme.button("Nouvelle partie", "MenuButtonLarge")
	b.position = Vector2(80, 400)
	add_child(b)
	b.pressed.connect(func() -> void:
		Game.new_game(1, "survival")
		get_tree().change_scene_to_file("res://scenes/game.tscn"))
