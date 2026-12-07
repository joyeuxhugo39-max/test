# Direction artistique — Cendres : Chroniques de Morneval

Ce document fixe le langage visuel du jeu. Toute nouvelle interface, tout nouveau décor et tout
nouvel effet doit s'y conformer. Les valeurs citées sont celles du code (`UITheme`, `DayNight`,
`BiomeLook`), pas des intentions.

## L'idée : la braise sous la cendre

Morneval est un monde éteint : gris-vert, désaturé, froid, envahi par la végétation. La chaleur
n'existe que là où des survivants résistent : un feu de camp, une lampe, le refuge, et les
éléments d'interface qui demandent une action. **L'ambre de braise est rare et précieux : il
désigne ce qui compte.** Tout le reste se tient dans des gris, des verts et des bruns éteints.

- Réaliste et mélancolique, jamais caricatural : pas de vert fluo, pas de rouge saturé partout.
- Sombre sans être illisible : les zones d'ombre gardent du détail, les silhouettes se
  détachent par la valeur (clair/sombre) et le liseré des personnages, pas par la couleur.
- Lumière chaude = sécurité (refuge, feu, intérieur). Lumière froide = danger (nuit, ville
  morte, bunker, cratère).

## Palette

| Rôle | Couleur | Usage |
|---|---|---|
| Charbon | `#0b0d0c` | fond le plus profond, ombres de l'interface |
| Acier bruni | `#171b1a` → `#111413` | panneaux (dégradé vertical, 92 % d'opacité) |
| Graphite | `#343a37` / `#525a55` | bordures, séparateurs / bordure éclairée |
| Os | `#e6dfcf` | texte principal |
| Lichen | `#9c9a8e` | texte secondaire |
| Cendre | `#64675f` | texte tertiaire, éléments inactifs |
| **Braise** | `#e0913a` (clair `#f4b764`, sombre `#7e4c1c`) | accent unique : sélection, action principale, titre actif |
| Signal | `#c8463a` | danger, dégâts, manque |
| Sève | `#86ad5c` | soin, réussite, disponible |
| Eau | `#4f93bf` | soif, eau |
| Toxine | `#a7c23e` | contamination, cratère |

Monde : verts forêt `#2e3a28`, gris béton `#6b6d68`, bruns terreux `#4b3e2f`, rouille `#7a4127`.
Rareté des objets : commun `#a8a290`, peu commun `#86b356`, rare `#5a9ad8`, épique `#b884e0`.

## Typographie

| Usage | Police | Réglage |
|---|---|---|
| Logo | Big Shoulders Stencil Display, Black | capitales, interlettrage large, matière « cendre » (shader) |
| Titres d'écran | Big Shoulders Display, ExtraBold | capitales, interlettrage +3 à +6 |
| En-têtes de section | Barlow Condensed SemiBold | capitales, petites, interlettrage +2, couleur Lichen, filet à droite |
| Interface | Barlow Condensed Medium / SemiBold / Bold | 17 à 24 px à 1080p |
| Descriptions, récits | Barlow Condensed Medium Italic | couleur Os atténuée |

Toutes les polices sont sous licence SIL OFL (fichiers dans `game/assets/fonts/`). Les chiffres
importants (santé, munitions, quantités) sont en Bold ; un nombre n'est jamais plus petit que
son libellé.

## Interface : « matériel de terrain »

L'interface évoque un équipement militaire civilisé : boîtiers en acier bruni, sérigraphie fine,
voyants ambrés. Elle ne crie pas : elle se pose sur le jeu.

- **Panneaux** : acier bruni semi-transparent avec un grain brossé très discret, bordure fine en
  graphite, filet de lumière d'un pixel en haut, **coins coupés** (haut-gauche et bas-droit) :
  c'est la signature de forme du jeu. Pas de coins arrondis.
- **Hiérarchie** : un titre d'écran (Big Shoulders), des sections annoncées par un en-tête en
  petites capitales suivi d'un filet, puis le contenu. Marges intérieures de 24 px, 16 px entre
  blocs, 6 à 8 px entre éléments d'une même liste.
- **Boutons** : secondaires = contour graphite, fond presque transparent ; au survol, le fond
  s'éclaire et une barre de braise apparaît à gauche. Principal = fond braise sombre, texte
  clair : un seul par écran.
- **Emplacements d'objets** : cases creusées (plus sombres en haut), bordure fine, rareté en
  liseré bas ; survol = bordure éclairée ; sélection = équerres de braise aux quatre coins.
- **Jauges** : fines, segmentées tous les 10 %, valeur en chiffres à côté quand elle compte.
- **Icônes** : vectorielles, même épaisseur de trait, éclairées d'en haut à gauche.
- À éviter : gros rectangles gris, bordures épaisses, halos lumineux, texte souligné de couleur,
  trois couleurs d'accent sur un même écran.

## Mouvement

- Ouverture d'un panneau : 180 ms, glissement de 12 px et fondu ; fermeture : 110 ms.
- Survol : 90 ms. Apparitions en cascade : 40 ms d'écart entre éléments.
- Notifications : glissent depuis la droite (200 ms), restent, s'effacent (400 ms).
- Aucune animation ne bloque une action : la logique est immédiate, seul l'affichage suit.

## Monde 3D

**Style rétro réaliste « 32 bits »** (choisi parmi quatre propositions) : des sujets réalistes
(vrais visages, vêtements peints, aiguilles de pin, berlines, rochers taillés) rendus comme sur
les consoles de la fin des années 90 : image 3D en basse définition agrandie sans lissage,
polygones calés sur la grille de pixels, textures au plus proche voisin, éclairage diffus simple
et couleurs tramées. On évite les formes arrondies « en pâte » : silhouettes franches, détails
peints dans les textures plutôt que modelés.

- **Personnages** : corps et visages peints d'un pack CC0 (18 corps), habillés par le jeu
  (teinte des vêtements selon l'équipement, salissures, sang ; peau grise et yeux laiteux des
  infectés ; bandana des pillards ; casques, masque, gilets et sacs ajustés à chaque corps).
- **Végétation** : silhouettes découpées (rameaux de pin, bouquets de feuilles, herbes hautes,
  fougères) teintées par lieu ; rochers taillés avec plaques de mousse.

- **Éclairage** : un soleil (ou la lune) avec ombres, une ambiance colorée par biome, un
  brouillard exponentiel qui donne la profondeur, un étalonnage (contraste, saturation) par
  biome, et une vignette légère. Les sources chaudes (feux, lampes) sont les seules lumières
  ponctuelles.
- **Identité des lieux** : `src/render/biome_look.gd` (`BiomeLook`) décrit chaque lieu (teintes
  du soleil, de l'ambiance et du brouillard, densité du brouillard, brume au ras du sol,
  saturation, contraste, exposition, regain de lune la nuit, particules, nappes de brume).
  `DayNight.set_look()` l'applique par-dessus le cycle jour/nuit ; `GameWorld._apply_look()`
  ajoute les particules et les nappes (`src/render/atmosphere.gd`) selon le réglage « Effets ».
  Les couleurs du sol et de l'herbe sont dans `BIOMES` (`zone_builder.gd`).

| Zone | Température | Signature |
|---|---|---|
| Le Refuge | chaude | lumière dorée, pollen, lanternes allumées à l'entrée du camp |
| Forêt des Pendus | fraîche | sous-bois vert profond, brume au sol, fougères, troncs couchés |
| Carrière Sainte-Agathe | neutre, crue | pierre pâle, poussière, tas de gravats, ornières, panneaux de danger |
| Vasseur, ville en ruines | froide | béton gris-bleu, voitures calcinées, barrage à l'entrée |
| Zone industrielle Kessel | sale, chaude-rouille | rouille, cuves de stockage, brume jaunâtre |
| Le Cratère | toxique | terre cendreuse olive, fûts qui fuient, arbres morts, ossements, spores |
| Bunker K-7 | très froide | béton gris-bleu, miradors, hérissons antichars, barbelés |

- **Habillage** (`ZoneBuilder._dress_biome`) : posé en dernier, avec ses propres tirages
  aléatoires, uniquement sur des cases libres (loin de l'arrivée, des sorties, de la zone de
  construction, des ennemis, des constructions et des sacs). La génération des parties
  existantes (ressources, conteneurs, ennemis) n'est donc pas modifiée. Chaque lieu a une entrée
  reconnaissable dès l'arrivée. Les fougères sont dessinées en un seul lot (`MultiMesh`) par
  teinte.
- **Nuits** : sombres mais lisibles ; le joueur et les ennemis restent visibles sans lampe.

- **Lisibilité des combats** : les ennemis gardent un liseré, les zones d'attaque au sol sont
  les seuls éléments rouge-orangé vifs du décor, les effets ne masquent jamais un ennemi.

## Budget technique (WebGL 2, rendu Compatibilité)

- Pas de nouvelle lumière dynamique en dehors des feux et lampes : seules exceptions, le feu
  du menu principal et les deux lanternes de l'entrée du refuge (sans ombres).
- Matériaux partagés (`Materials`), maillages fusionnés par zone, particules en un seul nœud
  par effet, post-traitement en une seule passe (`screen_fx`).
- Textures d'interface générées une fois (`tools/gen_ui_textures.py`), en petites tuiles.
- Toute modification visuelle est mesurée avant/après avec le banc d'essai intégré.

## Mesures de la refonte visuelle

Banc d'essai intégré, rendu logiciel (sans carte graphique), même machine, versions avant
(`3f4066c`) et après lancées en alternance. Temps moyen par image (plus bas = mieux).

| Séquence | Avant | Après | Écart |
|---|---|---|---|
| Natif 640x360, forêt de jour (3 passages de 20 s) | 52,0 ms | 53,1 ms | +2 % |
| Natif, refuge de nuit (lanterne allumée) | 52,9 ms | 55,4 ms | +5 % |
| Natif, bunker | 53,5 ms | 52,1 ms | dans le bruit |
| Natif, ville, zone industrielle, cratère, combat | — | — | dans le bruit |
| Navigateur (Chromium, WebGL logiciel), moyenne des 4 séquences | 193 ms | 197 ms | +2 % |

- Les fougères, d'abord coûteuses (+20 % en forêt), sont dessinées par carrés de 24 m effacés
  hors de l'écran ; la lanterne du refuge n'est allumée que la nuit et une seule lumière
  éclaire les deux lanternes.
- Le préchauffage des shaders compile une vingtaine de variantes de plus au démarrage
  (environ 0,1 s dans le navigateur).
- Vérifié aussi : 1280x720, 1600x900, 2560x1440, 1024x768 (4:3) et 2560x1080 (21:9), version
  Web sans erreur dans la console, test multijoueur à deux instances.

## Mesures du style rétro réaliste

Banc d'essai intégré, rendu logiciel (sans carte graphique), réglages par défaut (qualité
« Moyen »), même machine, versions avant (`bd105a7`, image 3D à 100 %) et après (pixellisation
« Moyenne », 300 lignes) lancées en alternance. Temps moyen par image (plus bas = mieux).

| Séquence | Avant | Après | Écart |
|---|---|---|---|
| Natif 1600x840, moyenne des 4 séquences (2 passages chacun) | 182 ms | 87 ms | −52 % |
| Natif, forêt de jour | 184 ms | 89 ms | −52 % |
| Natif, combat contre 16 ennemis | 193 ms | 95 ms | −51 % |
| Navigateur 1280x720 (Chromium, WebGL logiciel), moyenne des 4 séquences | 548 ms | 262 ms | −52 % |

- Appels de rendu et triangles restent du même ordre (forêt : 220 à 240 appels, 30 k à 40 k
  triangles ; combat : environ 300 appels). Les personnages pèsent plus lourd (environ
  1 190 triangles chacun), mais l'image 3D en basse définition divise le nombre de pixels
  calculés : c'est ce qui l'emporte.
- Version Web sans erreur dans la console. Pendant le banc d'essai, les échantillons du
  préchauffage des shaders restent visibles un instant au changement de zone (le banc d'essai
  ne passe pas par l'écran noir) ; en jeu, ils sont cachés derrière le fondu.
