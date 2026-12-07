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
3. **Les systèmes communiquent par événements.** L'autoload `Events` expose 20 signaux globaux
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
| `Audio` | Bus de mixage (musique, effets, ambiance, interface), sons 2D et 3D mutualisés, variantes aléatoires (`nom_1.wav`, `nom_2.wav`…), fondu de musique, deux fonds d'ambiance (jour et nuit) mêlés selon l'heure, pas selon la surface, boucles positionnées. Voir « Son ». |
| `UITheme` | Construit par code le thème Godot de toute l'interface : polices, couleurs, styles. |
| `Game` | État de la partie en cours : `PlayerData`, horloge, zone courante, état de chaque zone, file de fabrication, voyages, mort. C'est la source de vérité. |
| `SaveSystem` | Sauvegarde JSON en 3 emplacements. L'écriture est atomique (fichier `.tmp`, puis renommage) et une copie `.bak` est conservée. Sauvegarde automatique toutes les 3 minutes et en quittant. Un invité enregistre seulement son survivant, dans `coop_character.json`. |
| `Net` | Session multijoueur : héberger, inviter, rejoindre, quitter, liste des joueurs, poignée de main. Son nœud enfant `Sync` (`NetSync`) porte toute la synchronisation du monde. |
| `Perf` | Mesure des performances : affichage F3 et banc d'essai. Voir [Performances](#performances). |

## Modèle de données (`src/core/`)

- `ItemDef` : définition statique d'un objet, issue de `items.json`. Sa rareté (`rarity()`) se
  déduit de sa valeur (`RARITY_THRESHOLDS`), sauf `"rarity"` explicite dans les données. `ItemStack` : une pile possédée,
  avec sa quantité, sa durabilité et les munitions chargées.
- `Inventory` : emplacements, filtres (équipement, ceinture), empilement, poids, tri, transferts.
  Il sert pour le joueur, les coffres, les caisses et les sacs au sol.
- `PlayerStats` : santé, faim, soif, énergie et endurance, leur évolution dans le temps, et les
  effets dérivés (affamé, épuisé, surchargé…) qui modifient vitesse, endurance et régénération.
- `StatusEffects` : catalogue des effets d'état (saignement, infection, intoxication, air toxique…).
- `Progression` : expérience, niveaux, points et rangs de compétence.
- `PlayerData` : regroupe tout ce qui précède, plus les recettes connues, les compteurs de partie
  et les caches signalées par les carnets (`rumors`, identifiants de zones).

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
  - Les ajouts purement visuels (charpentes des bâtiments, herbe, habillage de la ville et de la
    zone industrielle : cours, allées, trottoirs, bennes, clôtures, conteneurs maritimes,
    palettes, tuyaux, déchets) utilisent **leur propre tirage aléatoire** : la suite de la zone
    n'est pas décalée, donc ressources, caisses et ennemis des parties existantes restent en place,
    et la densité de végétation choisie par un joueur ne change rien pour les autres.
  - L'habillage avec collision est posé en dernier, seulement sur des cases libres, loin de
    l'arrivée, des sorties, des ennemis prévus, des constructions et des sacs (`_dress_free`).
  - `_dress_biome()` donne à chaque lieu ses objets typiques et une entrée reconnaissable :
    fougères (en `MultiMesh`, un lot par teinte) et troncs couchés en forêt, lanternes allumées
    au refuge, tas de gravats en carrière, voitures calcinées en ville, cuves en zone
    industrielle, miradors, hérissons et barbelés au bunker, fûts qui fuient, arbres morts et
    ossements au cratère. `_dress_ground_wild()` varie le sol des lieux sauvages (litière,
    ornières, dalles, traînées brûlées). Les objets qui dépendent d'un réglage du joueur (nombre
    de fougères) ont leur propre tirage, pour que les objets solides soient les mêmes chez tous
    les joueurs d'une partie.
  - `PoiBuilder` pose, juste après l'habillage du sol, les **lieux à découvrir** de la zone
    (`"poi"` dans `zones.json` : camp, carambolage, hélicoptère, chacun avec sa probabilité), sa
    **cache secrète** (`"stash"` : table de butin) et ses **ressources rares** (`"rare"`). Il tire
    avec son propre générateur, dérivé de l'identifiant et de la graine de la zone, et ses
    conteneurs ont des clés à part (`p…`, `stash`) : les clés et positions des parties
    existantes ne bougent pas. Les gardes de chaque lieu s'ajoutent aux ennemis prévus.
    `PoiBuilder.stash_area()` donne le secteur (jamais au sud, côté arrivée) et la zone de
    recherche de la cache sans construire la zone : c'est ce qu'indiquent les carnets.
- `Zone` contient le décor, les objets interactifs, les constructions, les ennemis et une grille A*
  (une case par mètre) pour la navigation. Son état modifiable (ressources récoltées, caisses
  fouillées, ennemis tués, sacs au sol, constructions) est recopié dans `Game.zone_state()` par
  `store_state()`. Les zones d'expédition se renouvellent après `reset_hours`.
