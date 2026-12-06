extends Node
## Bus d'événements global.
##
## Les systèmes communiquent par signaux plutôt que par références directes :
## l'interface écoute le gameplay sans que le gameplay connaisse l'interface.

## Message affiché à l'écran. kind : "info", "good", "warn", "bad", "item", "xp".
signal notify(text: String, kind: String)

## Un objet est entré dans l'inventaire du joueur (pour les notifications de ramassage).
signal item_received(item_id: String, count: int)

## Statistiques de survie modifiées (PV, faim, soif...).
signal player_stats_changed

## Expérience et niveaux.
signal xp_gained(amount: int, reason: String)
signal level_up(new_level: int)

## Fabrication terminée.
signal item_crafted(item_id: String, count: int)

## Zones.
signal zone_entered(zone_id: String)
signal zone_discovered(zone_id: String)
## Lieu à découvrir atteint, cache trouvée (titre, sous-titre du bandeau).
signal poi_discovered(title: String, subtitle: String)
## Événement du monde annoncé à tous : largage, horde (genre, texte, position).
signal world_event(kind: String, text: String, position: Vector3)

## Mort du joueur / réapparition.
signal player_died(cause: String)
signal player_respawned

## Bruit émis dans le monde (les ennemis l'entendent). radius en mètres.
signal noise_emitted(position: Vector3, radius: float, source: Node)

## Un ennemi a été tué.
signal enemy_killed(enemy_type: String, position: Vector3)

## Demande à l'interface d'ouvrir un conteneur (coffre, caisse, sac...).
signal container_opened(container: Object, title: String)
signal container_closed

## Demande d'ouverture d'un écran de l'interface : "inventory", "crafting", "build", "map", "character", "pause".
signal ui_request(screen: String)

## Le joueur a dormi (heures de jeu écoulées).
signal player_slept(hours: float)

## Le temps de jeu a changé de jour.
signal new_day(day: int)

## La caméra doit trembler (intensité 0..1).
signal camera_shake(strength: float)

## Bref à-coup de la caméra dans une direction (impact d'un coup donné ou reçu), en mètres.
signal camera_kick(direction: Vector3, strength: float)

## Le joueur a subi des dégâts (pour les effets d'écran).
signal player_damaged(amount: float)

## Multijoueur : message de discussion reçu ou envoyé.
signal chat_message(author: String, text: String)
