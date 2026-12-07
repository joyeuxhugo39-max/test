#!/usr/bin/env python3
"""Dessine l'atlas du feuillage (style 32 bits) : quatre silhouettes découpées.

  0 (haut gauche)  rameau de pin : aiguilles autour d'un rameau, du tronc (u = 0) à la pointe
  1 (haut droite)  bouquet de feuilles (bouleau, buissons)
  2 (bas gauche)   touffe d'herbes hautes (pied en bas au centre)
  3 (bas droite)   fronde de fougère (base à gauche, pointe à droite)

Dessin à 4x puis réduction : couleur moyenne des pixels couverts, alpha net (seuil 50 %).
Écrit assets/textures/foliage.png (256 x 256, RGBA) et, pour chaque silhouette, sa couleur
moyenne linéaire dans assets/shaders/foliage_layers.gdshaderinc : le shader divise par cette
moyenne puis multiplie par la couleur de sommet (teinte de chaque arbre, comme les autres
objets), en gardant les variations de la texture.

Usage (depuis game/) : python3 tools/build_foliage.py
Prérequis : Python 3, Pillow, NumPy. Dessin entièrement procédural (aucune source externe).
"""
import math
import os
import sys

import numpy as np
from PIL import Image

CELL = 128
SS = 4
N = CELL * SS


class Canvas:
    def __init__(self) -> None:
        self.rgb = np.zeros((N, N, 3), np.float32)
        self.a = np.zeros((N, N), np.float32)

    def disc(self, x: float, y: float, r: float, col) -> None:
        """Disque plein (coordonnées 0..1, rayon en fraction de la cellule)."""
        cx, cy, rr = x * N, y * N, max(r * N, 0.7)
        x0, x1 = int(max(cx - rr - 1, 0)), int(min(cx + rr + 2, N))
        y0, y1 = int(max(cy - rr - 1, 0)), int(min(cy + rr + 2, N))
        if x0 >= x1 or y0 >= y1:
            return
        yy, xx = np.mgrid[y0:y1, x0:x1]
        m = (xx + 0.5 - cx) ** 2 + (yy + 0.5 - cy) ** 2 <= rr * rr
        self.rgb[y0:y1, x0:x1][m] = col
        self.a[y0:y1, x0:x1][m] = 1.0

    def line(self, p0, p1, r0: float, r1: float, c0, c1=None) -> None:
        c1 = c0 if c1 is None else c1
        length = math.hypot(p1[0] - p0[0], p1[1] - p0[1]) * N
        steps = max(int(length / max(min(r0, r1) * N * 0.8, 0.6)), 2)
        for i in range(steps + 1):
            t = i / steps
            col = [c0[k] + (c1[k] - c0[k]) * t for k in range(3)]
            self.disc(p0[0] + (p1[0] - p0[0]) * t, p0[1] + (p1[1] - p0[1]) * t, r0 + (r1 - r0) * t, col)

    def ellipse(self, x: float, y: float, rx: float, ry: float, ang: float, col, shade: float = 0.25) -> None:
        """Feuille : ellipse orientée, plus sombre sur un bord (nervure et volume)."""
        cx, cy = x * N, y * N
        R = max(rx, ry) * N + 2
        x0, x1 = int(max(cx - R, 0)), int(min(cx + R, N))
        y0, y1 = int(max(cy - R, 0)), int(min(cy + R, N))
        if x0 >= x1 or y0 >= y1:
            return
        yy, xx = np.mgrid[y0:y1, x0:x1]
        dx, dy = xx + 0.5 - cx, yy + 0.5 - cy
        ca, sa = math.cos(ang), math.sin(ang)
        u = (dx * ca + dy * sa) / (rx * N)
        v = (-dx * sa + dy * ca) / (ry * N)
        # Pointe de feuille : la largeur diminue vers l'extrémité (u > 0).
        width = np.sqrt(np.clip(1.0 - u * u, 0, 1)) * (1.0 - 0.35 * np.clip(u, 0, 1))
        m = (np.abs(u) <= 1.0) & (np.abs(v) <= width)
        k = 1.0 - shade * np.clip(v, 0, 1) - 0.18 * (np.abs(v) < 0.12)
        cols = np.stack([np.full(k.shape, c) for c in col], -1) * k[..., None]
        self.rgb[y0:y1, x0:x1][m] = cols[m]
        self.a[y0:y1, x0:x1][m] = 1.0

    def reduce(self) -> np.ndarray:
        a = self.a.reshape(CELL, SS, CELL, SS).mean(axis=(1, 3))
        c = (self.rgb * self.a[..., None]).reshape(CELL, SS, CELL, SS, 3).sum(axis=(1, 3))
        cov = self.a.reshape(CELL, SS, CELL, SS).sum(axis=(1, 3))
        col = c / np.maximum(cov, 1e-6)[..., None]
        out = np.zeros((CELL, CELL, 4), np.float32)
        out[..., :3] = col
        out[..., 3] = (a >= 0.45).astype(np.float32)
        return out