- `interactables/` regroupe tout ce que le joueur peut utiliser avec E : ressources, caisses, sacs,
  points d'eau et sorties de zone. Ils héritent tous de `Interactable`.
- `structures/` : `Structure` est un élément construit, avec ses points de vie, ses paliers bois,
  pierre et métal, et son éventuelle fonction (lumière, rangement, atelier, couchage, eau). Le
  `BuildController` gère le placement sur la grille, avec un fantôme vert ou rouge qui glisse vers
  la case visée (`GHOST_FOLLOW`) et tourne en douceur. Une grille au sol (`build_grid.gdshader`)
  s'estompe autour du curseur, se limite à la zone constructible et remplit l'emprise de l'élément
  (`_footprint_rect`). `Structure.play_build_anim()` fait sortir l'élément de terre (le plancher
  s'étale), `play_upgrade_anim()` marque une amélioration ; les deux se jouent aussi chez les
  autres joueurs.
- `Exploration` (fonctions statiques) : lecture d'un carnet (`read_note` : choisit une cache encore
  pleine dans une zone à portée du niveau du joueur, de préférence la zone courante), cache
  trouvée, lieu découvert (annoncé une fois par réinitialisation, `state["found"]`).
- `CheatCodes` (nœud de `GameWorld`) : codes tapés au clavier, lus dans `_input` sauf quand un
  champ de saisie a le focus. Les chiffres sont reconnus par la position de la touche (AZERTY sans
  Maj). `HUGO44` bascule `Player.god_mode` (aucun dégât, santé maintenue au maximum, non sauvegardé)
  et, à l'activation, donne les armes manquantes chargées, deux piles de chaque munition et la
  meilleure pièce de chaque emplacement d'équipement (l'ancienne retourne dans le sac).
- `EventDirector` (nœud `Events` de `GameWorld`) : découverte des lieux à l'approche et
  **événements du monde**, tirés par l'hôte toutes les heures de jeu après un délai de grâce, avec
  un temps de recharge (`airdrop` et `horde` dans `zones.json`, chance par heure).
  - Largage : avion, caisse et parachute qui descendent pendant `FALL_TIME`, cercle de chute au
    sol, puis conteneur `airdrop` avec fumigène. La caisse est inscrite dans `state["drops"]`
    (au plus `MAX_DROPS`) et reconstruite par `ZoneBuilder._restore_drops()` ; sa chute fait du
    bruit pour l'IA.
  - Horde : 3 + difficulté (+0 à 2) infectés apparaissent à 40-60 m d'un survivant, hors de vue,
    et marchent sur le plus proche (`_steer_horde`). Ils ne s'endorment pas loin des joueurs
    (`Enemy.horde`) tant que la horde est active.
  - `markers()` fournit les repères affichés par `WorldMarkers` : zone de recherche d'une cache
    signalée, caisses pleines, horde à son arrivée.
- `DayNight` règle le soleil, la lune, le brouillard et l'étalonnage selon l'heure, puis
  applique l'identité du lieu (`BiomeLook`, voir Rendu). `CameraRig`
  fournit la vue plongeante, avec suivi amorti, anticipation vers la souris et dans le sens de la
  marche, zoom (la vue est moins plongeante de près), champ un peu plus large en course et
  tremblements lissés.

## Son (`src/autoload/audio.gd`, `src/game/ambience_director.gd`)

