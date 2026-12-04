#!/usr/bin/env python3
"""Construit les textures de surfaces du jeu à partir de matériaux CC0 d'ambientCG.

Chaque matériau (couleur, relief, rugosité, hauteur) est réduit à 512 px puis empilé
dans deux textures en couches (Texture2DArray) :
  <groupe>_albedo.webp : RVB = couleur (sRGB), A = hauteur
  <groupe>_normal.webp : RVB = normale (convention OpenGL), A = rugosité
et le fichier assets/shaders/<groupe>_layers.gdshaderinc donne, pour chaque couche,
sa couleur moyenne (linéaire), la part de teinte imposée par le jeu et l'échelle.

Usage (depuis game/, accès réseau à ambientcg.com) :
    python3 tools/build_textures.py /tmp/cache_textures [--include-only]
(--include-only : régénère seulement les fichiers .gdshaderinc, sans réencoder les images.)
Prérequis : Python 3, Pillow, NumPy.
Les couches sont empilées dans des images WebP (sources du dépôt), importées par Godot en
Texture2DArray compressée avec pertes (voir les fichiers .import).
Licence des matériaux : CC0 1.0 (https://ambientcg.com), voir assets/textures/CREDITS.md.
"""
import io
import os
import subprocess
import sys
import zipfile

import numpy as np
from PIL import Image

SIZE = 512
# Taille des couches : le sol couvre l'écran (512 px pour 3 à 6 m) ; les objets sont vus
# de plus loin et en plus petit (256 px pour 1 à 2,5 m suffisent à la distance de la caméra).
LAYER_SIZE = {"ground": 512, "props": 256}
# (nom, identifiant ambientCG ou None, part de teinte du jeu 0..1, mètres par répétition,
#  force du grain 0..1)
# Teinte : 1 = la couleur vient du jeu (biome, couleur de sommet), la texture n'apporte
# que ses variations de luminosité ; 0 = couleur d'origine de la photo.
# Grain : part des variations de luminosité de la photo conservées dans la partie teintée.
GROUPS = {
    "ground": [
        ("grass", "Grass004", 0.85, 3.5, 1.0),
        ("grass_alt", "Ground037", 0.85, 6.0, 0.6),
        ("dirt", "Ground071", 0.7, 3.0, 1.0),
        ("gravel", "Ground081", 0.85, 3.0, 0.7),
        ("road", "Road012B", 0.55, 4.0, 1.0),
        ("special", "Ground103", 0.85, 4.0, 1.0),
    ],
    "props": [
        ("plain", None, 1.0, 1.0, 0.0),
        ("wood", "Planks037A", 0.8, 1.6, 0.9),
        ("bark", "Bark014", 0.6, 1.2, 1.0),
        ("rock", "Rock030", 0.9, 2.0, 0.9),
        ("concrete", "Concrete035", 0.8, 2.5, 0.8),
        ("brick", "Bricks105", 0.55, 1.8, 1.0),
        ("rust", "Metal064", 0.35, 2.0, 0.8),
        ("painted", "PaintedMetal013", 0.95, 2.0, 0.3),
        ("corrugated", "CorrugatedSteel008A", 1.0, 2.0, 0.8),
        ("roof", "RoofingTiles014B", 0.5, 2.0, 1.0),
        ("fabric", "Fabric061", 1.0, 0.8, 0.8),
        ("foliage", "Grass001", 1.0, 1.2, 0.9),
        ("moss", "Moss002", 0.8, 1.2, 0.8),
    ],
}
MAPS = {"Color": "color", "NormalGL": "normal", "Roughness": "rough", "Displacement": "height"}


