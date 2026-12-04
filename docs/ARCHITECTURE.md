# Architecture technique

Ce document explique comment le jeu est construit et comment le faire évoluer sans rien casser.
Le code est en GDScript typé (Godot 4.7.2), commenté en français.

## Principes

1. **Le contenu est séparé du code.** Objets, recettes, ennemis, zones, ressources, tables de butin,
   structures et compétences sont décrits dans `game/data/*.json`. On ajoute une arme ou un ennemi en
   éditant ces fichiers, sans écrire de code. `Database` vérifie au chargement que toutes les
   références sont valides, et le test « Chargement des données » échoue sinon.
2. **L'état est séparé de l'affichage.** Tout ce qui se sauvegarde (joueur, temps, état de chaque
   zone) vit dans des objets de données simples (`src/core/`, autoload `Game`). Les nœuds de la scène
   (joueur, ennemis, interface) lisent et modifient cet état, mais on peut toujours détruire puis
   reconstruire une scène à partir de lui. C'est ce qui rend fiables la sauvegarde et les voyages
   entre zones.
3. **Les systèmes communiquent par événements.** L'autoload `Events` expose 19 signaux globaux
   (`item_received`, `noise_emitted`, `enemy_killed`, `player_died`…). L'interface écoute ces
   signaux plutôt que d'interroger le joueur, et les ennemis entendent les bruits sans connaître
   leur source.
4. **Tout le visuel et le son sont produits par du code.** Il n'y a aucun modèle 3D importé : les
   maillages low-poly sont construits au lancement, à l'ombrage plat et aux couleurs par sommet, puis
   mis en cache. Les animations sont procédurales. Les icônes et les sons sont générés par des scripts
   Python, ce qui permet de les retoucher ou de les régénérer.

## Services globaux (`src/autoload/`)

Ils sont chargés dans cet ordre (voir `project.godot`) :

| Autoload | Rôle |
|---|---|
| `Events` | Bus de signaux globaux. |
| `Database` | Charge et valide `data/*.json`, puis fournit `get_item()`, `get_zone()`, les recettes, etc. |
| `Settings` | Affichage, graphismes, audio, jeu et touches. Enregistré dans `user://settings.cfg`. Les touches de déplacement utilisent les codes physiques : ZQSD en AZERTY, WASD en QWERTY. |
| `Audio` | Bus de mixage (musique, effets, ambiance), sons 2D et 3D mutualisés, variantes aléatoires (`nom_1.wav`, `nom_2.wav`…), fondus de musique et d'ambiance. |
| `UITheme` | Construit par code le thème Godot de toute l'interface : polices, couleurs, styles. |
| `Game` | État de la partie en cours : `PlayerData`, horloge, zone courante, état de chaque zone, file de fabrication, voyages, mort. C'est la source de vérité. |
| `SaveSystem` | Sauvegarde JSON en 3 emplacements. L'écriture est atomique (fichier `.tmp`, puis renommage) et une copie `.bak` est conservée. Sauvegarde automatique toutes les 3 minutes et en quittant. |

## Modèle de données (`src/core/`)

- `ItemDef` : définition statique d'un objet, issue de `items.json`. `ItemStack` : une pile possédée,
  avec sa quantité, sa durabilité et les munitions chargées.
- `Inventory` : emplacements, filtres (équipement, ceinture), empilement, poids, tri, transferts.
  Il sert pour le joueur, les coffres, les caisses et les sacs au sol.
- `PlayerStats` : santé, faim, soif, énergie et endurance, leur évolution dans le temps, et les
  effets dérivés (affamé, épuisé, surchargé…) qui modifient vitesse, endurance et régénération.
- `StatusEffects` : catalogue des effets d'état (saignement, infection, intoxication, air toxique…).
- `Progression` : expérience, niveaux, points et rangs de compétence.
- `PlayerData` : regroupe tout ce qui précède, plus les recettes connues et les compteurs de partie.

Chaque classe expose `to_dict()` et `from_dict()`. La sauvegarde est la simple sérialisation de
`Game.to_dict()`, accompagnée de métadonnées (nom, niveau, jour, zone, mode, temps de jeu) qu'affiche
l'écran de chargement. Elle porte un numéro de version (`SaveSystem.VERSION`) pour pouvoir migrer les
anciennes sauvegardes.

## Monde (`src/world/`, `src/game/`)

- `GameWorld` (`scenes/game.tscn`) assemble la zone courante, le joueur, la caméra, la lumière, le
  cycle jour/nuit, l'interface et les effets d'écran. Il gère aussi les voyages, la mort, la
  réapparition et l'apparition des ennemis, dont ceux qui ne sortent que la nuit.
- `ZoneBuilder` génère une zone à partir de sa définition (biome, taille, ressources, conteneurs,
  ennemis, décors). La génération est **déterministe** : une même graine redonne toujours la même
  carte. Chaque élément porte une clé stable, ce qui permet de mémoriser son état.
- `Zone` contient le décor, les objets interactifs, les constructions, les ennemis et une grille A*
  (une case par mètre) pour la navigation. Son état modifiable (ressources récoltées, caisses
  fouillées, ennemis tués, sacs au sol, constructions) est recopié dans `Game.zone_state()` par
  `store_state()`. Les zones d'expédition se renouvellent après `reset_hours`.
