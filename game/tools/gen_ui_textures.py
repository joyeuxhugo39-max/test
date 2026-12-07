#!/usr/bin/env python3
"""Génère les matières de l'interface (assets/ui/tex/*.png).

Langage visuel « matériel de terrain » (docs/DIRECTION_ARTISTIQUE.md) : acier bruni
semi-transparent au grain brossé, bordure graphite fine, filet de lumière en haut et
coins coupés (haut-gauche, bas-droit). Chaque image est découpée en neuf par
StyleBoxTexture (UITheme) : les marges indiquées ici doivent correspondre à
UITheme.TEX_MARGINS.

Usage : python3 tools/gen_ui_textures.py   (depuis game/, nécessite Pillow et numpy)
"""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "assets" / "ui" / "tex"
RNG = np.random.default_rng(7)


def hexc(h: str, a: float = 1.0) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)] + [a])


def brushed(w: int, h: int, amount: float) -> np.ndarray:
    """Grain brossé horizontal, raccordable sur les quatre bords."""
    base = RNG.normal(0.0, 1.0, (h, w))
    # Lissage horizontal périodique : stries le long de x.
    k = np.zeros_like(base)
    for s in range(-6, 7):
        k += np.roll(base, s, axis=1) * np.exp(-(s * s) / 18.0)
    k /= np.abs(k).max() + 1e-6
    fine = RNG.normal(0.0, 0.35, (h, w))
    return (k * 0.75 + fine * 0.25) * amount


def chamfer_mask(w: int, h: int, cut: int, corners: str) -> np.ndarray:
    """1 à l'intérieur, 0 dans les coins coupés (tl, br, tr, bl)."""
    y, x = np.mgrid[0:h, 0:w].astype(float)
    m = np.ones((h, w))
    if cut <= 0:
        return m
    if "tl" in corners:
        m[(x + y) < cut] = 0.0
    if "br" in corners:
        m[((w - 1 - x) + (h - 1 - y)) < cut] = 0.0
    if "tr" in corners:
        m[((w - 1 - x) + y) < cut] = 0.0
    if "bl" in corners:
        m[(x + (h - 1 - y)) < cut] = 0.0
    return m


def edge_distance(mask: np.ndarray) -> np.ndarray:
    """Distance (en pixels, approchée) au bord de la forme : 0 sur le contour."""
    h, w = mask.shape
    d = np.full((h, w), 99.0)
    inside = mask > 0.5
    d[~inside] = -1.0
    # Propagation simple (8 voisins), suffisante pour des bordures de 1 à 4 px.
    for step in range(8):
        cur = d.copy()
        for dy in (-1, 0, 1):
            for dx in (-1, 0, 1):
                if dx == 0 and dy == 0:
                    continue
                sh = np.full_like(d, -1.0)
                ys = slice(max(dy, 0), h + min(dy, 0))
                yd = slice(max(-dy, 0), h + min(-dy, 0))
                xs = slice(max(dx, 0), w + min(dx, 0))
                xd = slice(max(-dx, 0), w + min(-dx, 0))
                sh[yd, xd] = d[ys, xs]
                cand = np.where(sh < 0, 0.0, sh + 1.0)
                cur = np.where(inside, np.minimum(cur, cand), cur)
        d = cur
    # Bords de l'image : contour aussi.
    y, x = np.mgrid[0:h, 0:w]
    border = np.minimum(np.minimum(x, w - 1 - x), np.minimum(y, h - 1 - y)).astype(float)
    return np.where(inside, np.minimum(d, border), -1.0)


def compose(w, h, fill_top, fill_bottom, border, cut=0, corners="tl br", grain=0.0,
            highlight=0.0, inner_shadow=0.0, left_bar=None, bar_width=3, border2=None):
    mask = chamfer_mask(w, h, cut, corners)
    dist = edge_distance(mask)
    t = np.linspace(0.0, 1.0, h)[:, None, None]
    rgba = fill_top[None, None, :] * (1.0 - t) + fill_bottom[None, None, :] * t
    rgba = np.repeat(rgba, w, axis=1)
    if grain:
        g = brushed(w, h, grain)
        rgba[..., :3] += g[..., None]
    y = np.arange(h)[:, None]
    if inner_shadow:
        sh = np.clip(1.0 - (y - 1) / 6.0, 0.0, 1.0) * inner_shadow
        rgba[..., :3] *= (1.0 - sh)[..., None]
    if highlight:
        hl = ((dist >= 0.5) & (dist < 1.5) & (y <= h * 0.5)).astype(float)
        hl *= np.clip(1.0 - y / (h * 0.5), 0.0, 1.0)
        rgba[..., :3] += hl[..., None] * highlight
    if border2 is not None:
        b2 = ((dist >= 0.5) & (dist < 1.5)).astype(float)
        rgba = rgba * (1.0 - b2[..., None]) + border2[None, None, :] * b2[..., None]
    if left_bar is not None:
        x = np.arange(w)[None, :]
        lb = ((x >= 1) & (x < 1 + bar_width) & (dist >= 0)).astype(float)
        rgba = rgba * (1.0 - lb[..., None]) + left_bar[None, None, :] * lb[..., None]
    edge = ((dist >= 0) & (dist < 0.5)).astype(float)
    rgba = rgba * (1.0 - edge[..., None]) + border[None, None, :] * edge[..., None]
    rgba[..., 3] *= mask
    return np.clip(rgba, 0.0, 1.0)


