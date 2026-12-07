# Cendres : Chroniques de Morneval

Jeu de survie post-apocalyptique en 3D vue plongeante, qui se joue **directement dans le
navigateur** (GitHub Pages), au clavier et à la souris, en solo ou en **coopération jusqu'à 4
joueurs**, en pair-à-pair (sans serveur). Univers, graphismes, sons et code originaux.

> Trois ans après la Chute, la vallée de Morneval n'est plus que forêts noires, villes pillées
> et usines éventrées. Vous bâtissez un abri au bord d'un étang, puis vous vous aventurez
> toujours plus loin : la carrière, la ville de Vasseur, la zone industrielle Kessel, le
> cratère toxique et, pour les mieux équipés, le bunker militaire K-7.

- Moteur : **Godot 4.7.2** (GDScript typé, rendu Compatibilité WebGL 2, physique Jolt)
- Version du jeu : 0.1.0
- Langue : français

## Lancer le jeu

### Dans le navigateur (GitHub Pages)

Ouvrez **https://joyeuxhugo39-max.github.io/test/** dans Chrome, Edge ou Firefox récent, sur un
ordinateur (clavier et souris). Le premier chargement télécharge environ 45 Mo. Cliquez une fois
dans la page pour activer le son.

Cette adresse fonctionne une fois GitHub Pages activé pour le dépôt (voir
[Publication automatique](#publication-automatique-github-actions)). Les sauvegardes de la version
navigateur restent dans le stockage du site : effacer les données du site les supprime.

### Depuis les sources

1. Installez [Godot 4.7.2](https://godotengine.org/download/archive/4.7.2-stable/), version
   standard (pas la version .NET).
2. Ouvrez `game/project.godot` dans Godot, puis lancez le jeu avec **F5**.

### Produire la version Web

1. Dans Godot, ouvrez *Éditeur > Gérer les modèles d'exportation*, puis téléchargez les modèles
   de la version 4.7.2.
2. Ouvrez *Projet > Exporter*, choisissez le préréglage **Web** (déjà configuré dans
   `game/export_presets.cfg`), puis cliquez sur *Exporter le projet*.

En ligne de commande :

```bash
cd game && godot --headless --export-release "Web" ../build/web/index.html
python3 tools/serve_web.py ../build/web 8765   # puis ouvrir http://127.0.0.1:8765/
```

La version Web est exportée sans threads : elle n'a besoin d'aucun en-tête HTTP particulier et
fonctionne sur n'importe quel hébergement statique, dont GitHub Pages.

### Publication automatique (GitHub Actions)

Le workflow [`.github/workflows/build.yml`](.github/workflows/build.yml) s'exécute à chaque push.
Il installe Godot 4.7.2, vérifie les scripts et les données, puis exporte la version Web :

- elle est téléchargeable dans l'onglet *Actions* du dépôt, en bas de la page de chaque exécution
  (artefact `Cendres-web`) ;
- sur la branche **main**, elle est en plus mise en ligne sur GitHub Pages.

Pour activer la mise en ligne, une seule fois : *Settings > Pages > Build and deployment >
Source : GitHub Actions*. Le jeu est ensuite à jour à chaque push sur `main`.

Chaque version mise en ligne porte sa date et son identifiant, affichés en bas du menu principal
(« mise à jour du … »). Le paquet du jeu change de nom à chaque version (`tools/web_release.py`) :
dès que le navigateur recharge la page, il télécharge la nouvelle version au lieu de reprendre
l'ancienne dans son cache. GitHub Pages peut garder l'ancienne page jusqu'à dix minutes après une
mise à jour ; Ctrl+F5 force le rechargement.

### Fichiers du joueur

Dans le navigateur, les sauvegardes (3 emplacements, plus une copie de secours), le survivant
utilisé pour rejoindre la partie d'un autre joueur et les paramètres sont enregistrés dans le
stockage du site (IndexedDB). Effacer les données du site les supprime. Depuis l'éditeur Godot, ils
sont dans le dossier de données utilisateur du projet (`user://`).

## Graphismes et performances

*Paramètres > Graphismes* propose quatre préréglages, **Faible, Moyen, Élevé et Ultra**, et chaque
réglage peut aussi être changé séparément (le préréglage affiche alors « Personnalisé ») :

| Réglage | Effet |
|---|---|
| Ombres | Désactivées à hautes : portée, finesse et nombre de cascades des ombres du soleil ; ombres des lampes au niveau « Hautes ». |
| Distance d'affichage | Portée des ombres, et distance à laquelle l'herbe et les petits débris s'effacent quand la caméra est éloignée (appliquée au prochain chargement de zone). Finesse des personnages vus de loin (niveaux de détail). |
| Densité de la végétation | Quantité d'herbe, de petites plantes et de fougères (appliquée au prochain chargement de zone). |
| Effets visuels | Halo lumineux (glow), particules en suspension propres à chaque lieu (pollen, poussière, cendre, spores) et nappes de brume au sol (absentes en « Faibles », au complet à partir de « Élevés ») ; à partir de « Élevés », lumière ambiante venue du ciel (plus claire d'en haut, renvoyée par le sol d'en bas) et reflets des métaux. |
| Particules | Nombre de particules des impacts, du sang, de la fumée et des étincelles. |
| Anticrénelage | Désactivé, MSAA 2x ou 4x. |
| Qualité des textures | Matériaux photographiques des sols et des objets (herbe, terre, route, bois, écorce, roche, béton, brique, métal, tissu…) : couleurs seules en « Basse », relief et rugosité à partir de « Moyenne », filtrage anisotrope (sol net vu de biais) en « Haute ». |
| Pixellisation | Style rétro 32 bits : l'image 3D est calculée en basse définition (400, 300 ou 220 lignes : « Légère », « Moyenne », « Forte ») puis agrandie sans lissage, sommets calés sur la grille de pixels. Plus la pixellisation est forte, plus le jeu est léger pour la carte graphique. |

- **F3** affiche les performances : images par seconde, temps d'image, temps des scripts, de la
  physique et du rendu, appels de rendu, triangles et mémoire (aussi dans *Paramètres > Graphismes*).
- **Banc d'essai** : *Paramètres > Graphismes > Lancer le banc d'essai*, depuis le menu principal.
  Il parcourt la forêt, la ville et la zone industrielle, puis un combat contre 16 ennemis
  (environ une minute), et affiche un rapport par séquence (moyenne, 1 % des images les plus
  lentes, temps CPU, appels de rendu) que l'on peut copier. Aucune sauvegarde n'est modifiée.
  Il se lance aussi directement avec l'adresse `…/index.html?benchmark` ; le rapport est alors
  également disponible dans `window.cendresBenchmark` (JSON).

## Commandes

Les touches de déplacement sont liées à leur **position** sur le clavier : on obtient **ZQSD** sur un
clavier AZERTY et **WASD** sur un clavier QWERTY, sans rien régler. Les flèches fonctionnent aussi.
Toutes les touches principales se réassignent dans *Paramètres > Commandes*.

| Action | Touche |
|---|---|
| Se déplacer | ZQSD / WASD / flèches |
| Viser, orienter le personnage | Souris |
| Attaquer, récolter, tirer | Clic gauche (maintenir pour enchaîner : le 3e coup est un coup final) |
| Épauler (arme à feu, plus précis) | Clic droit |
| Courir / se faufiler (moins de bruit, moins visible) | Maj / Ctrl |
| Esquiver : roulade (avec une direction) ou bond en arrière | Espace |
| Interagir : fouiller, ouvrir, boire, dormir, voyager | E (maintenir pour récolter) |
| Recharger / pivoter une construction | R |
| Lampe torche | F |
| Ceinture (objets en main) | 1 à 6 |
| Inventaire | Tab ou I |
| Fabrication / construction / carte / personnage | C / B / M / P |
| Zoom de la caméra | Molette |
| Multijoueur (ouvrir la partie, inviter) | F2 |
| Discussion (en multijoueur) | T ou Entrée |
| Pause | Échap |
| Sauvegarde rapide | F5 |
| Plein écran | F11 |
| Capture d'écran | F12 |

Dans l'inventaire : glisser-déposer pour déplacer, Ctrl + glisser pour prendre la moitié d'une pile,
Maj + clic pour un transfert rapide vers ou depuis un coffre, clic droit pour utiliser ou équiper,
et glisser hors du panneau pour jeter. Le panneau de détails suit le survol et compare l'objet à celui
qui est porté ou tenu en main ; un clic le sélectionne pour l'utiliser, le diviser ou le jeter.

**Code secret** : taper `HUGO44` au clavier pendant la partie (hors discussion) rend le personnage
invincible, donne toutes les armes du jeu (chargées, avec deux piles de munitions de chaque type) et
lui fait porter la meilleure armure (casque et gilet militaires, treillis, bottes, sac militaire).
Le chiffre 4 fonctionne avec ou sans Maj, et sur le pavé numérique. Retaper le code désactive
l'invincibilité (les objets restent) ; elle ne dure que jusqu'à la fin de la session de jeu.

### Interface

- **HUD** : santé (avec traîne qui montre la perte récente) et endurance en bas à gauche, faim, soif et
  énergie en jauges circulaires qui rougissent sous 20 %. Les effets actifs s'annoncent par leur nom
  puis se réduisent à une icône. L'heure et le jour s'affichent sur une frise de 24 heures. Le
  compteur de munitions apparaît à côté de la ceinture quand une arme à feu est en main.
- **Écrans** : inventaire, fabrication, construction, carte et personnage sont reliés par des onglets
  (avec leur touche). Ils s'ouvrent et se ferment en fondu. L'équipement est disposé autour d'une
  silhouette. Les onglets de fabrication indiquent combien de recettes sont réalisables.

### Son

- **Ambiance** : chaque zone a un fond de jour et un fond de nuit qui se mêlent selon l'heure (le
  vent et les oiseaux de la forêt laissent place aux grillons). Autour du joueur, des sons placés
  en 3D : oiseaux, pic-vert, corbeaux, branche qui casse, chouette et grenouilles la nuit, bois et
  tôle qui travaillent dans les ruines, gravats, verre, volets qui battent, rafales, éboulis dans la
  carrière, radio grésillante au bunker, râles d'infectés au loin. Le feu crépite, l'étang clapote,
  les mares toxiques bouillonnent.
- **Pas selon le sol** : herbe, terre, gravier, chaussée, plancher (bois, pierre, métal), eau peu
  profonde, boue. Les loups trottinent, le colosse fait trembler le sol, les infectés traînent les
  pieds. Les pillards au repos toussent ou reniflent : on les entend avant de les voir.
- **Armes et objets** : détonation propre à chaque arme à feu, pompe du fusil, culasse de la
  carabine, douilles qui rebondissent (étouffées dans l'herbe), rechargement propre à chaque arme.
  Chaque type de caisse s'ouvre avec son bruit (couvercle cloué, loquets militaires, casier
  métallique, réfrigérateur, coffre de voiture…). On cloue le bois, on pose la pierre, on rive la
  tôle ; amélioration et démontage ont leur propre bruit.
- **Volume** réglable séparément pour la musique, les effets et l'ambiance (*Paramètres > Audio*).
  Une musique discrète accompagne les menus.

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

- **74 objets** en 10 catégories : matériaux, armes, outils, vêtements, nourriture, boissons,
  médecine, munitions, mobilier, divers. Chacun a son icône, sa description, son poids, sa rareté
  (commun, peu commun, rare, épique : couleur du coin de sa case et de sa fiche) et, pour les outils,
  les armes et les vêtements, sa durabilité.
- **39 recettes**, réalisées à la main, à l'établi, au feu de camp ou au fourneau, et débloquées du
  niveau 1 au niveau 16.
- **14 types de ressources à récolter** : trois essences d'arbres, rochers, filons de fer, pierres,
  branches, baies, plantes à fibres, champignons, ferraille et débris électroniques, plus deux
  ressources rares : les filons riches (carrière, cratère) et les herbes médicinales, qui donnent
  des cataplasmes et des antibiotiques artisanaux. L'outil adapté
  (hache, pioche) va plus vite. L'eau se puise à l'étang ou se recueille avec un récupérateur.
- **Construction** sur une grille de 2 m, affichée au sol autour du curseur avec l'emprise de
  l'élément (verte si la pose est possible, rouge sinon). L'aperçu transparent glisse d'une case à
  l'autre et tourne en douceur ; l'élément posé sort de terre, et une amélioration se voit.
  Planchers, murs et portes, chacun améliorable en bois, pierre puis métal, et réparable ou
  démontable. Mobilier : feu de camp, établi, coffre, grand coffre,
  fourneau, couchage (qui devient le point de réapparition) et récupérateur d'eau de pluie.
- **9 ennemis** :
  - infectés : le rôdeur, le coureur (qui bondit), le colosse (qui démolit les murs), le boursouflé
    (qui explose en nuage toxique), le hurleur (qui ameute les autres) et le soldat infecté ;
  - loups affamés, qui chassent en meute et fuient quand ils sont blessés ;
  - pillards au corps à corps (qui esquivent) et pillards armés (qui tirent, rechargent et gardent
    leurs distances).

  Tous voient (champ de vision, obstacles, nuit), entendent (pas, coups, tirs) et se déplacent avec
  un vrai calcul de chemin.
- **Combat** :
  - chaque attaque ennemie dessine sa zone au sol pendant sa préparation (arc devant un infecté,
    cercle autour du colosse ou du boursouflé, ligne de visée d'un pillard armé) ;
  - au corps à corps, quelques ennemis frappent à la fois ; les autres encerclent le joueur en
    attendant leur tour, et les loups cherchent à passer dans son dos ;
  - les coups ont du poids : arrêt sur image selon l'arme, recul dans le sens du coup, giclées et
    sons différents pour une lame, une masse, une pointe ou une balle, chute dans le sens du dernier
    coup ;
  - le coup visé s'oriente vers l'ennemi le plus proche du curseur et fait un pas vers lui ; trois
    coups enchaînés finissent par un coup final plus lourd ;
  - chaque arme a son usage : les lames font saigner, les armes contondantes renversent au coup
    final, la lance perce deux ennemis et interrompt une attaque, le couteau triple presque ses
    dégâts par surprise ou dans le dos, la chevrotine renverse à bout portant, la balle de fusil
    traverse un premier ennemi ;
  - l'esquive peut annuler la fin d'un coup ou un rechargement. Esquiver au dernier moment est une
    **esquive parfaite** : endurance rendue, attaquant déséquilibré, et le coup suivant est une
    riposte renforcée.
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
  72 heures de jeu selon la zone (lieux, cache et caisses larguées compris). Le refuge ne se réinitialise jamais et vos constructions restent
  en place. Voyager coûte du temps, de la faim, de la soif et de l'énergie.
- **Exploration** : chaque zone d'expédition a ses raisons d'y revenir.
  - Des **lieux à découvrir**, placés différemment selon la partie : camps abandonnés, carambolages
    (voitures retournées, valises éparpillées), hélicoptère militaire écrasé qui fume encore. Chacun
    est gardé, a son butin propre et rapporte de l'expérience la première fois qu'on l'atteint.
  - Une **cache secrète** par zone, une trappe dans l'herbe au butin de valeur. Les carnets
    griffonnés trouvés en fouillant indiquent dans quelle zone et de quel côté chercher : un repère
    au bord de l'écran guide jusqu'à la zone de recherche, puis c'est au joueur de trouver la trappe.
    La carte marque les zones où une cache est signalée.
  - Des **événements** : un avion largue une caisse de ravitaillement (fumigène rouge, repère à
    l'écran, mais le bruit de la chute attire les infectés), ou une horde arrive d'un côté de la
    zone et marche sur les survivants. En coop, tout le groupe vit le même événement.
- **12 compétences**, en 3 rangs chacune (2 pour « Pas de loup ») : métabolisme, charge transportée,
  résistance, souffle, combat, tir, réflexes, discrétion, récolte, bricolage, fouille, apprentissage.
- **Deux modes de jeu** :
  - Survie : à la mort, vous vous relevez au refuge ou à votre couchage, et vos affaires vous
    attendent dans un sac à l'endroit de votre mort.
  - Extrême : une seule vie, la sauvegarde est effacée à la mort.

## Jouer à plusieurs

La coopération se joue à 2, 3 ou 4 joueurs, **sans serveur** : un joueur ouvre sa partie (l'hôte),
les autres la rejoignent. Le monde de l'hôte fait foi (sa sauvegarde, ses zones, ses constructions,
les ennemis). Chaque invité vient avec **son propre survivant** : inventaire, niveau et compétences,
enregistrés chez lui et réutilisés à chaque partie rejointe.

### Dans le navigateur : par codes d'invitation

Les codes s'échangent par n'importe quel moyen (messagerie, Discord, e-mail…).

1. **L'hôte** lance ou charge une partie (mode Survie), appuie sur **F2**, choisit *Ouvrir la partie
   par codes d'invitation*, puis *Créer un code d'invitation*. Le code (il commence par
   `CENDRES-`) est copié automatiquement : il l'envoie à un ami.
2. **L'invité** ouvre le jeu, clique sur *Rejoindre une partie*, choisit le nom de son survivant,
   colle le code d'invitation (Ctrl+V) et clique sur *Préparer mon code de réponse*. Le code de
   réponse est copié automatiquement : il le renvoie à l'hôte.
3. **L'hôte** colle ce code de réponse dans l'écran Multijoueur et clique sur *Valider la
   réponse* : l'invité arrive à côté de lui.

Un code d'invitation sert pour un seul invité : l'hôte en crée un par ami. La connexion passe
directement d'un navigateur à l'autre (WebRTC) ; un serveur STUN public sert seulement à traverser
les box Internet.

### Sur PC : par adresse IP

1. **L'hôte** appuie sur **F2** et choisit *Ouvrir la partie sur le réseau (adresse IP)*.
   L'écran affiche ses adresses sur le réseau local.
2. **L'invité** clique sur *Rejoindre une partie*, saisit l'adresse de l'hôte et clique sur
   *Se connecter*.

En réseau local, cela fonctionne directement. Par Internet, l'hôte doit rediriger le **port 24565
en UDP** de sa box vers son PC, et donner son adresse IP publique.

### En partie

- **T** ou **Entrée** ouvre la discussion. L'encadré à gauche affiche le groupe et la santé de chacun.
- Seul l'hôte choisit les voyages : quand il change de zone, tout le groupe le suit.
- Coffres, portes, constructions, ressources, sacs au sol, ennemis et heure sont partagés.
  L'expérience d'un ennemi tué va à celui qui l'a abattu.
- Le jeu ne se met pas en pause en multijoueur (Échap ouvre le menu sans arrêter le monde).
- Quand l'hôte quitte, les invités reviennent au menu principal ; leur survivant est enregistré.

## Organisation du projet

```
game/
  project.godot          configuration (écran 1920x1080 adaptable, touches, physique, rendu)
  export_presets.cfg     export Web (navigateur)
  data/                  tout le contenu du jeu, en JSON : objets, recettes, ennemis, zones…
  src/
    autoload/            services globaux : événements, données, paramètres, audio, thème, partie, sauvegarde, réseau
    net/                 synchronisation multijoueur, avatars des autres joueurs, codes d'invitation
    core/                modèle de données sans rendu : inventaire, piles, joueur, jauges, progression
    entities/            joueur, ennemis (IA), modèles articulés humanoïde et loup
    world/               zones et leur génération, jour/nuit, caméra, objets interactifs, constructions
    render/              maillages low-poly procéduraux, matériaux, effets visuels
    ui/                  menu principal, HUD, écrans (inventaire, fabrication, carte, multijoueur…), paramètres
    game/                scène de jeu (assemblage, voyages, mort, apparition des ennemis)
  assets/                icônes, sons, shaders, polices
  tests/                 tests automatisés et scènes de capture
  tools/                 générateurs d'icônes et de sons, lanceurs de tests, serveur de la version Web
docs/ARCHITECTURE.md     architecture détaillée et règles pour faire évoluer le jeu
.github/workflows/       vérification, export Web et mise en ligne automatiques
```

La documentation technique est dans [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).

## Tests

```bash
cd game && tools/run_tests.sh
```

Le script lance successivement :

| Série | Ce qui est vérifié |
|---|---|
| Analyse des scripts | Tous les scripts se compilent sans erreur. |
| Chargement des données | Les 8 fichiers JSON se chargent et les références entre eux (objets, tables de butin, ennemis, ressources) sont valides. Chaque son cité par les données ou le code existe. |
| Parcours menu/sauvegarde (9) | Nouvelle partie, pause, sauvegarde en quittant, « Continuer », position restaurée. |
| Boucle de jeu (80) | Déplacements, récolte, inventaire, poids, fabrication, construction (grille, aperçu qui glisse, élément qui sort de terre) et amélioration, coffres, jauges et effets, son (surfaces des pas, fonds jour/nuit, événements d'ambiance, feu et étang), sommeil, voyage entre zones, niveaux et compétences, exploration (lieux identiques à graine égale, lieu découvert, carnet qui signale la cache, repère, cache fouillée, herbes rares), largage (chute, repère, caisse conservée au rechargement de la zone), horde qui marche sur le joueur, rareté des objets, code HUGO44 tapé comme sur un clavier AZERTY (invincibilité, armes, armure, désactivation), sauvegarde et rechargement. |
| Combat et ennemis (22) | Détection, poursuite, attaques, mêlée et tir, meute de loups, explosion, pillard armé, démolition de murs, horde qui attaque à tour de rôle, coup final qui renverse, esquive parfaite, mort, réapparition et sac de mort. |

Les tests pilotent le personnage comme un joueur : ils simulent les touches, déplacent la souris et
cliquent. Ils écrivent dans leurs propres emplacements de sauvegarde (`saves_test/`) et ne touchent
jamais aux parties du joueur. Sous Linux sans écran, ils passent par `xvfb-run`. Pour obtenir aussi
des captures d'écran, passez un dossier en argument : `tools/run_tests.sh /tmp/captures`. Le menu
principal et chaque écran de l'interface en jeu (HUD, inventaire avec coffre, fabrication,
construction, carte, personnage, pause, sommeil, mort) sont alors capturés eux aussi.

Le parcours sonore enregistre ce que le joueur entend (étang et oiseaux, pas sur l'herbe, le bois
et le métal, tombée de la nuit, rue de la ville, horde qui approche, deux tirs au fusil à pompe et
rechargement) dans `sound_tour.wav`, avec l'horodatage des étapes dans `sound_tour.txt` :

```bash
cd game && xvfb-run godot --path . res://tests/sound_tour.tscn -- /tmp/son
```

La visite des lieux construit chaque zone d'expédition, liste ses lieux, leurs gardes et sa cache,
photographie chacun, puis déclenche un largage (caisse en chute, posée, repère hors champ) :

```bash
cd game && xvfb-run godot --path . --resolution 1280x720 res://tests/poi_tour.tscn -- /tmp/lieux
```

L'équilibrage des zones (valeur du butin par visite, danger, rapport des deux, soif dépensée) se
calcule à partir des données :

```bash
cd game && python3 tools/balance_report.py
```

### Multijoueur

```bash
cd game && tools/run_net_test.sh
```

Deux instances du jeu tournent en même temps et se connectent en local (adresse IP). L'hôte pilote
l'invité et vérifie 37 points : connexion et nom unique, zone identique chez les deux, déplacements
visibles, constructions, coffre partagé, porte, dégâts aux murs, récolte, ennemis qui poursuivent et
blessent l'invité, ennemi tué par l'invité (expérience), discussion, heure, voyage de groupe, mêmes
lieux et même cache chez les deux, caisse larguée et horde vues par l'invité, sauvegarde de l'hôte
et du survivant de l'invité, départ de l'invité.

La connexion par codes dans le navigateur se teste avec deux onglets Chromium pilotés par Playwright,
après l'export Web :

```bash
cd game && python3 tools/serve_web.py ../build/web 8765 &
node tools/web_coop_test.js /tmp/captures
```

GitHub Actions relance l'analyse des scripts et le chargement des données à chaque push.

## Ressources graphiques et sonores

Ressources libres (CC0, licences dans le dépôt) ou produites par le code du dépôt :

- **Personnages** (survivants, pillards, soldats, infectés) : corps et textures peintes du pack
  [« Scitizia : pessoas »](https://github.com/kayquer/scitizia-pessoas-64) (CC0 1.0), préparés par
  `python3 tools/build_characters.py <dossier>` (voir `assets/characters/CREDITS.md`). Animations
  procédurales du jeu ; casques, masques, gilets et sacs générés par le code.
- **Décors, bâtiments, véhicules, mobilier** : générés au lancement par
  `src/render/model_factory.gd`, avec les matériaux photographiques CC0 d'ambientCG
  (`assets/textures/CREDITS.md`). Feuillage (rameaux de pin, feuilles, herbes, fougères) dessiné
  par `python3 tools/build_foliage.py`.
- **Icônes** (74 SVG) : `python3 tools/gen_icons.py`
- **Sons** (275 fichiers : effets, pas, voix, ambiances, boucles et musique) : synthétisés par
  `python3 tools/gen_sounds.py` (nécessite numpy), sans aucun échantillon enregistré.
- **Polices** sous licence libre, avec leurs licences dans `assets/fonts/` : Barlow Condensed et
  Black Ops One (SIL Open Font License), Special Elite (Apache 2.0).

Aucune ressource de *Last Day on Earth* n'est utilisée.

## Limites connues

Multijoueur :

- Pas de jeu croisé navigateur ↔ PC : dans le navigateur, on se connecte par codes ; sur PC, par
  adresse IP. Les codes fonctionnent aussi sur PC si l'extension officielle
  [webrtc-native](https://github.com/godotengine/webrtc-native) de Godot est ajoutée au projet
  (elle n'est pas fournie).
- Sans serveur relais (TURN), certaines connexions par codes échouent derrière des réseaux très
  fermés (réseaux d'entreprise, certains partages de connexion 4G). Réessayer sur un autre réseau.
- Le mode Extrême se joue en solo.
- Dans le navigateur, les noms de touches affichés sont ceux d'un clavier QWERTY (les touches
  physiques restent au bon endroit : ZQSD sur un clavier AZERTY).

Général :

- Une seule langue (français) et pas de manette : le jeu est conçu pour le clavier et la souris.
- Pas de PNJ amicaux, de commerce ni de quêtes scénarisées dans cette version.
- Le jeu est publié uniquement en version navigateur.
- L'environnement de développement n'a pas de carte graphique (rendu logiciel) : les gains de
  performances ont été mesurés en appels de rendu et en temps CPU, pas en images par seconde sur une
  vraie carte. Le banc d'essai intégré donne ces chiffres sur votre machine.