- `interactables/` regroupe tout ce que le joueur peut utiliser avec E : ressources, caisses, sacs,
  points d'eau et sorties de zone. Ils héritent tous de `Interactable`.
- `structures/` : `Structure` est un élément construit, avec ses points de vie, ses paliers bois,
  pierre et métal, et son éventuelle fonction (lumière, rangement, atelier, couchage, eau). Le
  `BuildController` gère le placement sur la grille, avec un fantôme vert ou rouge.
- `DayNight` règle le soleil, la lune, le brouillard et l'étalonnage selon l'heure. `CameraRig`
  fournit la vue plongeante, avec suivi amorti, anticipation vers la souris, zoom et tremblements.

## Personnages (`src/entities/`)

- `Player` (CharacterBody3D) s'occupe de la présence physique : déplacements, visée à la souris, et
  une machine à états (libre, attaque, récolte, action chronométrée, rechargement, esquive, sommeil,
  mort). Ses données persistantes sont dans `Game.player`.
- `Enemy` est une machine à états partagée par tous les ennemis : repos, errance, enquête, poursuite,
  attaque, récupération, étourdissement, fuite, repositionnement, rechargement, cri, mort.
  - Perception : vue (distance, champ de vision, ligne de vue, nuit, discrétion) avec une vigilance
    qui monte progressivement, et ouïe via `Events.noise_emitted`.
  - Déplacement : en ligne droite si le chemin est dégagé, sinon par A*.
  - Bloqué par une construction pendant une poursuite, l'ennemi attaque le mur ou la porte.
  - Le champ `behavior` de `enemies.json` active les comportements spéciaux : bond, démolition,
    explosion, cri d'alerte, meute, esquive, tir à distance.
- `HumanoidModel` et `WolfModel` sont des squelettes articulés générés par code. Ils ont la même
  interface (`play_action`, `hit_reaction`, `die`…) : l'IA ne fait pas de différence entre un loup et
  un infecté.

## Interface (`src/ui/`)

- `MainMenu` est une scène 3D vivante. On y trouve : Continuer, Nouvelle partie (nom, mode,
  emplacement), Charger ou supprimer une partie, Paramètres et Quitter.
- `GameUI` contient le HUD permanent et un seul écran ouvert à la fois. Tant qu'un écran est ouvert,
  les commandes de jeu sont bloquées. Les écrans héritent de `UIScreen` : inventaire, fabrication,
  construction, carte, personnage, pause, sommeil et mort.
- `SettingsPanel` est partagé par le menu principal et le menu pause. Chaque changement s'applique et
  s'enregistre immédiatement.
- La fenêtre de référence fait 1920x1080, avec un étirement `canvas_items` et `expand` :
  l'interface s'adapte à toute résolution et à tout format d'écran.

## Rendu (`src/render/`, `assets/shaders/`)

- `MeshBuilder` assemble des primitives low-poly à l'ombrage plat : boîtes, troncs de pyramide,
  cylindres et cônes, membres, volumes bosselés (rochers, feuillages) et brins d'herbe. `ModelFactory` en tire tous les modèles (arbres, bâtiments, véhicules, mobilier,
  objets tenus en main) et les met en cache selon le modèle et la variante.
- Les shaders maison servent au sol, à l'herbe agitée par le vent (elle s'écarte autour du joueur),
  à l'eau, aux personnages (flash à l'impact, dissolution des corps, yeux luisants) et aux effets
  d'écran : vignette, grain, flash de dégâts, alerte de santé basse, voile toxique, fondus et
  luminosité.
- Les couleurs par sommet sont écrites en sRGB : les shaders les convertissent en espace linéaire, et
  les `StandardMaterial3D` utilisent `vertex_color_is_srgb`.
- `Effects` produit les gerbes de particules (éclats de bois et de pierre, sang, étincelles…), le
  feu, les traçantes, les éclairs de bouche, les taches de sang et les textes flottants.

## Couches physiques

| Couche | Usage |
|---|---|
| 1 `world` | Décor, sol, obstacles |
| 2 `player` | Joueur |
| 3 `enemies` | Ennemis |
| 4 `interactables` | Ressources, caisses, sacs, sorties |
| 5 `structures` | Constructions du joueur |
| 6 `projectiles` | Réservée |

## Faire évoluer le jeu

| Pour ajouter… | Il faut… |
|---|---|
| Un objet | Une entrée dans `items.json`, puis une icône (`tools/gen_icons.py`, sinon l'icône « inconnu » s'affiche). |
| Une recette | Une entrée dans `recipes.json` (ingrédients, résultat, `station` facultative, niveau, durée, expérience). |
| Un ennemi | Une entrée dans `enemies.json` (statistiques, perception, apparence, table de butin `loot`, `behavior` facultatif), puis l'ajouter aux `enemies` d'une zone dans `zones.json`. |
| Une zone | Une entrée dans `zones.json` (biome, niveau, conditions d'accès, position sur la carte, ressources, conteneurs, ennemis). |
| Une structure | Une entrée dans `structures.json`, plus son modèle dans `ModelFactory`. |
| Un son | Un générateur dans `tools/gen_sounds.py`, ou directement un `.wav` dans `assets/sounds/`. Il se joue avec `Audio.play("nom")` ou `Audio.play_3d("nom", position)`. |

Après tout ajout d'un `class_name`, lancez `godot --headless --path game --import` pour que Godot
l'enregistre, puis `tools/run_tests.sh`.