- **Bus** : `Music` (menus), `SFX` (effets, pas, armes), `Ambience` (fonds, événements et boucles
  d'ambiance), `UI`. Chacun suit son curseur de volume (`Settings` > audio).
- **Voix** : 32 lecteurs 3D pour les effets, 10 pour l'ambiance, 12 lecteurs 2D. `play_3d` prend
  une voix libre (sinon la plus ancienne) et ignore un son au-delà de 60 m de l'écouteur
  (`Audio.listener`, posé par le joueur local à 1,6 m au-dessus de lui ; la caméra plongeante
  est trop loin pour entendre juste).
- **Coût dans le navigateur** (mesuré avec une version instrumentée) : lancer un son coûte environ
  0,5 ms de script, et 1 à 1,5 ms à sa première lecture, quand le navigateur le décode. Charger
  un son et ses variantes coûtait 5 à 10 ms à sa première demande, en pleine partie :
  `Audio.preload_all()` les charge tous à l'ouverture d'une partie, derrière l'écran noir.
- **Mixage** : un son proche est joué au plafond de sa voix (`max_db` = 0 dB pour les effets).
  Plusieurs sons proches s'additionnent : un même effet ne part donc que deux fois par fenêtre
  de 120 ms (plombs qui touchent trois infectés, horde alertée d'un coup), et les bus `SFX` et
  `Ambience` gardent 3 dB de marge (`BUS_TRIM_DB`). Mesuré avec le parcours sonore : un tir de
  fusil à pompe à bout portant au milieu d'une horde culmine vers -3 dBFS aux réglages par défaut,
  et autour de 0 dBFS avec tous les volumes au maximum (contre +5,7 dB avant ces deux règles).
  Les effets de bus (limiteur...) ne servent à rien ici : la version Web les ignore.
- **Fonds d'ambiance** : `set_ambience(jour, nuit)` puis `set_night_mix(0..1)` ; fondu à puissance
  constante, lissé (un saut d'heure au réveil prend environ 3 s). Un changement de zone fait
  sortir l'ancien fond avant de lancer le nouveau. Les volumes ne sont envoyés au moteur que
  s'ils changent : dans le navigateur, chaque réglage passe par l'API Web Audio.
- `AmbienceDirector` (un par `GameWorld`) lit dans `zones.json` les fonds (`ambience`,
  `ambience_night`), les listes pondérées d'événements (`ambient_day`, `ambient_night`) et leur
  cadence (`ambient_interval`). Il règle le mélange jour/nuit d'après `Game.daylight()` et place
  chaque événement autour du joueur : distance et hauteur propres (oiseau dans les arbres, éboulis
  au loin…), ou près d'un ancrage relevé par `ZoneBuilder` (grenouilles et bulles au bord de
  l'eau ; grincements, gravats, volets, radio dans les bâtiments). Les événements sont joués chez
  chaque joueur pour lui seul : rien ne passe par le réseau.
- **Surfaces** : `ZoneBuilder._build_surface()` lit la texture de sol (route, gravier, terre,
  canal spécial) et y ajoute les planchers des bâtiments et les plans d'eau : un octet par case
  de 1 m dans `Zone.surface`. Les planchers construits s'inscrivent dans `Zone.floor_tiles` (bois,
  pierre ou métal selon le niveau). `Zone.footstep_surface()` renvoie la surface sous un
  personnage ; `Audio.footstep()` joue `step_<surface>`. Les pas des ennemis sont limités à
  14 m et à 2 par fenêtre de 0,25 s : une horde reste audible sans multiplier les voix. Ils se
  taisent quand la fenêtre compte déjà 3 autres effets (cris, coups, tirs) qui les couvriraient.
- **Boucles positionnées** : `Audio.attach_loop()` accroche un lecteur 3D en boucle à un nœud (feu
  de camp et fourneau, étang, mare toxique), avec un départ décalé.
- **Armes** : `sound`, `reload_sound`, `cycle_sound` (pompe, culasse) et `shell` (douille) dans
  `items.json`. Conteneurs : `LootContainer.OPEN_SOUNDS`. Construction :
  `Structure.place_sound()` (bois, pierre, métal).
- **Génération** : `tools/gen_sounds.py` synthétise tous les sons (bruit filtré, oscillateurs,
  formants pour les voix, réverbération par convolution). Les générateurs ajoutés ensuite sont
  appelés après les anciens : les fichiers existants restent identiques à l'octet près. Les
  nouveaux sons ont une attaque nette et leur queue silencieuse est coupée, pour alléger la
  version Web (compression QOA à l'import).
- **Vérification** : `Database._validate_sounds()` signale tout son cité mais absent ;
  `tests/sound_tour.tscn` enregistre la sortie du bus principal pendant une promenade.

## Personnages (`src/entities/`)

- `Player` (CharacterBody3D) s'occupe de la présence physique : déplacements, visée à la souris, et
  une machine à états (libre, attaque, récolte, action chronométrée, rechargement, esquive, sommeil,
  mort). Ses données persistantes sont dans `Game.player`.
- `Enemy` est une machine à états partagée par tous les ennemis : repos, errance, enquête, poursuite,
  attaque, récupération, étourdissement, fuite, repositionnement, rechargement, cri, mort, au sol.
  - Perception : vue (distance, champ de vision, ligne de vue, nuit, discrétion) avec une vigilance
    qui monte progressivement, et ouïe via `Events.noise_emitted`.
  - Déplacement : en ligne droite si le chemin est dégagé, sinon par A*.
  - Bloqué par une construction pendant une poursuite, l'ennemi attaque le mur ou la porte.
  - Le champ `behavior` de `enemies.json` active les comportements spéciaux : bond, démolition,
    explosion, cri d'alerte, meute, esquive, tir à distance.
  - Attaques à tour de rôle : `Enemy.TOKEN_BUDGET` jetons par cible (le colosse en prend deux). Un
    ennemi au corps à corps sans jeton tourne autour de sa cible (`_encircle`) à `_ring_radius()`,
    face à elle ; il ne frappe que si le joueur vient au contact. Après une attaque, il cède son
    jeton si un autre attend. Les jetons sont rangés par cible dans un dictionnaire statique.
  - Lisibilité : au début d'une attaque (signal `action_started`, donc aussi chez les invités), la
    zone touchée est dessinée au sol (`Effects.telegraph_mesh`, `telegraph.gdshader`) et se
    remplit jusqu'à l'impact.
  - Coups reçus : `take_hit` reçoit la classe de l'arme, l'arrêt sur image, la mise à terre et
    l'interruption ; `_hit_fx` choisit giclée, son et étincelles (protection) selon la classe. La
    chute à la mort suit la direction du dernier coup (diffusée aux invités).
- Combat du joueur (`Player`) : verrouillage doux (`_soft_lock`) et pas vers la cible pendant la
  préparation ; enchaînement de trois coups (`_combo_anim`, le dernier est un coup final) ;
  identité des armes dans `_damage_enemy` (saignement, mise à terre, perforation, interruption,
  attaque surprise `backstab`) ; esquive possible après l'impact d'un coup ou pendant un
  rechargement, mémorisée si demandée avant l'impact. Un coup qui arrive pendant l'invulnérabilité
  d'une esquive et qui aurait touché le joueur là où elle a commencé (`dodge_origin`) est une
  esquive parfaite : `NetSync.expose_enemy` déséquilibre l'attaquant chez l'hôte.
- `HumanoidModel` et `WolfModel` ont la même interface (`play_action`, `hit_reaction`, `die`…) :
  l'IA ne fait pas de différence entre un loup et un infecté. L'objet tenu suit l'os de la main par
  un `BoneAttachment3D`.
  - **Corps des humains** : 18 personnages du pack CC0 « Scitizia : pessoas »
    (`assets/characters/`, environ 950 sommets et 1 190 triangles chacun, texture peinte de
    256 x 512 px). `tools/build_characters.py` les prépare une fois pour toutes : bras le long du
    corps en pose de repos, avant vers -Z, taille du jeu, os renommés comme ceux de l'animation
    (`hips`, `spine`, `chest`, `neck`, `head`, `clavicle_l`…), position de repos de chaque sommet
    en second jeu d'UV. Il mesure aussi chaque corps (tête, torse, peau, luminosité des
    vêtements) dans `data/characters.json` et code dans l'alpha de la texture la zone de chaque
    pixel (haut, bas, chaussures, peau, cheveux, blanc des yeux, pupille, bouche).
  - **Choix du corps** : `CharacterBodies` (`src/entities/character_bodies.gd`) répartit les corps
    par rôle (joueur, coéquipiers, survivants, infectés, pillards, soldats…). Le corps d'un ennemi
    dépend d'une graine tirée de son type, de son point d'apparition et de sa position : il est le
    même chez l'hôte et chez les invités.
  - **Variantes** (`character_tex.gdshader`) : vêtements reteints selon l'équipement porté
    (en gardant les plis peints), salissures, boue en bas des jambes, sang, peau grise, yeux
    laiteux et cheveux ternes des infectés, bandana des pillards, flash d'impact, dissolution à
    la mort.
  - **Accessoires** (casques, masque à gaz, gilets porte-plaques, sacs) : générés par code et
    ajustés aux mesures de chaque corps, sur un maillage pondéré à part. Sous un casque, le haut
    de la tête du corps est masqué (`hat_clip`) pour que les cheveux ne traversent pas.
  - **Loups** : `WolfModel` reste construit par `SkinnedRig` (`src/render/skinned_rig.gd`) : tubes
    d'anneaux elliptiques (`MeshBuilder.loft`) pondérés sur un ou deux os, couleurs de sommet lues
    par `character.gdshader`.
  - Un liseré de lumière (`character_rim`, réglé par `DayNight`) détache les silhouettes la nuit.
  - **Animation procédurale** : la cadence de marche découle de la longueur du pas, ce qui évite que
    les pieds glissent. Le genou plie pendant que la jambe revient vers l'avant. Le bassin tourne et
    se balance, le buste et la tête compensent. Le corps s'incline à l'accélération et dans les
    virages. Au repos, le poids passe d'une jambe à l'autre et le regard erre. À la mort, les genoux
    lâchent avant la chute. Le signal `footstep` cale le son des pas sur les appuis (joueur et
    coéquipiers) ; le bruit entendu par les ennemis garde son propre rythme.
  - **Actions à images-clés** (`ACTIONS`) : coups (dont revers, coup final, fente), récolte,
    soins, roulade, titubation et mise à terre. La clé `pelvis` fait pivoter tout le corps autour
    du bassin : roulade (un tour complet, ramené à zéro ensuite) et chute sur le dos.
    `hit_reaction` penche le buste dans le sens du coup, `hitstop` fige brièvement l'animation à
    l'impact.
- Évitement entre ennemis : `Zone.refresh_crowd()` relève une fois par pas de physique les positions
  et rayons des ennemis vivants ; chaque ennemi les parcourt (un pas sur deux, en alternance).
  `GameWorld.players()` est calculé une fois par image.

## Interface (`src/ui/`)

- `MainMenu` est une scène 3D vivante. On y trouve : Continuer, Nouvelle partie (nom, mode,
  emplacement), Charger ou supprimer une partie, Rejoindre une partie, Paramètres et Quitter.
- `GameUI` contient le HUD permanent et un seul écran ouvert à la fois. Tant qu'un écran est ouvert,
  les commandes de jeu sont bloquées. Les écrans héritent de `UIScreen` : inventaire, fabrication,
  construction, carte, personnage, multijoueur, pause, sommeil et mort. `CoopHud` affiche le
  groupe et la discussion en multijoueur.
- Animations : `UIScreen.open()` et `request_close()` font un fondu avec une légère mise à
  l'échelle (0,18 s / 0,11 s). La fermeture est logiquement immédiate (signal `closed`, souris
  rendue au jeu) ; seul le fondu se poursuit. Passer d'un écran à l'autre par les onglets
  (`UITheme.NAV_SCREENS`) ne refait pas le fondu du fond.
- `ItemSlot` se dessine lui-même (`_draw`) : dégradé, teinte de catégorie, ombre de l'icône. Une
  case s'éclaire au survol (`lift`) et brille brièvement quand son contenu augmente (`pulse()`).
  `ItemTooltip.build()` produit l'infobulle et le panneau de détails : les lignes de
  `ItemDef.describe_stats()` deviennent un tableau, avec l'écart par rapport à l'objet porté au même
  emplacement ou à l'arme en main.
- `ItemSlot` marque la rareté d'un objet d'un coin coloré, `ItemTooltip` l'écrit à côté de la
  catégorie. Les notifications d'objets reçus prennent la couleur de leur rareté.
- `WorldMarkers` dessine les repères de `EventDirector.markers()` : losange avec nom et distance
  au-dessus du lieu, ou flèche au bord de l'écran quand il est hors champ (marges plus larges en
  haut et en bas pour ne pas couvrir le HUD), et cercle au sol autour de la zone de recherche
  d'une cache. La carte marque d'une croix les zones où une cache est signalée.