def jitter(rng, col, amt: float):
    j = rng.uniform(-amt, amt)
    return [min(max(c * (1.0 + j), 0.0), 1.0) for c in col]


def pine_branch(rng) -> np.ndarray:
    cv = Canvas()
    twig = (0.30, 0.22, 0.15)
    dark, light = (0.12, 0.22, 0.13), (0.30, 0.44, 0.20)
    # Rameau principal légèrement arqué, du bord gauche (tronc) vers la pointe.
    pts = [(0.02 + 0.95 * t, 0.5 + 0.04 * math.sin(t * 3.0) * (1 - t)) for t in np.linspace(0, 1, 24)]

    def needles(p0, p1, density: int, length: float, start: float) -> None:
        for i in range(density):
            t = start + (1 - start) * i / max(density - 1, 1)
            x = p0[0] + (p1[0] - p0[0]) * t
            y = p0[1] + (p1[1] - p0[1]) * t
            base = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
            for side in (-1, 1):
                a = base + side * rng.uniform(0.7, 1.15)
                ln = length * rng.uniform(0.75, 1.15) * (1.0 - 0.35 * t)
                tip = (x + math.cos(a) * ln, y + math.sin(a) * ln)
                c0 = jitter(rng, dark, 0.15)
                c1 = jitter(rng, light, 0.2)
                cv.line((x, y), tip, 0.0045, 0.003, c0, c1)

    for i in range(len(pts) - 1):
        cv.line(pts[i], pts[i + 1], 0.012 * (1 - i / 30), 0.011 * (1 - i / 30), twig)
    # Rameaux latéraux, en alternance, de plus en plus courts vers la pointe.
    k = 0
    for t in np.arange(0.08, 0.9, 0.065):
        i = int(t * (len(pts) - 1))
        x, y = pts[i]
        side = 1 if k % 2 else -1
        k += 1
        ln = (0.36 - 0.24 * t) * rng.uniform(0.85, 1.1)
        a = side * rng.uniform(0.6, 1.0)
        end = (x + math.cos(a) * ln, y + math.sin(a) * ln)
        cv.line((x, y), end, 0.006, 0.003, twig)
        needles((x, y), end, int(10 + 12 * ln / 0.3), 0.075, 0.05)
    needles(pts[0], pts[-1], 34, 0.085, 0.05)
    return cv.reduce()


def leaf_cluster(rng) -> np.ndarray:
    cv = Canvas()
    twig = (0.32, 0.27, 0.2)
    for _ in range(7):
        a = rng.uniform(0, math.tau)
        cv.line((0.5, 0.5), (0.5 + math.cos(a) * 0.36, 0.5 + math.sin(a) * 0.36), 0.008, 0.004, twig)
    base = [(0.22, 0.38, 0.14), (0.3, 0.46, 0.17), (0.38, 0.52, 0.2), (0.26, 0.42, 0.16)]
    for i in range(230):
        r = 0.42 * math.sqrt(rng.uniform(0.0, 1.0))
        a = rng.uniform(0, math.tau)
        x, y = 0.5 + math.cos(a) * r, 0.5 + math.sin(a) * r
        col = jitter(rng, base[rng.integers(len(base))], 0.18)
        # Haut du bouquet un peu plus clair (lumière du ciel), bord plus sombre.
        lit = 1.0 + 0.18 * (0.5 - y) - 0.2 * max(r - 0.3, 0) / 0.12
        col = [min(c * lit, 1.0) for c in col]
        cv.ellipse(x, y, rng.uniform(0.04, 0.055), rng.uniform(0.022, 0.03), a + rng.uniform(-0.6, 0.6), col)
    return cv.reduce()


