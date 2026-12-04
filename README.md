# Cendres : Chroniques de Morneval

Jeu de survie post-apocalyptique pour PC (Windows 10/11), en 3D vue plongeante, jouable au
clavier et à la souris. Univers, graphismes, sons et code originaux.

> Trois ans après la Chute, la vallée de Morneval n'est plus que forêts noires, villes pillées
> et usines éventrées. Vous bâtissez un abri au bord d'un étang, puis vous vous aventurez
> toujours plus loin : la carrière, la ville de Vasseur, la zone industrielle Kessel, le
> cratère toxique et, pour les mieux équipés, le bunker militaire K-7.

- Moteur : **Godot 4.7.2** (GDScript typé, rendu Forward+ avec repli OpenGL, physique Jolt)
- Version du jeu : 0.1.0
- Langue : français

## Lancer le jeu

### Sous Windows, avec la build exportée

1. Décompressez `Cendres-0.1.0-windows-x64.zip`. Il contient `Cendres.exe`, le jeu complet en un
   seul fichier.
2. Double-cliquez sur `Cendres.exe`. Comme l'exécutable n'est pas signé, Windows SmartScreen peut
   afficher « Windows a protégé votre ordinateur » : cliquez sur « Informations complémentaires »,
   puis sur « Exécuter quand même ».

Configuration conseillée : carte graphique compatible Vulkan ou Direct3D 12. Sinon, le jeu
bascule automatiquement sur OpenGL 3.

### Depuis les sources

1. Installez [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/), version
   standard (pas la version .NET).
2. Ouvrez `game/project.godot` dans Godot, puis lancez le jeu avec **F5**.

### Produire soi-même l'exécutable Windows

1. Dans Godot, ouvrez *Éditeur > Gérer les modèles d'exportation*, puis téléchargez les modèles
   de la version 4.7.2.
2. Ouvrez *Projet > Exporter*, choisissez le préréglage **Windows** (déjà configuré dans
   `game/export_presets.cfg`), puis cliquez sur *Exporter le projet*.

En ligne de commande :

```bash
cd game && godot --headless --export-release "Windows" ../build/windows/Cendres.exe
```

Un préréglage **Linux** est aussi fourni.

### Fichiers du joueur