- Le HUD redessine ses jauges (`VitalBar`, `RingGauge`, `DayTrack`) uniquement quand la valeur
  affichée change. Il ne refait pas tout le tracé à chaque image.
- `SettingsPanel` est partagé par le menu principal et le menu pause. Chaque changement s'applique et
  s'enregistre immédiatement.
- La fenêtre de référence fait 1920x1080, avec un étirement `canvas_items` et `expand` :
  l'interface s'adapte à toute résolution et à tout format d'écran.

## Rendu (`src/render/`, `assets/shaders/`)

- **Style rétro 32 bits** (`Retro`, `src/render/retro.gd`) : l'image 3D est calculée en basse
  définition (réglage « Pixellisation » : 400, 300 ou 220 lignes) puis agrandie au plus proche
  voisin ; `retro.gdshaderinc` cale les sommets sur cette grille (léger tremblement des
  polygones, comme sur les consoles de l'époque) ; éclairage diffus simple (`light()` de chaque
  shader), textures filtrées au plus proche ; `screen_fx.gdshader` réduit les couleurs avec un
  tramage ordonné. `DayNight` relève un peu saturation, exposition et brume pour ce rendu.
- `MeshBuilder` assemble des primitives low-poly à l'ombrage plat : boîtes, troncs de pyramide,
  cylindres et cônes, membres, rochers taillés (`rock` : volume recoupé par des plans, mousse
  sur les faces tournées vers le ciel), plans de feuillage texturés (`card`) et brins d'herbe. Il
  assemble aussi des tubes lissés à poids d'os multiples (`loft`) pour les loups et les
  accessoires des personnages.