def save(name: str, rgba: np.ndarray) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    img = Image.fromarray((rgba * 255.0 + 0.5).astype(np.uint8), "RGBA")
    img.save(OUT / f"{name}.png", optimize=True)
    print(f"{name}.png {img.size[0]}x{img.size[1]}")


def main() -> None:
    steel_t = hexc("#1b201e", 0.93)
    steel_b = hexc("#121514", 0.93)
    graphite = hexc("#3b423e", 1.0)
    graphite_lit = hexc("#5c645e", 1.0)
    ember = hexc("#e0913a", 1.0)
    ember_lit = hexc("#f4b764", 1.0)

    # Panneaux (marges 32, coins coupés de 16 px). Le centre est répété (grain uniforme).
    flat = (steel_t + steel_b) * 0.5
    save("panel", compose(128, 128, flat, flat, graphite, cut=16, grain=0.012, highlight=0.07))
    save("panel_header", compose(128, 128, hexc("#202624", 0.95), hexc("#151918", 0.95), graphite_lit, cut=16, grain=0.012, highlight=0.09))
    save("tooltip", compose(96, 96, hexc("#161a19", 0.97), hexc("#161a19", 0.97), graphite_lit, cut=10, grain=0.01, highlight=0.08))
    # Encarts creusés (listes, détails) : ombre intérieure en haut.
    save("inset", compose(64, 64, hexc("#0a0c0b", 0.72), hexc("#0f1211", 0.72), hexc("#262b29", 1.0), cut=6, inner_shadow=0.35))
    # Boutons secondaires.
    save("button", compose(64, 64, hexc("#181c1b", 0.78), hexc("#121514", 0.78), graphite, cut=8, highlight=0.05))
    save("button_hover", compose(64, 64, hexc("#2a2a22", 0.92), hexc("#1d1d18", 0.92), hexc("#7a6f55", 1.0), cut=8, highlight=0.07, left_bar=ember))
    save("button_pressed", compose(64, 64, hexc("#3a2a16", 0.95), hexc("#2a1f12", 0.95), ember, cut=8, left_bar=ember_lit))
    save("button_disabled", compose(64, 64, hexc("#121413", 0.5), hexc("#0f1110", 0.5), hexc("#262b28", 1.0), cut=8))
    # Bouton principal (braise) : un seul par écran.
    save("primary", compose(64, 64, hexc("#9b5c22", 0.96), hexc("#6d3c14", 0.96), hexc("#d08a3c", 1.0), cut=8, highlight=0.12))
    save("primary_hover", compose(64, 64, hexc("#b76d2a", 0.98), hexc("#82481a", 0.98), ember_lit, cut=8, highlight=0.16))
    save("primary_pressed", compose(64, 64, hexc("#6d3c14", 0.98), hexc("#5a3110", 0.98), ember_lit, cut=8))
    # Cases d'objets : creusées (ombre en haut, reflet en bas), carrées.
    save("slot", compose(64, 64, hexc("#0b0d0c", 0.88), hexc("#171a19", 0.88), hexc("#2c322f", 1.0), inner_shadow=0.45, border2=hexc("#0a0b0b", 0.9)))
    save("slot_hover", compose(64, 64, hexc("#141614", 0.92), hexc("#24251f", 0.92), hexc("#6e6550", 1.0), inner_shadow=0.35, border2=hexc("#0a0b0b", 0.9)))
    # Onglets.
    save("tab", compose(48, 48, hexc("#141716", 0.7), hexc("#101211", 0.7), hexc("#2d3330", 1.0), cut=6, corners="tl"))
    save("tab_hover", compose(48, 48, hexc("#22231e", 0.9), hexc("#191a16", 0.9), hexc("#5c5a4a", 1.0), cut=6, corners="tl"))
    save("tab_active", compose(48, 48, hexc("#2c2418", 0.95), hexc("#1d1912", 0.95), ember, cut=6, corners="tl", highlight=0.08))
    # Grain d'ambiance (fonds de menu, plein écran), raccordable.
    g = brushed(128, 128, 1.0)
    noise = np.zeros((128, 128, 4))
    noise[..., :3] = 0.5 + g[..., None] * 0.5
    noise[..., 3] = 1.0
    save("grain", np.clip(noise, 0.0, 1.0))


if __name__ == "__main__":
    main()