| Contenu | Emplacement sous Windows |
|---|---|
| Sauvegardes (3 emplacements, plus une copie `.bak` de secours) | `%APPDATA%\Cendres\saves\` |
| Paramètres et touches | `%APPDATA%\Cendres\settings.cfg` |
| Captures d'écran (F12) | `%APPDATA%\Cendres\screenshots\` |

## Commandes

Les touches de déplacement sont liées à leur **position** sur le clavier : on obtient **ZQSD** sur un
clavier AZERTY et **WASD** sur un clavier QWERTY, sans rien régler. Les flèches fonctionnent aussi.
Toutes les touches principales se réassignent dans *Paramètres > Commandes*.

| Action | Touche |
|---|---|
| Se déplacer | ZQSD / WASD / flèches |
| Viser, orienter le personnage | Souris |
| Attaquer, récolter, tirer | Clic gauche (maintenir pour enchaîner) |
| Épauler (arme à feu, plus précis) | Clic droit |
| Courir / se faufiler (moins de bruit, moins visible) | Maj / Ctrl |
| Esquiver (roulade) | Espace |
| Interagir : fouiller, ouvrir, boire, dormir, voyager | E (maintenir pour récolter) |
| Recharger / pivoter une construction | R |
| Lampe torche | F |
| Ceinture (objets en main) | 1 à 6 |
| Inventaire | Tab ou I |
| Fabrication / construction / carte / personnage | C / B / M / P |
| Zoom de la caméra | Molette |
| Pause | Échap |
| Sauvegarde rapide | F5 |
| Plein écran | F11 |
| Capture d'écran | F12 |

Dans l'inventaire : glisser-déposer pour déplacer, Ctrl + glisser pour prendre la moitié d'une pile,
Maj + clic pour un transfert rapide vers ou depuis un coffre, clic droit pour utiliser ou équiper,
et glisser hors du panneau pour jeter.

## Le jeu

### La boucle de survie

Vous explorez, récoltez et fouillez pour fabriquer de l'équipement, construire et améliorer votre
base, puis affronter des zones plus dangereuses. Chaque niveau gagné rapporte un point de compétence
et débloque de nouvelles recettes.

### Les jauges

| Jauge | Ce qui la fait baisser | Conséquences quand elle est basse |
|---|---|---|
| Santé | Coups, saignement, infection, faim ou soif à zéro | Mort à 0 |
| Faim | Le temps qui passe (environ 40 h de jeu, de pleine à vide) | Régénération stoppée, puis perte de santé |
| Soif | Plus rapide que la faim (environ 28 h de jeu) | Idem, plus vite |
| Énergie | La veille ; se recharge en dormant dans un couchage | Endurance réduite, déplacements ralentis |
| Endurance | Courir, frapper, esquiver | Impossible de courir ou d'esquiver |

S'y ajoutent des effets d'état (saignement, infection, intoxication alimentaire, air toxique,
surcharge, chaleur du feu, satiété…) qui s'affichent sous les jauges. Le temps de jeu avance d'une
minute par seconde réelle, avec un cycle jour/nuit. La nuit est plus sombre et plus dangereuse :
la lampe torche et le feu deviennent précieux.

### Contenu de la version 0.1

- **73 objets** en 10 catégories : matériaux, armes, outils, vêtements, nourriture, boissons,
  médecine, munitions, mobilier, divers. Chacun a son icône, sa description, son poids, sa valeur et,
  pour les outils, les armes et les vêtements, sa durabilité.
- **37 recettes**, réalisées à la main, à l'établi, au feu de camp ou au fourneau, et débloquées du
  niveau 1 au niveau 16.
- **12 types de ressources à récolter** : trois essences d'arbres, rochers, filons de fer, pierres,
  branches, baies, plantes à fibres, champignons, ferraille et débris électroniques. L'outil adapté
  (hache, pioche) va plus vite. L'eau se puise à l'étang ou se recueille avec un récupérateur.
- **Construction** sur une grille de 2 m : planchers, murs et portes, chacun améliorable en bois,
  pierre puis métal, et réparable ou démontable. Mobilier : feu de camp, établi, coffre, grand coffre,
  fourneau, couchage (qui devient le point de réapparition) et récupérateur d'eau de pluie.
- **9 ennemis** :
  - infectés : le rôdeur, le coureur (qui bondit), le colosse (qui démolit les murs), le boursouflé
    (qui explose en nuage toxique), le hurleur (qui ameute les autres) et le soldat infecté ;
  - loups affamés, qui chassent en meute et fuient quand ils sont blessés ;
  - pillards au corps à corps (qui esquivent) et pillards armés (qui tirent, rechargent et gardent
    leurs distances).

  Tous voient (champ de vision, obstacles, nuit), entendent (pas, coups, tirs) et se déplacent avec
  un vrai calcul de chemin.
- **7 zones** générées de façon procédurale mais stable d'une partie à l'autre :

  | Zone | Niveau requis | Condition d'accès |
  |---|---|---|
  | Le Refuge | 1 | — |
  | Forêt des Pendus | 1 | — |
  | Carrière Sainte-Agathe | 3 | — |
  | Vasseur, ville en ruines | 6 | — |
  | Zone industrielle Kessel | 10 | — |
  | Le Cratère | 12 | Masque à gaz |
  | Bunker militaire K-7 | 14 | Badge d'accès K-7 |

  Dans les zones d'expédition, ressources, caisses et ennemis se renouvellent au bout de 36 à
  72 heures de jeu selon la zone. Le refuge ne se réinitialise jamais et vos constructions restent
  en place. Voyager coûte du temps, de la faim, de la soif et de l'énergie.
- **12 compétences**, en 3 rangs chacune (2 pour « Pas de loup ») : métabolisme, charge transportée,
  résistance, souffle, combat, tir, réflexes, discrétion, récolte, bricolage, fouille, apprentissage.
- **Deux modes de jeu** :
  - Survie : à la mort, vous vous relevez au refuge ou à votre couchage, et vos affaires vous
    attendent dans un sac à l'endroit de votre mort.
  - Extrême : une seule vie, la sauvegarde est effacée à la mort.

## Organisation du projet

```
game/
  project.godot          configuration (écran 1920x1080 adaptable, touches, physique, rendu)
  export_presets.cfg     exports Windows et Linux
  data/                  tout le contenu du jeu, en JSON : objets, recettes, ennemis, zones…
  src/
    autoload/            services globaux : événements, données, paramètres, audio, thème, partie, sauvegarde
    core/                modèle de données sans rendu : inventaire, piles, joueur, jauges, progression
    entities/            joueur, ennemis (IA), modèles articulés humanoïde et loup
    world/               zones et leur génération, jour/nuit, caméra, objets interactifs, constructions
    render/              maillages low-poly procéduraux, matériaux, effets visuels
    ui/                  menu principal, HUD, écrans (inventaire, fabrication, carte…), paramètres
    game/                scène de jeu (assemblage, voyages, mort, apparition des ennemis)
  assets/                icônes, sons, shaders, polices
  tests/                 tests automatisés et scènes de capture
  tools/                 générateurs d'icônes et de sons, lanceur de tests
