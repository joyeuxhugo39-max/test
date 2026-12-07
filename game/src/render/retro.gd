class_name Retro
extends RefCounted
## Rendu « rétro 32 bits » (style choisi pour le jeu) :
##  - image 3D calculée en basse résolution puis agrandie sans lissage (gros pixels nets) ;
##  - sommets calés sur la grille de ces pixels (retro.gdshaderinc) ;
##  - couleurs réduites et tramées, grain à l'échelle des pixels (screen_fx.gdshader) ;
##  - textures sans lissage, éclairage diffus simple, étalonnage un peu plus vif.
## Le réglage « Pixellisation » fixe la hauteur de l'image 3D.

## Hauteur de l'image 3D (pixels) : Légère, Moyenne, Forte.
const HEIGHTS := [400, 300, 220]
## Le moteur n'agrandit pas l'image 3D au-delà de ce facteur (fenêtres très grandes).
const MIN_SCALE := 0.25
## Étalonnage propre au style, par-dessus l'identité de chaque lieu (BiomeLook).
const SATURATION := 1.08
const EXPOSURE := 1.14
const SUN := 1.15
const FOG_ADD := 0.002
const GROUND_FOG := 0.6
## Taille (pixels d'écran) d'un pixel de l'image 3D, lue par le post-traitement.
static var pixel := 1.0


## Applique la résolution de l'image 3D à la fenêtre (à rappeler quand sa taille change).
static func apply(window: Window) -> void:
	var h := maxf(float(window.size.y), 1.0)
	var target := float(HEIGHTS[clampi(Settings.graphics("pixels"), 0, HEIGHTS.size() - 1)])
	var s := clampf(target / h, MIN_SCALE, 1.0)
	window.scaling_3d_mode = Viewport.SCALING_3D_MODE_NEAREST
	window.scaling_3d_scale = s
	pixel = 1.0 / s
	var lines := h * s
	# Grille de calage : un pixel de l'image 3D (la grille compte des demi-hauteurs).
	RenderingServer.global_shader_parameter_set("retro_snap", lines * 0.5)
	RenderingServer.global_shader_parameter_set("retro_pixel", pixel if s < 0.999 else 0.0)


## Post-traitement des vues sans interface de jeu (menu principal) : tramage des couleurs.
static func add_post(parent: Node, layer: int = -1) -> ColorRect:
	var cl := CanvasLayer.new()
	cl.layer = layer
	parent.add_child(cl)
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/screen_fx.gdshader")
	mat.set_shader_parameter("vignette", 0.0)
	mat.set_shader_parameter("grain", 0.02)
	rect.material = mat
	cl.add_child(rect)
	return rect