def fetch(cache: str, asset: str) -> dict:
    folder = os.path.join(cache, asset)
    if not all(os.path.exists(os.path.join(folder, m + ".png")) for m in MAPS.values()):
        os.makedirs(folder, exist_ok=True)
        zpath = os.path.join(cache, asset + ".zip")
        subprocess.run(["curl", "-sfL", "-o", zpath, f"https://ambientcg.com/get?file={asset}_1K-JPG.zip"], check=True)
        with zipfile.ZipFile(zpath) as z:
            for name in z.namelist():
                for key, short in MAPS.items():
                    if name.endswith(f"_{key}.jpg"):
                        im = Image.open(io.BytesIO(z.read(name)))
                        im = im.convert("RGB" if short in ("color", "normal") else "L")
                        im.resize((SIZE, SIZE), Image.LANCZOS).save(os.path.join(folder, short + ".png"))
        os.remove(zpath)
    return {short: Image.open(os.path.join(folder, short + ".png")) for short in MAPS.values()}


def srgb_to_linear(c: np.ndarray) -> np.ndarray:
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def build(group: str, layers: list, cache: str, out_tex: str, out_inc: str) -> None:
    albedo, normal, means = [], [], []
    size = LAYER_SIZE[group]
    for name, asset, tint, scale, grain in layers:
        if asset is None:
            a = np.full((size, size, 4), 128, np.uint8)
            n = np.zeros((size, size, 4), np.uint8)
            n[..., 0] = n[..., 1] = 128
            n[..., 2] = 255
            n[..., 3] = 220
            means.append((0.2158, 0.2158, 0.2158))
        else:
            m = {k: im.resize((size, size), Image.LANCZOS) for k, im in fetch(cache, asset).items()}
            a = np.dstack([np.asarray(m["color"]), np.asarray(m["height"])])
            n = np.dstack([np.asarray(m["normal"]), np.asarray(m["rough"])])
            lin = srgb_to_linear(np.asarray(m["color"]).astype(np.float64) / 255.0)
            means.append(tuple(lin.reshape(-1, 3).mean(axis=0)))
        albedo.append(a)
        normal.append(n)
    # Couches empilées verticalement : l'importation Godot les découpe (slices/vertical).
    if "--include-only" not in sys.argv:
        Image.fromarray(np.vstack(albedo), "RGBA").save(os.path.join(out_tex, f"{group}_albedo.webp"), quality=90, method=4)
        Image.fromarray(np.vstack(normal), "RGBA").save(os.path.join(out_tex, f"{group}_normal.webp"), quality=92, method=4)
    up = group.upper()
    lines = [
        f"// Généré par tools/build_textures.py : couches de la texture « {group} ».",
        f"const int {up}_LAYERS = {len(layers)};",
    ]
    for i, (name, asset, _t, _s, _g) in enumerate(layers):
        lines.append(f"const int {up}_{name.upper()} = {i};  // {asset or 'sans texture'}")
    lines.append(f"const vec3 {up}_MEAN[{len(layers)}] = vec3[](" + ", ".join(
        "vec3(%.4f, %.4f, %.4f)" % m for m in means) + ");")
    lines.append(f"const float {up}_TINT[{len(layers)}] = float[](" + ", ".join("%.2f" % l[2] for l in layers) + ");")
    lines.append(f"const float {up}_SCALE[{len(layers)}] = float[](" + ", ".join("%.3f" % (1.0 / l[3]) for l in layers) + ");")
    lines.append(f"const float {up}_GRAIN[{len(layers)}] = float[](" + ", ".join("%.2f" % l[4] for l in layers) + ");")
    with open(os.path.join(out_inc, f"{group}_layers.gdshaderinc"), "w", encoding="utf-8") as f:
        f.write("\n".join(lines) + "\n")
    print(group, len(layers), "couches")


def main() -> None:
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    cache = args[0] if args else "/tmp/cendres_textures"
    root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    out_tex = os.path.join(root, "assets", "textures")
    out_inc = os.path.join(root, "assets", "shaders")
    os.makedirs(cache, exist_ok=True)
    for group, layers in GROUPS.items():
        build(group, layers, cache, out_tex, out_inc)


if __name__ == "__main__":
    main()