- **Feuillage** (`foliage.gdshader`, atlas `assets/textures/foliage.png` dessiné par
  `tools/build_foliage.py`) : rameaux de pin en verticilles, bouquets de feuilles des bouleaux et
  des buissons, touffes d'herbes hautes et frondes de fougère sont des plans découpés (deux faces,
  normales « en boule » pour un éclairage doux du volume), teintés par la couleur de sommet,
  balancés par le vent et ajourés devant le joueur comme les autres objets hauts.
- Véhicules : berlines à profil taillé (`_car_body` : caisse et habitacle extrudés depuis un
  profil latéral, vitres, montants, roues, pare-chocs, phares et feux) ; la carcasse brûlée
  reprend le même modèle. `ModelFactory` en tire tous les modèles (arbres, bâtiments, véhicules, mobilier,
  objets tenus en main) et les met en cache selon le modèle et la variante.
- Les shaders maison servent au sol, à l'herbe agitée par le vent (elle s'écarte autour du joueur),
  à l'eau, aux personnages (flash à l'impact, dissolution des corps, yeux luisants) et aux effets
  d'écran : vignette, grain, flash de dégâts, alerte de santé basse, voile toxique, fondus et
  luminosité.
- Les couleurs par sommet sont écrites en sRGB : les shaders les convertissent en espace linéaire, et
  les `StandardMaterial3D` utilisent `vertex_color_is_srgb`.