docs/ARCHITECTURE.md     architecture détaillée et règles pour faire évoluer le jeu
```

La documentation technique est dans [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Tests

```bash
cd game && tools/run_tests.sh
```

Le script lance successivement :

| Série | Ce qui est vérifié |
|---|---|
| Analyse des scripts | Les 62 scripts se compilent sans erreur. |
| Chargement des données | Les 8 fichiers JSON se chargent et les références entre eux (objets, tables de butin, ennemis, ressources) sont valides. |
| Parcours menu/sauvegarde (9) | Nouvelle partie, pause, sauvegarde en quittant, « Continuer », position restaurée. |
| Boucle de jeu (45) | Déplacements, récolte, inventaire, poids, fabrication, construction et amélioration, coffres, jauges et effets, sommeil, voyage entre zones, niveaux et compétences, sauvegarde et rechargement. |
| Combat et ennemis (19) | Détection, poursuite, attaques, mêlée et tir, meute de loups, explosion, pillard armé, démolition de murs, mort, réapparition et sac de mort. |

Les tests pilotent le personnage comme un joueur : ils simulent les touches, déplacent la souris et
cliquent. Ils écrivent dans leurs propres emplacements de sauvegarde (`saves_test/`) et ne touchent
jamais aux parties du joueur. Sous Linux sans écran, ils passent par `xvfb-run`. Pour obtenir aussi
des captures d'écran, passez un dossier en argument : `tools/run_tests.sh /tmp/captures`.

## Ressources graphiques et sonores

Tout est original et produit par le code du dépôt :

- **Modèles 3D** (personnages, ennemis, décors, bâtiments, mobilier) : générés au lancement par
  `src/render/model_factory.gd`. Animations procédurales.
- **Icônes** (74 SVG) : `python3 tools/gen_icons.py`
- **Sons** (95 effets, voix, ambiances et musiques) : synthétisés par `python3 tools/gen_sounds.py`
  (nécessite numpy).
- **Polices** sous licence libre, avec leurs licences dans `assets/fonts/` : Barlow Condensed et
  Black Ops One (SIL Open Font License), Special Elite (Apache 2.0).

Aucune ressource de *Last Day on Earth* n'est utilisée.

## Limites connues

- Une seule langue (français) et pas de manette : le jeu est conçu pour le clavier et la souris.
- Pas de PNJ amicaux, de commerce ni de quêtes scénarisées dans cette version.
- La build Windows a été produite avec les modèles d'export officiels et vérifiée à l'export. La même
  build en version Linux a été jouée de bout en bout (menu, partie, inventaire, sauvegarde). En
  revanche, l'exécutable Windows n'a pas pu être lancé dans l'environnement de développement, qui
  tourne sous Linux.