def grass_tuft(rng) -> np.ndarray:
    cv = Canvas()
    for i in range(46):
        x0 = 0.5 + rng.uniform(-0.12, 0.12)
        h = rng.uniform(0.45, 0.92)
        lean = rng.uniform(-0.35, 0.35)
        bend = rng.uniform(-0.08, 0.08)
        c0 = jitter(rng, (0.2, 0.28, 0.12), 0.15)
        c1 = jitter(rng, (0.52, 0.56, 0.3), 0.15)
        prev = (x0, 0.99)
        for s in range(1, 9):
            t = s / 8
            p = (x0 + lean * h * t + bend * t * t, 0.99 - h * t)
            w0 = 0.012 * (1 - (s - 1) / 8) + 0.002
            w1 = 0.012 * (1 - s / 8) + 0.002
            ca = [c0[k] + (c1[k] - c0[k]) * (t - 0.125) for k in range(3)]
            cb = [c0[k] + (c1[k] - c0[k]) * t for k in range(3)]
            cv.line(prev, p, w0, w1, ca, cb)
            prev = p
    return cv.reduce()


def fern_frond(rng) -> np.ndarray:
    cv = Canvas()
    stem = (0.26, 0.3, 0.14)
    pts = [(0.03 + 0.93 * t, 0.5 - 0.06 * math.sin(t * 2.6)) for t in np.linspace(0, 1, 30)]
    for i in range(len(pts) - 1):
        cv.line(pts[i], pts[i + 1], 0.007, 0.006, stem)
    for i in range(2, len(pts) - 1):
        t = i / (len(pts) - 1)
        x, y = pts[i]
        ln = 0.3 * math.sin(math.pi * min(t * 1.15, 1.0)) * (1.0 - 0.4 * t) + 0.02
        for side in (-1, 1):
            a = side * (1.25 - 0.4 * t) + 0.25
            # Pinnule : suite de petites folioles de part et d'autre.
            n = max(int(ln / 0.016), 2)
            cv.line((x, y), (x + math.cos(a) * ln, y + math.sin(a) * ln), 0.004, 0.002, stem)
            for j in range(n):
                u = (j + 0.5) / n
                px = x + math.cos(a) * ln * u
                py = y + math.sin(a) * ln * u
                col = jitter(rng, (0.24, 0.42, 0.14), 0.16)
                for sd in (-1, 1):
                    cv.ellipse(px, py, 0.026 * (1.1 - 0.6 * u), 0.012 * (1.1 - 0.5 * u), a + sd * 0.8, col, 0.3)
    return cv.reduce()


def main() -> None:
    os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
    rng = np.random.default_rng(31)
    cells = [pine_branch(rng), leaf_cluster(rng), grass_tuft(rng), fern_frond(rng)]
    atlas = np.zeros((CELL * 2, CELL * 2, 4), np.float32)
    means = []
    for i, c in enumerate(cells):
        x, y = (i % 2) * CELL, (i // 2) * CELL
        atlas[y:y + CELL, x:x + CELL] = c
        m = c[..., 3] > 0.5
        lin = np.where(c[..., :3] <= 0.04045, c[..., :3] / 12.92, ((c[..., :3] + 0.055) / 1.055) ** 2.4)
        means.append(lin[m].mean(axis=0))
    # Sous les pixels transparents, la couleur moyenne : pas de liseré noir avec les mipmaps.
    for i in range(4):
        x, y = (i % 2) * CELL, (i // 2) * CELL
        cell = atlas[y:y + CELL, x:x + CELL]
        mean_srgb = cell[cell[..., 3] > 0.5][:, :3].mean(axis=0)
        cell[cell[..., 3] < 0.5, :3] = mean_srgb
    img = Image.fromarray((np.clip(atlas, 0, 1) * 255 + 0.5).astype(np.uint8), "RGBA")
    img.save("assets/textures/foliage.png")
    with open("assets/shaders/foliage_layers.gdshaderinc", "w", encoding="utf-8") as f:
        f.write("// Généré par tools/build_foliage.py : couleur moyenne (linéaire) de chaque silhouette.\n")
        f.write("const vec3 FOLIAGE_MEAN[4] = vec3[](%s);\n" % ", ".join(
            "vec3(%.4f, %.4f, %.4f)" % tuple(m) for m in means))
    print("assets/textures/foliage.png", [tuple(round(float(v), 4) for v in m) for m in means])


if __name__ == "__main__":
    sys.exit(main())