- **Matériaux photographiques** (CC0, ambientCG, liste dans `assets/textures/CREDITS.md`) :
  `tools/build_textures.py` télécharge les matériaux, les réduit et les range en deux tableaux de
  textures par groupe (`ground_*`, `props_*`) : couleur + hauteur, normale (format OpenGL) +
  rugosité. Il écrit aussi `assets/shaders/*_layers.gdshaderinc` : indice de chaque couche, couleur
  moyenne, part de teinte, échelle (mètres par motif) et grain.
  - Objets : le matériau d'une face est la couche `MeshBuilder.layer` (BOIS, ÉCORCE, ROCHE…),
    codée dans l'alpha de la couleur de sommet (`1 - couche / 16`) ; `prop.gdshader` projette la
    texture selon l'axe dominant de la face, dans le repère de l'objet, et la teinte par la couleur
    de sommet (le grain du matériau est gardé).
  - Sol : `ground.gdshader` mélange deux herbes (échelles et orientations différentes, contre la
    répétition) puis terre, gravier, route et sol contaminé selon la texture de « splat » ; les
    transitions suivent la hauteur de chaque matériau.
  - Le rendu Compatibilité ne décode pas le sRGB des tableaux de textures : les shaders le font.
  - Paramètre global `surface_detail` (1 = couleurs, 2 = relief et rugosité) et filtrage
    anisotrope (`Materials.set_anisotropic()`, qui réécrit les shaders) selon « Qualité des
    textures ».
- **Ciel d'ambiance** (`assets/shaders/ambient_sky.gdshader`, effets « Élevés » et plus) : jamais
  affiché, il fournit la lumière ambiante et les reflets. Il n'utilise pas la direction du soleil,
  pour que la lumière ambiante ne soit recalculée que lorsque ses couleurs changent
  (`DayNight._update_sky`). En dessous, couleur ambiante unie compensée.
- **Identité des lieux** : `BiomeLook` (`src/render/biome_look.gd`) regroupe les teintes du
  soleil, de l'ambiance et du brouillard, la densité de brouillard, la brume au ras du sol
  (brouillard de hauteur), l'étalonnage, le regain de lune la nuit (`night_lift`) et
  l'atmosphère d'un lieu ; `BiomeLook.menu()` sert au menu principal. `Atmosphere`
  (`src/render/atmosphere.gd`) fabrique les nappes de brume (`fog_bank.gdshader` : quad
  transparent sans écriture de profondeur, bruit qui dérive, bords et abords de la caméra
  effacés) et les particules en suspension (cendre, poussière, pollen, spores) qui suivent le
  joueur et s'effacent près de la caméra.
- `Effects` produit les gerbes de particules (éclats de bois et de pierre, sang, étincelles…), le
  feu, les traçantes, les éclairs de bouche, les taches de sang et les textes flottants.

## Multijoueur (`src/autoload/net.gd`, `src/net/`)

Coopération pair-à-pair jusqu'à 4 joueurs, sans serveur dédié, avec l'API multijoueur haut niveau
de Godot (`MultiplayerPeer` et RPC).

### Transports

