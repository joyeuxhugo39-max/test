extends Node
## Test de fumée : vérifie que les autoloads et les données se chargent.

func _ready() -> void:
	print("Items: %d, recettes: %d, ennemis: %d, zones: %d, structures: %d, compétences: %d, ressources: %d, butin: %d" % [
		Database.items.size(), Database.recipes.size(), Database.enemies.size(), Database.zones.size(),
		Database.structures.size(), Database.skills.size(), Database.resources.size(), Database.loot_tables.size()])
	print("Erreurs de données : ", Database.load_errors.size())
	for e in Database.load_errors:
		print("  - ", e)
	get_tree().quit(1 if Database.load_errors.size() > 0 else 0)