| Transport | Plateforme | Connexion |
|---|---|---|
| WebRTC (`WebRTCMultiplayerPeer`) | Navigateur (et PC avec l'extension webrtc-native) | Signalisation manuelle : l'offre de l'hôte et la réponse de l'invité (SDP + candidats ICE) sont compressées dans des codes `CENDRES-<taille>.<base64>` (`NetCode`) que les joueurs s'échangent. Serveurs STUN publics, pas de TURN. Un code par invité. |
| ENet (`ENetMultiplayerPeer`) | PC | Adresse IP, port 24565 en UDP. |

La topologie est en étoile : l'hôte a l'id 1 et relaie les messages entre invités. Tous les RPC
sont déclarés sur `/root/Net` et `/root/Net/Sync`, deux nœuds présents dans toutes les scènes : les
changements de scène ne cassent jamais les chemins RPC.

### Qui fait foi

- **L'hôte** fait foi pour le monde : génération des zones (graine), apparition et IA des ennemis,
  horloge, voyages, dégâts subis par les constructions. Les invités affichent des ennemis
  « marionnettes » (`Enemy.puppet`) qui suivent des instantanés de position et rejouent les actions
  (attaques, cris, morts) annoncées par l'hôte.
- **Chaque joueur** fait foi pour son survivant (position, santé, inventaire, progression) et pour
  ses propres actions sur le monde : récolter, fouiller, construire, déplacer des objets dans un
  coffre. Il les applique tout de suite chez lui et les diffuse.
- Les coups portés par un invité à un ennemi sont prédits localement (effet d'impact, barre de vie),
  puis envoyés à l'hôte, qui les applique (dégâts plafonnés) et attribue l'expérience au tireur.
- Les ennemis visent le joueur le plus proche (`GameWorld.players()` : le joueur local et les
  `RemotePlayer`, tous dans le groupe `players`). Les dégâts infligés à un avatar distant sont
  envoyés à son propriétaire.

### Arrivée d'un invité et voyages

1. L'invité se connecte et envoie `_hello` (version du protocole, nom souhaité).
2. L'hôte répond `_welcome` avec la liste des joueurs et un paquet compressé : zone, état de la zone
   (graine, ressources, caisses, constructions, sacs), heure, ennemis vivants et position de l'hôte.
3. L'invité charge son survivant (`coop_character.json`, ou un équipement de départ) et reconstruit
   la même zone grâce à la génération déterministe.

Quand l'hôte voyage, il prévient le groupe (`_travel_begin`), charge la nouvelle zone, puis envoie
le même paquet à chacun (`_zone_init`). Tous les messages portent l'identifiant de la zone. Un invité
met en attente ceux qui arrivent pendant un chargement et ignore ceux d'une autre zone.

### Objets partagés

Chaque objet modifiable a un identifiant stable :

- ressources et caisses : leur clé de génération ;
- constructions et sacs au sol : un `uid` créé à leur apparition et enregistré dans la sauvegarde.

Les inventaires partagés (coffres `s:<uid>`, sacs `b:<uid>`, caisses `c:<clé>`, y compris celles
des lieux, la cache et les caisses larguées) sont enregistrés auprès de `NetSync`.

Les lieux et la cache se déduisent de la graine de la zone, que l'invité reçoit avec son état : ils
sont identiques chez tous. Les événements du monde ne sont tirés que par l'hôte et envoyés par
`world_event_send` ; l'invité ajoute la caisse à l'état de sa zone et joue la même chute, et les
infectés de la horde lui arrivent comme les autres ennemis de l'hôte. Un invité ne connaît pas la
graine des zones où il n'est pas : un carnet lu par lui ne donne alors pas de direction. Une modification marque l'inventaire, qui est renvoyé en entier à la fin de
l'image : plusieurs changements dans la même image partent en un seul message.

### Fréquences d'envoi

| Message | Fréquence | Mode |
|---|---|---|
| Avatar (position, visée, course, lampe…) | 15 par seconde | non fiable, ordonné |
| Instantané des ennemis | 10 par seconde | non fiable, ordonné |
| Heure | toutes les 2 s | non fiable |
| Apparence d'un avatar (vêtements, objet en main) | à chaque changement, et toutes les 3 s | fiable |
| Actions, dégâts, constructions, inventaires, discussion | à l'événement | fiable |

### Version Web

- Rendu `gl_compatibility` (WebGL 2) partout : le jeu n'est publié qu'en version navigateur, et
  l'éditeur affiche ainsi exactement le rendu des joueurs. Ce rendu n'a ni SSAO, ni SSIL, ni FXAA :
  l'anticrénelage est en MSAA.
- Export sans threads : aucun en-tête COOP/COEP n'est requis, le jeu fonctionne sur GitHub Pages.
- Dans le navigateur, les réglages de fenêtre sont masqués et les polices ne contiennent que les
  caractères des polices fournies : pas de symboles hors de ces polices dans l'interface.

### Tests

`tests/net_test.gd` lance deux instances (`tools/run_net_test.sh`) reliées par ENet. L'hôte envoie
des commandes de test à l'invité (`Net.send_test`) et vérifie le résultat des deux côtés.
`tools/web_coop_test.js` vérifie la connexion par codes entre deux onglets Chromium. Dans la version
navigateur, `Net` expose l'état de la session (rôle, joueurs, derniers messages) dans la propriété
`window.cendresStatus` (texte JSON), que le test lit.

## Couches physiques

| Couche | Usage |
|---|---|
| 1 `world` | Décor, sol, obstacles |
| 2 `player` | Joueur (et avatars des autres joueurs) |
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
| Un lieu à découvrir | Une entrée dans `PoiBuilder.TYPES` (nom, expérience, rayon), une fonction de construction `_build_<type>()` (`_box`, `_solid`, `_decor`, `_guard`), puis `{"id", "chance"}` dans les `poi` d'une zone. `Database` vérifie les identifiants. |
| Un événement du monde | Une branche dans `EventDirector.trigger()` et `on_remote_event()` (l'hôte décide, l'invité rejoue), puis sa chance par heure dans les `events` d'une zone. |
| Un son | Un générateur dans `tools/gen_sounds.py` (à appeler après les autres dans `main()`), ou directement un `.wav` dans `assets/sounds/`. Il se joue avec `Audio.play("nom")` ou `Audio.play_3d("nom", position)`. |
| Un événement d'ambiance | Une entrée dans `AmbienceDirector.EVENTS` (son, distance, hauteur, volume, ancrage), puis son nom et son poids dans `ambient_day` ou `ambient_night` d'une zone. |
| Un matériau de surface | Une ligne dans `GROUPS` de `tools/build_textures.py` (matériau ambientCG CC0, teinte, mètres par motif, grain), puis `python3 tools/build_textures.py <cache>` ; pour les objets, la constante de couche correspondante dans `MeshBuilder` (même ordre). |

Après tout ajout d'un `class_name`, lancez `godot --headless --path game --import` pour que Godot
l'enregistre, puis `tools/run_tests.sh`.

## Performances

Cible : 60 images par seconde à 1080p sur un PC de milieu de gamme (GTX 1660 Super ou RX 5600 XT,
Ryzen 5 3600), dans le navigateur.

- **Réglages graphiques** (`Settings.GRAPHICS_OPTIONS`, `Settings.PRESETS`) : préréglages Faible,
  Moyen, Élevé, Ultra et réglages indépendants. `Settings.apply_preset()` et
  `Settings.set_graphics()` tiennent le préréglage à jour (« Personnalisé » si aucun ne correspond).
  `DayNight.apply_quality()` applique ombres, halo, ciel d'ambiance, anticrénelage, détail des
  textures et niveaux de détail des personnages ;
  `Settings.vegetation_factor()`, `view_distance_factor()` et `particle_factor()` servent aux
  générateurs de zone et aux effets.
- **Mesure** (`Perf`) : un nœud de début (priorité minimale) et un nœud de fin (priorité maximale)
  encadrent les passes `_process` et `_physics_process` de tous les nœuds. Chaque image donne un
  échantillon : temps d'image, scripts, physique (et nombre de pas), rendu CPU et GPU (si le pilote
  le permet), appels de rendu, triangles, objets. Le moniteur `Performance.TIME_PROCESS` du moteur
  n'est pas utilisé : c'est le maximum de la dernière seconde, pas une moyenne.
- **Banc d'essai** : quatre séquences dont la durée est comptée en temps de jeu, pour un scénario
  identique quelle que soit la vitesse d'affichage. Lancement : *Paramètres > Graphismes*, argument
  `--benchmark` (avec `--quit` pour quitter à la fin), ou `?benchmark` dans l'adresse Web.
  `SaveSystem.disabled` empêche toute écriture pendant le banc d'essai.
- **Préchauffage des shaders** (`ShaderWarmup`, `src/render/shader_warmup.gd`) : à chaque
  chargement de zone, pendant l'écran noir. Le rendu Compatibilité compile une variante de shader la
  première fois qu'un objet est éclairé par une lampe ponctuelle, un projecteur ou une lampe à
  ombres, ou qu'un effet apparaît ; dans le navigateur, chaque compilation peut figer l'image. Le
  préchauffage place sous le sol, au pied du joueur, un petit objet par shader utilisé dans la scène
  (distinguant les objets instanciés), affiche un exemplaire de chaque effet, puis applique chaque
  combinaison de lumières pendant deux images.
- **Personnages** : environ 950 sommets et 1 190 triangles par humanoïde, plus ses accessoires.
  Les corps (`.glb`) sont importés avec leurs niveaux de détail ; le seuil `mesh_lod_threshold`
  suit la distance d'affichage (6 px en « Courte », 1 px en « Très longue »). Un matériau par
  personnage (couleurs, salissures, flash) ; le maillage des accessoires est partagé par un cache
  (même corps, mêmes accessoires). `Enemy.prebuild_models()` prépare les ennemis au premier
  chargement de zone, pour qu'une apparition en cours de partie ne fige pas l'image.
- **Pixellisation** : l'image 3D en 300 lignes (réglage « Moyenne ») divise par 13 environ le
  nombre de pixels calculés en 1080p ; c'est le réglage qui allège le plus le rendu.
- **Lumières éteintes = masquées** (`visible = false`) : une lampe à énergie nulle mais visible
  coûte quand même son ombre et une passe de rendu par objet éclairé. C'était le cas de la lampe
  torche, en permanence.
- **Effets** : une gerbe de particules = un seul nœud (couleurs tirées d'une palette par
  particule), deux matériaux partagés pour toutes les gerbes ; traçantes et taches de sang
  réutilisent leurs maillages. Le réglage « Particules » ajuste le nombre de particules.
- **Lieux à découvrir et événements** : en ville, la plus chargée, les lieux et leurs gardes
  ajoutent environ 9 appels de rendu et 0,7 ms de scripts et de physique par image (navigateur,
  rendu logiciel). Les gardes éloignés dorment comme les autres ennemis (`Enemy.SLEEP_DISTANCE`),
  sauf ceux d'une horde en marche. Les repères (`WorldMarkers`) ne se recalculent que tous les
  dixièmes de seconde, la découverte des lieux toutes les demi-secondes.
- **Écrans** : le fond de la carte est calculé une fois par session pendant le chargement ; les
  lignes de recettes de l'écran de fabrication sont créées une fois, puis seulement actualisées.
- Mesure du coût CPU seul, sans carte graphique : `godot --headless --fixed-fps 60 --path game --
  --benchmark --quit` (un pas de physique par image, rendu factice).
