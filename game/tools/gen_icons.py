#!/usr/bin/env python3
"""Génère les icônes originales des objets (SVG 128x128) dans assets/icons/.

Style : formes simples à contour sombre, aplats ombrés et reflets, palette
désaturée cohérente avec la direction artistique du jeu.
Usage : python3 tools/gen_icons.py  (depuis le dossier game/)
"""
import json
import os

OUT = os.path.join(os.path.dirname(__file__), "..", "assets", "icons")
INK = "#15110d"


class Icon:
    def __init__(self):
        self.parts = []

    def _shape(self, tag, attrs, fill, stroke=True, opacity=None, width=3.0):
        a = " ".join(f'{k}="{v}"' for k, v in attrs.items())
        s = f' stroke="{INK}" stroke-width="{width}" stroke-linejoin="round" stroke-linecap="round"' if stroke else ""
        o = f' opacity="{opacity}"' if opacity is not None else ""
        self.parts.append(f'<{tag} {a} fill="{fill}"{s}{o}/>')
        return self

    def poly(self, pts, fill, stroke=True, opacity=None, width=3.0):
        p = " ".join(f"{x:.1f},{y:.1f}" for x, y in pts)
        return self._shape("polygon", {"points": p}, fill, stroke, opacity, width)

    def rect(self, x, y, w, h, fill, r=0, stroke=True, opacity=None, width=3.0):
        return self._shape("rect", {"x": x, "y": y, "width": w, "height": h, "rx": r}, fill, stroke, opacity, width)

    def circle(self, cx, cy, r, fill, stroke=True, opacity=None, width=3.0):
        return self._shape("circle", {"cx": cx, "cy": cy, "r": r}, fill, stroke, opacity, width)

    def ellipse(self, cx, cy, rx, ry, fill, stroke=True, opacity=None, width=3.0):
        return self._shape("ellipse", {"cx": cx, "cy": cy, "rx": rx, "ry": ry}, fill, stroke, opacity, width)

    def path(self, d, fill, stroke=True, opacity=None, width=3.0):
        return self._shape("path", {"d": d}, fill, stroke, opacity, width)

    def line(self, x1, y1, x2, y2, color=INK, width=3.0, opacity=None):
        o = f' opacity="{opacity}"' if opacity is not None else ""
        self.parts.append(f'<line x1="{x1}" y1="{y1}" x2="{x2}" y2="{y2}" stroke="{color}" stroke-width="{width}" stroke-linecap="round"{o}/>')
        return self

    def polyline(self, pts, color=INK, width=3.0, opacity=None):
        p = " ".join(f"{x:.1f},{y:.1f}" for x, y in pts)
        o = f' opacity="{opacity}"' if opacity is not None else ""
        self.parts.append(f'<polyline points="{p}" fill="none" stroke="{color}" stroke-width="{width}" stroke-linecap="round" stroke-linejoin="round"{o}/>')
        return self

    def group(self, transform, build):
        self.parts.append(f'<g transform="{transform}">')
        build(self)
        self.parts.append("</g>")
        return self

    def svg(self, shadow=True):
        sh = '<ellipse cx="64" cy="112" rx="38" ry="7" fill="#000000" opacity="0.28"/>' if shadow else ""
        return ('<svg xmlns="http://www.w3.org/2000/svg" width="128" height="128" viewBox="0 0 128 128">'
                + sh + "".join(self.parts) + "</svg>")


def diag(build, angle=-40):
    """Objet long dessiné horizontalement puis incliné en diagonale."""
    i = Icon()
    i.group(f"rotate({angle} 64 64)", build)
    return i


# --- Matériaux ------------------------------------------------------------------

def wood():
    i = Icon()
    for (y, x0, x1) in [(78, 18, 98), (56, 28, 108), (34, 22, 96)]:
        i.rect(x0, y - 11, x1 - x0, 22, "#7a5434", r=8)
        i.rect(x0 + 4, y - 7, x1 - x0 - 16, 5, "#9c6e45", r=2, stroke=False)
        i.line(x0 + 14, y + 4, x0 + 40, y + 4, "#4e3420", 2)
        i.ellipse(x1 - 2, y, 9, 11, "#c79a62")
        i.ellipse(x1 - 2, y, 5, 6.5, "none", stroke=True, width=1.5)
        i.circle(x1 - 2, y, 1.5, "#6a4a2a", stroke=False)
    return i


def stone():
    i = Icon()
    i.poly([(20, 92), (28, 64), (52, 50), (74, 58), (82, 84), (66, 100), (32, 102)], "#7d7a72")
    i.poly([(30, 66), (52, 54), (70, 61), (56, 72), (36, 76)], "#a29e94", stroke=False)
    i.poly([(66, 100), (82, 84), (74, 92)], "#55524c", stroke=False)
    i.poly([(70, 96), (78, 70), (96, 62), (110, 76), (104, 98), (86, 104)], "#6c6962")
    i.poly([(80, 72), (96, 66), (104, 76), (90, 80)], "#94908a", stroke=False)
    return i


def fiber():
    i = Icon()
    cols = ["#8a9a4a", "#a3a85a", "#6f7f3a", "#b3b06a"]
    for k in range(9):
        x = 40 + k * 6
        c = cols[k % 4]
        i.path(f"M{x} 104 Q{x - 8 + k * 2} 60 {x - 18 + k * 4.5} 18", "none", stroke=False)
        i.polyline([(x, 104), (x - 4 + k, 62), (x - 16 + k * 4, 20)], INK, 6)
        i.polyline([(x, 104), (x - 4 + k, 62), (x - 16 + k * 4, 20)], c, 3.5)
    i.rect(38, 70, 54, 12, "#6b4a2a", r=3)
    i.line(42, 76, 88, 76, "#8a6a3a", 2)
    return i


def rope():
    i = Icon()
    i.ellipse(64, 70, 44, 32, "#a8895a", width=3.5)
    i.ellipse(64, 70, 33, 23, "none", width=2)
    i.ellipse(64, 70, 22, 15, "#2a2218")
    i.ellipse(64, 70, 44, 32, "none", width=3.5)
    for k in range(18):
        import math
        a = k / 18 * math.tau
        x, y = 64 + math.cos(a) * 38, 70 + math.sin(a) * 27
        i.line(x - 3, y - 3, x + 3, y + 3, "#7a6040", 2)
    i.path("M96 80 Q112 94 104 108", "none", width=7)
    i.path("M96 80 Q112 94 104 108", "none", stroke=False)
    i.polyline([(96, 80), (110, 94), (104, 108)], "#a8895a", 4)
    return i


def iron_ore():
    i = stone()
    for (x, y, r) in [(44, 72, 5), (58, 86, 4), (36, 88, 3.5), (90, 80, 4.5), (98, 72, 3)]:
        i.circle(x, y, r, "#c07a3a", width=1.5)
        i.circle(x - 1, y - 1, r * 0.4, "#e8b070", stroke=False)
    return i


def iron_ingot():
    i = Icon()
    i.poly([(18, 84), (34, 60), (110, 60), (110, 84), (94, 100), (18, 100)], "#5e636a")
    i.poly([(18, 84), (34, 60), (110, 60), (94, 84)], "#9aa0a8")
    i.poly([(94, 84), (110, 60), (110, 84), (94, 100)], "#4a4e54")
    i.poly([(30, 80), (40, 66), (84, 66), (76, 80)], "#b8bec6", stroke=False, opacity=0.6)
    i.poly([(32, 58), (44, 40), (104, 40), (104, 58)], "#7a8088", opacity=0.0, stroke=False)
    return i


def scrap_metal():
    i = Icon()
    i.poly([(14, 78), (60, 58), (76, 92), (30, 108)], "#6f6a62")
    i.poly([(20, 80), (58, 64), (64, 76), (26, 92)], "#8f8a80", stroke=False)
    i.poly([(52, 50), (98, 26), (114, 60), (68, 84)], "#7a5a42")
    i.poly([(60, 52), (96, 34), (104, 50), (66, 68)], "#9a7050", stroke=False)
    for (x, y) in [(62, 56), (100, 38), (74, 78), (106, 56)]:
        i.circle(x, y, 3, "#4a4440", width=1.5)
    i.circle(84, 52, 6, "#8a4a2a", stroke=False, opacity=0.6)
    i.circle(36, 96, 5, "#8a4a2a", stroke=False, opacity=0.6)
    return i


def nails():
    i = Icon()
    for (x, y, a) in [(30, 30, 30), (52, 24, 20), (74, 30, 40), (40, 52, 10)]:
        def b(ic, x=x, y=y):
            ic.rect(x - 2.5, y, 5, 64, "#9aa0a8", r=1)
            ic.poly([(x - 2.5, y + 64), (x + 2.5, y + 64), (x, y + 72)], "#9aa0a8")
            ic.rect(x - 8, y - 4, 16, 5, "#7a8088", r=1)
            ic.line(x - 0.5, y + 6, x - 0.5, y + 58, "#d0d4da", 1.5)
        i.group(f"rotate({a} {x} {y + 30})", b)
    return i


def cloth():
    i = Icon()
    i.poly([(16, 92), (24, 70), (104, 70), (112, 92), (104, 102), (24, 102)], "#7a6a58")
    i.poly([(22, 70), (30, 48), (98, 48), (106, 70)], "#9a8a72")
    i.poly([(30, 48), (40, 30), (88, 30), (98, 48)], "#b3a488")
    i.line(36, 84, 92, 84, "#5a4c3e", 2)
    i.line(44, 60, 84, 60, "#7a6a58", 2)
    i.line(48, 40, 80, 40, "#9a8a72", 2)
    i.polyline([(60, 30), (64, 20), (70, 30)], INK, 2.5)
    return i


def leather():
    i = Icon()
    i.path("M30 30 Q40 20 52 30 Q64 18 76 30 Q88 20 98 30 Q112 46 104 64 Q114 82 100 98 Q84 92 76 104 "
           "Q64 96 52 104 Q44 92 28 98 Q14 82 24 64 Q16 46 30 30 Z", "#8a5a3a")
    i.path("M40 42 Q64 32 88 42 Q96 64 86 86 Q64 94 42 86 Q32 64 40 42 Z", "#a06a44", stroke=False)
    i.path("M46 50 Q64 44 80 50", "none", width=2, opacity=0.5)
    return i


def electronics():
    i = Icon()
    i.rect(16, 30, 96, 68, "#2f5a3a", r=5)
    i.rect(22, 36, 84, 56, "#3a6a44", r=3, stroke=False)
    for (x1, y1, x2, y2) in [(26, 50, 50, 50), (50, 50, 50, 80), (60, 44, 100, 44), (74, 84, 102, 84), (30, 84, 42, 84)]:
        i.line(x1, y1, x2, y2, "#c9a84a", 2.5)
    i.rect(56, 52, 26, 22, "#1e1e22", r=2)
    for k in range(4):
        i.line(60 + k * 6, 48, 60 + k * 6, 52, "#b0b0b0", 2)
        i.line(60 + k * 6, 74, 60 + k * 6, 78, "#b0b0b0", 2)
    i.rect(88, 56, 12, 16, "#2a3a6a", r=2, width=2)
    i.circle(32, 66, 5, "#6a2a2a", width=2)
    i.circle(40, 40, 3, "#c9a84a", stroke=False)
    return i


def mech_parts():
    import math
    i = Icon()
    pts = []
    for k in range(16):
        a = k / 16 * math.tau
        r = 34 if k % 2 == 0 else 26
        pts.append((52 + math.cos(a) * r, 60 + math.sin(a) * r))
    i.poly(pts, "#7f858c")
    i.circle(52, 60, 18, "#9aa0a8", stroke=False)
    i.circle(52, 60, 9, "#3a3a3e")
    i.group("rotate(35 92 84)", lambda c: (
        c.rect(86, 60, 12, 46, "#a0a4aa", r=2),
        c.poly([(80, 52), (104, 52), (108, 62), (76, 62)], "#7a8088"),
        [c.line(86, 70 + k * 7, 98, 66 + k * 7, "#5a5e64", 2) for k in range(5)]))
    return i


def gunpowder():
    i = Icon()
    i.ellipse(64, 96, 42, 12, "#2a2826")
    i.path("M26 96 Q40 60 64 52 Q88 60 102 96 Z", "#353230")
    i.path("M44 80 Q56 62 70 60", "none", width=0)
    for (x, y) in [(50, 82), (62, 72), (74, 86), (84, 92), (44, 92), (66, 90)]:
        i.circle(x, y, 2, "#5a5650", stroke=False)
    i.rect(70, 22, 34, 30, "#7a6a4a", r=4)
    i.rect(70, 22, 34, 8, "#5a4c36", r=3)
    i.poly([(80, 36), (92, 36), (86, 46)], "#b8362a", stroke=False)
    return i


def duct_tape():
    i = Icon()
    i.ellipse(58, 64, 40, 40, "#8c8e90", width=3.5)
    i.ellipse(58, 64, 33, 33, "#a6a8aa", stroke=False)
    i.ellipse(58, 64, 18, 18, "#b49a6a", width=3)
    i.ellipse(58, 64, 12, 12, "#2a2622", width=2)
    i.poly([(92, 82), (114, 92), (106, 108), (86, 96)], "#9a9c9e")
    i.polyline([(106, 108), (110, 102), (114, 108)], INK, 2)
    i.path("M30 48 A33 33 0 0 1 58 31", "none", stroke=True, width=0)
    i.polyline([(32, 46), (44, 36), (58, 32)], "#d0d2d4", 3, opacity=0.8)
    return i


def chemicals():
    i = Icon()
    i.rect(54, 14, 20, 18, "#2a2a2a", r=3)
    i.path("M50 32 L78 32 L78 44 Q100 54 100 76 L100 104 Q100 110 94 110 L34 110 Q28 110 28 104 L28 76 Q28 54 50 44 Z", "#6a7a3a")
    i.path("M34 80 L94 80 L94 104 L34 104 Z", "#8aa040", stroke=False)
    i.rect(42, 56, 44, 30, "#d8cfb2", r=2, width=2)
    i.poly([(64, 60), (78, 82), (50, 82)], "#d49a3a", width=2)
    i.line(64, 67, 64, 75, INK, 2.5)
    i.circle(64, 79, 1.3, INK, stroke=False)
    i.path("M36 50 Q40 46 46 46", "none", stroke=False)
    i.polyline([(36, 62), (36, 96)], "#e8f0c0", 3, opacity=0.4)
    return i


def fuel():
    i = Icon()
    i.path("M22 40 L76 40 L96 58 L96 108 L22 108 Z", "#8a2e24")
    i.path("M28 46 L74 46 L90 60 L90 102 L28 102 Z", "#a63a2c", stroke=False)
    i.poly([(32, 54), (84, 96), (84, 102), (78, 102), (28, 62), (28, 54)], "#7a261e", stroke=False)
    i.poly([(84, 54), (32, 96), (32, 102), (38, 102), (88, 62), (88, 54)], "#7a261e", stroke=False, opacity=0.0)
    i.rect(30, 24, 30, 16, "#6a241c", r=4)
    i.rect(36, 28, 18, 8, "#2a1a16", r=2, stroke=False)
    i.rect(78, 28, 12, 18, "#5a5a5a", r=2)
    i.polyline([(30, 66), (30, 96)], "#e07a5a", 3, opacity=0.5)
    return i


# --- Nourriture et boissons -----------------------------------------------------

def berries():
    i = Icon()
    i.path("M60 40 Q40 18 22 28 Q34 46 60 40 Z", "#4a6a2a")
    i.path("M64 40 Q86 14 104 26 Q92 46 64 40 Z", "#5a7a34")
    i.line(62, 42, 62, 54, "#4a3a20", 3)
    for (x, y, c) in [(46, 66, "#7a1e2a"), (70, 62, "#8e2232"), (58, 84, "#6a1a26"), (82, 82, "#7a1e2a"),
                      (38, 88, "#8e2232"), (64, 102, "#7a1e2a"), (90, 100, "#5a1a2a")]:
        i.circle(x, y, 12, c)
        i.circle(x - 4, y - 4, 3.5, "#e0a0a8", stroke=False, opacity=0.7)
    return i


def mushroom():
    i = Icon()
    for (x, y, s, c) in [(46, 58, 1.0, "#8a5a3a"), (84, 72, 0.75, "#a06a40")]:
        i.path(f"M{x - 8 * s} {y} L{x - 10 * s} {y + 44 * s} Q{x} {y + 50 * s} {x + 10 * s} {y + 44 * s} L{x + 8 * s} {y} Z", "#d8ccb0")
        i.path(f"M{x - 34 * s} {y + 4 * s} Q{x - 30 * s} {y - 34 * s} {x} {y - 34 * s} Q{x + 30 * s} {y - 34 * s} {x + 34 * s} {y + 4 * s} Q{x} {y + 12 * s} {x - 34 * s} {y + 4 * s} Z", c)
        i.path(f"M{x - 22 * s} {y - 12 * s} Q{x - 14 * s} {y - 26 * s} {x} {y - 28 * s}", "none", stroke=False)
        i.polyline([(x - 22 * s, y - 10 * s), (x - 14 * s, y - 24 * s), (x - 2 * s, y - 27 * s)], "#d8a878", 3, opacity=0.6)
        i.circle(x + 12 * s, y - 14 * s, 4 * s, "#e8dcc0", stroke=False, opacity=0.8)
    return i


def raw_meat():
    i = Icon()
    i.path("M20 66 Q18 34 54 30 Q96 24 108 54 Q116 88 78 100 Q36 108 20 66 Z", "#e0c8b0")
    i.path("M28 66 Q28 40 56 38 Q92 34 100 58 Q104 84 76 92 Q42 98 28 66 Z", "#a8323a", stroke=False)
    i.path("M44 56 Q60 46 80 56", "none", stroke=False)
    i.polyline([(44, 58), (60, 50), (82, 58)], "#d0707a", 3, opacity=0.8)
    i.polyline([(46, 76), (66, 70), (86, 78)], "#7a1e26", 3, opacity=0.7)
    i.circle(70, 64, 7, "#efe4d2", width=2)
    return i


def cooked_meat():
    i = Icon()
    i.path("M20 66 Q18 34 54 30 Q96 24 108 54 Q116 88 78 100 Q36 108 20 66 Z", "#5a3420")
    i.path("M28 66 Q28 40 56 38 Q92 34 100 58 Q104 84 76 92 Q42 98 28 66 Z", "#7a4a2c", stroke=False)
    for k in range(4):
        i.line(36 + k * 16, 44, 52 + k * 16, 90, "#3a2014", 4)
    i.circle(70, 64, 7, "#d8c8a8", width=2)
    i.polyline([(40, 52), (56, 44), (70, 44)], "#a87a50", 3, opacity=0.7)
    return i


def canned_food():
    i = Icon()
    i.rect(30, 30, 68, 76, "#8a8e92", r=6)
    i.ellipse(64, 30, 34, 9, "#b0b4b8")
    i.ellipse(64, 30, 27, 6, "#8a8e92", width=1.5)
    i.rect(30, 46, 68, 42, "#7a3a2a", stroke=True, width=2)
    i.rect(30, 50, 68, 6, "#c9a84a", stroke=False)
    i.ellipse(64, 70, 14, 11, "#d8c8a0", width=2)
    i.circle(60, 68, 4, "#a8562a", stroke=False)
    i.circle(68, 72, 3, "#6a7a2a", stroke=False)
    i.polyline([(38, 36), (38, 100)], "#dfe2e6", 3, opacity=0.5)
    return i


def energy_bar():
    i = Icon()
    i.group("rotate(-25 64 64)", lambda c: (
        c.poly([(14, 52), (22, 48), (106, 48), (114, 52), (114, 76), (106, 80), (22, 80), (14, 76)], "#3a5a7a"),
        c.rect(40, 48, 48, 32, "#d49a3a", stroke=True, width=2),
        c.line(46, 58, 82, 58, INK, 3),
        c.line(46, 66, 74, 66, INK, 2),
        [c.line(16 + k * 2, 50, 16 + k * 2, 78, "#2a4a6a", 1) for k in range(3)],
        c.polyline([(24, 54), (36, 54)], "#7a9aba", 3, opacity=0.8)))
    return i


def stew():
    i = Icon()
    i.ellipse(64, 60, 46, 16, "#6a3a22")
    i.ellipse(64, 60, 40, 12, "#8a4a26", stroke=False)
    for (x, y, c) in [(48, 58, "#c07a3a"), (70, 56, "#6a8a3a"), (80, 62, "#c07a3a"), (58, 64, "#a05a3a")]:
        i.circle(x, y, 4.5, c, width=1.5)
    i.path("M18 60 Q20 104 64 106 Q108 104 110 60 Q100 74 64 76 Q28 74 18 60 Z", "#5a5e62")
    i.polyline([(28, 76), (40, 94)], "#9aa0a6", 3, opacity=0.6)
    for x in (48, 64, 80):
        i.polyline([(x, 40), (x - 4, 30), (x + 2, 20), (x - 2, 12)], "#d8d0c0", 3, opacity=0.45)
    return i


def bottle(water=None, label="#d8cfb2"):
    i = Icon()
    i.rect(54, 10, 20, 10, "#3a5a8a" if water else "#5a6066", r=2)
    i.path("M54 20 L74 20 L74 30 Q90 38 90 52 L90 104 Q90 112 82 112 L46 112 Q38 112 38 104 L38 52 Q38 38 54 30 Z",
           "#c8d4dc", opacity=0.9)
    if water:
        i.path("M40 58 L88 58 L88 104 Q88 110 82 110 L46 110 Q40 110 40 104 Z", water, stroke=False, opacity=0.85)
    i.rect(38, 66, 52, 22, label, width=2)
    i.polyline([(44, 40), (44, 100)], "#ffffff", 3, opacity=0.5)
    return i


def dirty_water():
    i = bottle("#6a5a34", "#8a7a5a")
    for (x, y) in [(50, 96), (70, 100), (62, 92), (78, 94)]:
        i.circle(x, y, 2.5, "#3a2e1a", stroke=False, opacity=0.8)
    return i


def clean_water():
    i = bottle("#4a8ab8", "#d8e4ea")
    i.path("M64 70 Q58 78 58 81 Q58 86 64 86 Q70 86 70 81 Q70 78 64 70 Z", "#3c8cc0", width=1.5)
    return i


def empty_bottle():
    return bottle(None, "#c8c0a8")


def soda():
    i = Icon()
    i.rect(36, 24, 56, 84, "#8e2a2a", r=8)
    i.ellipse(64, 24, 28, 7, "#b8bcc0")
    i.ellipse(64, 24, 20, 4.5, "#9a9ea2", width=1.5)
    i.rect(58, 18, 12, 5, "#d0d4d8", r=2, width=1.5)
    i.path("M36 64 Q64 50 92 64 L92 74 Q64 60 36 74 Z", "#e0d8c8", stroke=False)
    i.ellipse(64, 108, 28, 6, "#7a7e82")
    i.polyline([(44, 34), (44, 100)], "#e08080", 3, opacity=0.5)
    return i


def herbal_tea():
    i = Icon()
    i.path("M30 46 L98 46 L92 102 Q90 108 84 108 L44 108 Q38 108 36 102 Z", "#7a7e82")
    i.ellipse(64, 46, 34, 8, "#6a5a2a")
    i.ellipse(64, 46, 28, 5, "#8a7a3a", stroke=False)
    i.path("M96 56 Q114 60 110 76 Q106 88 92 86", "none", width=4)
    i.path("M54 44 Q60 36 70 40 Q66 48 54 44 Z", "#5a8a3a", width=2)
    for x in (50, 64, 78):
        i.polyline([(x, 34), (x - 4, 24), (x + 2, 16), (x - 2, 8)], "#d8d0c0", 3, opacity=0.45)
    i.polyline([(40, 56), (46, 98)], "#b0b4b8", 3, opacity=0.6)
    return i


# --- Soins ------------------------------------------------------------------------

def bandage():
    i = Icon()
    i.path("M60 72 Q90 66 108 88 L100 104 Q84 86 56 92 Z", "#e8e2d4")
    i.ellipse(48, 62, 34, 34, "#ece6d8", width=3.5)
    i.ellipse(48, 62, 26, 26, "#dcd4c2", stroke=False)
    i.ellipse(48, 62, 12, 12, "#bdb39c", width=2)
    i.ellipse(48, 62, 6, 6, "#4a443a", width=1.5)
    for k in range(3):
        i.line(70 + k * 10, 80 + k * 2, 74 + k * 10, 92 + k * 3, "#c8c0ae", 1.5)
    i.circle(98, 94, 3, "#a83a32", stroke=False, opacity=0.7)
    return i


def herbal_poultice():
    i = Icon()
    i.path("M22 70 Q24 44 64 40 Q104 44 106 70 Q104 98 64 102 Q24 98 22 70 Z", "#b8ab8a")
    i.path("M34 70 Q36 52 64 50 Q92 52 94 70 Q92 88 64 90 Q36 88 34 70 Z", "#6a8a3a", stroke=False)
    for (x, y, a) in [(52, 62, -30), (74, 64, 20), (62, 78, 80)]:
        i.group(f"rotate({a} {x} {y})", lambda c, x=x, y=y: (
            c.path(f"M{x - 12} {y} Q{x} {y - 8} {x + 12} {y} Q{x} {y + 8} {x - 12} {y} Z", "#4a7a2a", width=1.5),
            c.line(x - 10, y, x + 10, y, "#8aba5a", 1)))
    i.polyline([(30, 52), (44, 46)], "#e0d8c0", 3, opacity=0.7)
    return i


def painkillers():
    i = Icon()
    i.rect(38, 22, 52, 18, "#e8e4dc", r=3)
    for k in range(6):
        i.line(42 + k * 9, 24, 42 + k * 9, 38, "#b8b4ac", 2)
    i.rect(36, 40, 56, 66, "#c4742a", r=6)
    i.rect(36, 54, 56, 34, "#efe8d8", width=2)
    i.line(46, 64, 82, 64, INK, 3)
    i.line(46, 72, 72, 72, "#8a8070", 2)
    i.line(46, 79, 78, 79, "#8a8070", 2)
    i.polyline([(42, 46), (42, 100)], "#f0b070", 3, opacity=0.5)
    i.ellipse(98, 98, 9, 5, "#f0ece4", width=2)
    return i


def antibiotics():
    i = Icon()
    i.group("rotate(-12 64 64)", lambda c: (
        c.rect(20, 32, 88, 64, "#b8bcc2", r=5),
        c.rect(24, 36, 80, 56, "#d0d4da", r=3, stroke=False),
        [c.ellipse(36 + (k % 4) * 19, 50 + (k // 4) * 28, 7, 10, "#4a8a6a", width=2) for k in range(8)],
        [c.ellipse(34 + (k % 4) * 19, 46 + (k // 4) * 28, 2, 3, "#a8e0c0", stroke=False) for k in range(8)],
        c.ellipse(36 + 19 * 3, 78, 7, 10, "#8a8e94", width=2)))
    return i


def medkit():
    i = Icon()
    i.rect(44, 22, 40, 14, "none", r=5, width=4)
    i.rect(16, 34, 96, 72, "#a8322c", r=8)
    i.rect(16, 34, 96, 14, "#c03a32", r=6, stroke=False)
    i.rect(16, 62, 96, 6, "#7a221e", stroke=False)
    i.rect(54, 52, 20, 44, "#ece6da", width=2.5)
    i.rect(42, 64, 44, 20, "#ece6da", width=2.5)
    i.rect(55, 65, 18, 18, "#ece6da", stroke=False)
    i.rect(26, 34, 8, 72, "#c84a40", stroke=False, opacity=0.6)
    return i


# --- Outils et armes ------------------------------------------------------------------

def handle(c, x0=14, x1=100, y=64, h=9, col="#7a5434"):
    c.rect(x0, y - h / 2, x1 - x0, h, col, r=h / 2)
    c.line(x0 + 6, y - 1.5, x1 - 10, y - 1.5, "#a07048", 2, opacity=0.8)


def stone_axe():
    def b(c):
        handle(c, 10, 108)
        c.poly([(70, 34), (92, 30), (100, 52), (96, 64), (74, 64), (66, 48)], "#7d7a72")
        c.poly([(72, 38), (90, 35), (95, 50), (78, 52)], "#a29e94", stroke=False)
        for k in range(3):
            c.line(78 + k * 5, 56, 82 + k * 5, 74, "#b0905a", 3.5)
    return diag(b)


def stone_pickaxe():
    def b(c):
        handle(c, 8, 98)
        c.path("M80 14 Q102 36 104 64 Q102 92 80 114 Q92 90 92 64 Q92 38 80 14 Z", "#7d7a72")
        c.polyline([(84, 22), (97, 44), (99, 62)], "#a29e94", 3)
        for k in range(3):
            c.line(84 + k * 5, 56, 86 + k * 5, 72, "#b0905a", 3.5)
    return diag(b, -45)


def iron_axe():
    def b(c):
        handle(c, 10, 108)
        c.path("M84 56 L84 72 L96 72 Q110 86 112 98 Q120 74 118 50 Q110 60 96 56 Z", "#8a9098")
        c.path("M108 92 Q116 74 115 56", "none", stroke=False)
        c.polyline([(110, 90), (115, 72), (115, 58)], "#d8dde2", 3)
        c.rect(80, 54, 18, 20, "#6a7078", r=2)
    return diag(b, -45)


def iron_pickaxe():
    def b(c):
        handle(c, 8, 98)
        c.path("M78 10 Q104 34 106 64 Q104 94 78 118 Q94 92 94 64 Q94 36 78 10 Z", "#8a9098")
        c.polyline([(84, 20), (99, 42), (101, 62)], "#d8dde2", 3)
        c.rect(86, 54, 14, 20, "#5a6068", r=2)
    return diag(b, -45)


def flashlight():
    def b(c):
        c.poly([(84, 52), (124, 30), (124, 98), (84, 76)], "#f0e0a0", stroke=False, opacity=0.25)
        c.rect(18, 54, 56, 20, "#3a3c40", r=5)
        c.poly([(72, 50), (88, 44), (88, 84), (72, 78)], "#4a4c50")
        c.ellipse(88, 64, 5, 20, "#f4e8b8", width=2.5)
        c.rect(34, 50, 10, 6, "#8a2e24", r=2, width=2)
        for k in range(5):
            c.line(22 + k * 6, 58, 22 + k * 6, 70, "#2a2a2e", 2)
        c.line(24, 57, 70, 57, "#6a6c70", 2)
    return diag(b, -30)


def wooden_club():
    def b(c):
        c.path("M10 60 L56 58 Q92 48 116 52 Q124 64 116 76 Q92 80 56 70 L10 68 Z", "#7a5434")
        c.polyline([(60, 60), (92, 54), (112, 56)], "#a07048", 3)
        c.circle(96, 70, 3, "#4e3420", stroke=False)
        c.circle(84, 62, 2, "#4e3420", stroke=False)
        c.rect(12, 58, 22, 12, "#5a4a3a", r=3, width=2)
    return diag(b)


def spear():
    def b(c):
        c.rect(2, 61, 100, 7, "#7a5434", r=3)
        c.line(8, 63, 96, 63, "#a07048", 1.5)
        c.poly([(98, 56), (126, 64), (98, 72), (92, 64)], "#6c6962")
        c.poly([(100, 59), (120, 64), (100, 64)], "#a29e94", stroke=False)
        for k in range(3):
            c.line(88 + k * 4, 58, 90 + k * 4, 71, "#b0905a", 3)
    return diag(b, -42)


def knife():
    def b(c):
        c.rect(18, 56, 36, 16, "#2e2a26", r=5)
        for k in range(3):
            c.circle(28 + k * 10, 64, 2, "#8a8e94", stroke=False)
        c.rect(52, 52, 6, 24, "#6a7078", r=1)
        c.path("M58 56 L106 58 Q116 60 118 64 Q108 72 58 72 Z", "#9aa0a8")
        c.polyline([(62, 60), (104, 61)], "#e0e4e8", 2.5)
    return diag(b, -35)


def machete():
    def b(c):
        c.rect(8, 57, 30, 14, "#3a2a20", r=5)
        c.rect(36, 54, 5, 20, "#5a5e64", r=1)
        c.path("M41 57 L104 54 Q122 56 124 68 Q116 74 104 74 L41 72 Z", "#8a9098")
        c.polyline([(44, 70), (104, 72), (118, 68)], "#d8dce0", 2.5)
        c.circle(88, 64, 4, "#7a4a2a", stroke=False, opacity=0.5)
    return diag(b, -38)


def spiked_bat():
    def b(c):
        for k in range(5):
            x = 64 + k * 11
            c.line(x, 48 - k, x + 2, 38 - k, "#b0b4ba", 3)
            c.line(x + 4, 82 + k, x + 2, 92 + k, "#b0b4ba", 3)
        c.path("M10 60 L56 58 Q96 50 120 52 Q126 64 120 78 Q96 80 56 70 L10 68 Z", "#8a6a44")
        c.polyline([(60, 60), (96, 55), (116, 56)], "#b08a5a", 3)
        c.rect(10, 58, 30, 12, "#3a3a3a", r=3, width=2)
        for k in range(4):
            c.circle(66 + k * 14, 66, 2.5, "#c0c4ca", width=1.2)
    return diag(b)


def steel_pipe():
    def b(c):
        c.rect(10, 56, 110, 16, "#6a7078", r=4)
        c.ellipse(118, 64, 4, 8, "#2a2c30", width=2)
        c.line(40, 59, 112, 59, "#b8bec6", 3)
        c.rect(10, 55, 34, 18, "#2e2e2e", r=4, width=2.5)
        for k in range(4):
            c.line(16 + k * 8, 56, 20 + k * 8, 72, "#4a4a4a", 1.5)
        c.circle(84, 66, 4, "#8a4a2a", stroke=False, opacity=0.6)
    return diag(b, -40)


def fire_axe():
    def b(c):
        c.rect(8, 59, 98, 10, "#c8a050", r=4)
        c.line(14, 61, 100, 61, "#e8c878", 2)
        c.path("M86 52 L86 76 L96 76 Q108 92 112 104 Q124 78 120 46 Q112 56 96 52 Z", "#a8322c")
        c.path("M86 52 L80 40 L74 34 L84 34 L92 52 Z", "#a8322c")
        c.polyline([(112, 100), (119, 76), (118, 52)], "#e0e4e8", 3)
    return diag(b, -45)


def pistol():
    i = Icon()
    i.path("M18 40 L108 40 L108 60 L58 60 L54 64 L48 98 Q46 104 40 104 L26 104 Q20 104 22 98 L28 62 L18 60 Z", "#3a3c40")
    i.rect(18, 36, 90, 14, "#4a4c52", r=2)
    for k in range(5):
        i.line(70 + k * 6, 38, 70 + k * 6, 48, "#2a2c30", 2)
    i.path("M54 64 Q66 64 68 74 Q62 80 52 78", "none", width=3)
    i.rect(26, 66, 22, 30, "#5a4434", r=3, width=2)
    i.line(22, 40, 104, 40, "#8a8e96", 2, opacity=0.7)
    i.rect(104, 34, 4, 6, "#2a2c30", stroke=False)
    return i


def shotgun():
    def b(c):
        c.rect(40, 50, 86, 8, "#3a3c40", r=2)
        c.rect(52, 58, 62, 7, "#2e3034", r=2)
        c.rect(64, 57, 28, 11, "#6a4a2e", r=3, width=2)
        c.path("M2 62 L22 52 L46 50 L46 70 L36 70 Q30 82 18 84 L4 80 Z", "#6a4a2e")
        c.path("M40 70 Q46 80 54 72", "none", width=2.5)
        c.line(42, 52, 124, 52, "#7a7e86", 1.5)
        c.polyline([(8, 64), (24, 56), (40, 55)], "#8a6a48", 2.5)
    return diag(b, -25)


def hunting_rifle():
    def b(c):
        c.rect(46, 54, 80, 7, "#34363a", r=2)
        c.rect(48, 42, 40, 9, "#26282c", r=4)
        c.rect(44, 40, 8, 13, "#26282c", r=2, width=2)
        c.rect(84, 40, 8, 13, "#26282c", r=2, width=2)
        c.ellipse(91, 46, 2, 4, "#6ab0d0", stroke=False)
        c.path("M0 62 L22 54 L60 54 L104 56 L104 64 L58 66 L42 68 Q34 82 18 84 L2 80 Z", "#6e4a2a")
        c.polyline([(8, 62), (26, 57), (58, 57)], "#94683e", 2.5)
        c.path("M52 66 Q54 76 62 74", "none", width=2.5)
        c.line(56, 54, 62, 48, INK, 2.5)
    return diag(b, -25)


def cartridges(n, body, tip, length, width, base="#b08a3a", spacing=14, angle=0, cap=None):
    i = Icon()
    total = (n - 1) * spacing
    for k in range(n):
        x = 64 - total / 2 + k * spacing
        y_bottom = 100 - (k % 2) * 6
        y_top = y_bottom - length

        def b(c, x=x, y_bottom=y_bottom, y_top=y_top):
            c.rect(x - width / 2, y_top + width * 0.6, width, length - width * 0.6, body, r=1.5)
            if cap:
                c.rect(x - width / 2 - 1, y_bottom - length * 0.28, width + 2, length * 0.28, cap, r=1.5)
            if tip:
                c.path(f"M{x - width / 2} {y_top + width * 0.6} Q{x - width / 2} {y_top - width * 0.4} {x} {y_top - width * 0.6} "
                       f"Q{x + width / 2} {y_top - width * 0.4} {x + width / 2} {y_top + width * 0.6} Z", tip)
            c.line(x - width / 2 + 3, y_top + width, x - width / 2 + 3, y_bottom - 4, "#ffffff", 2, opacity=0.4)
        i.group(f"rotate({angle} {x} {y_bottom})", b)
    return i


def ammo_9mm():
    return cartridges(4, "#c09a40", "#a0684a", 40, 13, spacing=18)


def ammo_shells():
    return cartridges(3, "#a8322c", None, 56, 20, spacing=24, cap="#c8a050")


def ammo_rifle():
    return cartridges(4, "#c09a40", "#a0684a", 70, 11, spacing=18)


# --- Vêtements ------------------------------------------------------------------------------

def shade(hexcol, f):
    h = hexcol.lstrip("#")
    r, g, b = (int(h[k:k + 2], 16) for k in (0, 2, 4))
    if f < 0:
        r, g, b = (int(v * (1 + f)) for v in (r, g, b))
    else:
        r, g, b = (int(v + (255 - v) * f) for v in (r, g, b))
    return f"#{max(0, min(255, r)):02x}{max(0, min(255, g)):02x}{max(0, min(255, b)):02x}"


def pants(color, pockets=False):
    i = Icon()
    i.path("M34 18 L94 18 L104 110 L74 110 L64 50 L54 110 L24 110 Z", color)
    i.rect(34, 18, 60, 10, shade(color, -0.25), width=2.5)
    i.line(64, 28, 64, 50, INK, 2)
    i.polyline([(30, 40), (28, 104)], shade(color, 0.25), 3, opacity=0.7)
    if pockets:
        i.rect(26, 62, 16, 18, shade(color, -0.15), r=2, width=2)
        i.rect(86, 62, 16, 18, shade(color, -0.15), r=2, width=2)
    else:
        i.path("M38 30 Q44 42 54 32", "none", width=2)
        i.path("M90 30 Q84 42 74 32", "none", width=2)
    return i


def jeans():
    return pants("#3a4a5e")


def cargo_pants():
    return pants("#4b5236", True)


def jacket(color, armor=False):
    i = Icon()
    i.path("M44 18 L84 18 L108 34 L116 96 L100 98 L96 56 L94 110 L34 110 L32 56 L28 98 L12 96 L20 34 Z", color)
    i.path("M44 18 L64 40 L84 18", "none", width=2.5)
    i.line(64, 40, 64, 110, INK, 2.5)
    i.polyline([(24, 40), (18, 92)], shade(color, 0.25), 3, opacity=0.6)
    if armor:
        for (x, y) in [(38, 50), (68, 50), (38, 76), (68, 76)]:
            i.rect(x, y, 22, 22, "#7a7a72", r=2, width=2)
            i.circle(x + 4, y + 4, 1.8, "#3a3a36", stroke=False)
            i.circle(x + 18, y + 4, 1.8, "#3a3a36", stroke=False)
    else:
        i.rect(40, 70, 16, 4, shade(color, -0.3), stroke=False)
        i.rect(72, 70, 16, 4, shade(color, -0.3), stroke=False)
    return i


def leather_jacket():
    return jacket("#3b2a20")


def makeshift_armor():
    return jacket("#4a4a42", True)


def military_vest():
    i = Icon()
    c = "#3e4a32"
    i.path("M40 16 L56 16 L64 30 L72 16 L88 16 L100 40 L100 110 L28 110 L28 40 Z", c)
    for (x, y) in [(34, 60), (66, 60), (34, 84), (66, 84)]:
        i.rect(x, y, 28, 20, shade(c, -0.2), r=3, width=2)
        i.rect(x, y, 28, 7, shade(c, 0.1), r=2, width=1.5)
    i.line(64, 30, 64, 110, INK, 2)
    i.polyline([(32, 44), (32, 104)], shade(c, 0.3), 3, opacity=0.5)
    return i


def wool_hat():
    i = Icon()
    c = "#6b2e2a"
    i.path("M22 86 Q20 30 64 28 Q108 30 106 86 Z", c)
    for k in range(7):
        i.line(34 + k * 10, 40, 32 + k * 10, 84, shade(c, -0.25), 2)
    i.rect(18, 80, 92, 22, shade(c, -0.15), r=6)
    for k in range(9):
        i.line(24 + k * 10, 82, 24 + k * 10, 100, shade(c, -0.35), 1.5)
    i.circle(64, 24, 10, shade(c, 0.15))
    return i


def helmet(color, brim=True, light_bar=False):
    i = Icon()
    i.path("M18 84 Q18 30 64 28 Q110 30 110 84 Z", color)
    i.path("M30 70 Q32 40 62 36", "none", stroke=False)
    i.polyline([(30, 70), (34, 48), (58, 38)], shade(color, 0.35), 4, opacity=0.6)
    if brim:
        i.path("M8 86 Q64 76 120 86 L118 96 Q64 88 10 96 Z", shade(color, -0.2))
    if light_bar:
        i.rect(56, 28, 16, 56, shade(color, 0.12), width=2)
    return i


def hard_hat():
    return helmet("#c9a227", True, True)


def military_helmet():
    i = helmet("#47513a", False)
    i.path("M14 84 Q64 92 114 84 L114 92 Q64 102 14 92 Z", shade("#47513a", -0.25))
    for (x, y) in [(42, 52), (66, 46), (84, 62), (52, 70)]:
        i.circle(x, y, 6, "#3a4230", stroke=False, opacity=0.7)
    return i


def gas_mask():
    i = Icon()
    i.path("M26 40 Q64 10 102 40 Q110 76 86 96 L42 96 Q18 76 26 40 Z", "#2b2f2b")
    i.ellipse(46, 52, 14, 12, "#5a7a7a", width=3)
    i.ellipse(82, 52, 14, 12, "#5a7a7a", width=3)
    i.ellipse(42, 48, 4, 3, "#b0d0d0", stroke=False, opacity=0.7)
    i.ellipse(78, 48, 4, 3, "#b0d0d0", stroke=False, opacity=0.7)
    i.rect(48, 78, 32, 34, "#4a4a44", r=6)
    for k in range(4):
        i.line(52, 86 + k * 6, 76, 86 + k * 6, "#2a2a26", 2)
    i.line(10, 46, 26, 46, INK, 4)
    i.line(102, 46, 118, 46, INK, 4)
    return i


def work_boots():
    i = Icon()
    c = "#3a2b1e"
    i.path("M30 16 L70 16 L72 70 Q100 72 112 88 L112 102 L24 102 L24 70 Z", c)
    i.rect(22, 98, 92, 10, "#1e1814", r=3)
    for k in range(5):
        i.line(44, 26 + k * 9, 64, 24 + k * 9, "#c8b890", 2.5)
    i.polyline([(30, 24), (30, 92)], shade(c, 0.3), 3, opacity=0.6)
    i.path("M72 70 Q76 80 74 96", "none", width=2)
    return i


def bag(color, size=1.0, straps=True, pouches=0, woven=False):
    i = Icon()
    s = size
    w, h = 72 * s, 80 * s
    x0, y0 = 64 - w / 2, 108 - h
    if straps:
        i.path(f"M{x0 + 14} {y0 + 10} Q64 {y0 - 26} {x0 + w - 14} {y0 + 10}", "none", width=6)
    i.rect(x0, y0, w, h, color, r=14 * s)
    i.path(f"M{x0} {y0 + 24 * s} Q64 {y0 + 6 * s} {x0 + w} {y0 + 24 * s} L{x0 + w} {y0 + 14 * s} Q64 {y0 - 6 * s} {x0} {y0 + 14 * s} Z",
           shade(color, -0.2), width=2)
    if woven:
        for k in range(1, 6):
            i.line(x0 + 4, y0 + k * h / 6, x0 + w - 4, y0 + k * h / 6, shade(color, -0.25), 1.5)
            i.line(x0 + k * w / 6, y0 + 20, x0 + k * w / 6, y0 + h - 4, shade(color, -0.25), 1.5)
    for k in range(pouches):
        px = x0 + 8 + k * (w - 16) / max(1, pouches)
        i.rect(px, y0 + h * 0.55, (w - 16) / max(1, pouches) - 4, h * 0.34, shade(color, -0.12), r=4, width=2)
    if not woven:
        i.rect(x0 + w * 0.3, y0 + h * 0.36, w * 0.4, h * 0.16, shade(color, -0.12), r=3, width=2)
    i.polyline([(x0 + 6, y0 + 30), (x0 + 6, y0 + h - 12)], shade(color, 0.3), 3, opacity=0.5)
    return i


def fiber_bag():
    return bag("#8a7a4a", 0.85, True, 0, True)


def backpack():
    return bag("#5a3a2a", 1.0, True, 1)


def military_backpack():
    return bag("#4a5236", 1.15, True, 2)


# --- Mobilier (kits) --------------------------------------------------------------------------

def campfire_kit():
    i = Icon()
    for (x, y) in [(26, 96), (44, 104), (64, 106), (84, 104), (102, 96)]:
        i.ellipse(x, y, 11, 8, "#7d7a72")
    i.poly([(64, 22), (40, 92), (50, 94)], "#7a5434")
    i.poly([(64, 22), (88, 92), (78, 94)], "#6a4a2c")
    i.poly([(64, 22), (60, 96), (70, 96)], "#8a6040")
    i.path("M54 92 Q52 74 62 64 Q64 76 70 70 Q76 82 72 92 Z", "#d4702a", opacity=0.95)
    i.path("M60 92 Q60 82 64 76 Q68 84 66 92 Z", "#f0c050", stroke=False)
    return i


def workbench_kit():
    i = Icon()
    i.rect(14, 48, 100, 14, "#8a6040")
    i.line(20, 52, 108, 52, "#b08a5a", 2)
    for x in (20, 98):
        i.rect(x, 62, 10, 44, "#6a4a2c")
    i.rect(30, 80, 68, 6, "#6a4a2c", width=2)
    i.rect(70, 32, 30, 16, "#6a7078", r=2)
    i.rect(76, 26, 18, 6, "#4a4e54", width=2)
    i.group("rotate(-30 40 40)", lambda c: (c.rect(24, 36, 34, 5, "#7a5434", r=2, width=2), c.rect(52, 30, 8, 16, "#8a9098", width=2)))
    return i


def chest(color, metal):
    i = Icon()
    i.rect(14, 56, 100, 50, color, r=3)
    i.path("M14 56 L14 44 Q14 26 34 26 L94 26 Q114 26 114 44 L114 56 Z", shade(color, 0.12))
    for x in (30, 82):
        i.rect(x, 26, 12, 80, metal, width=2)
    i.line(14, 56, 114, 56, INK, 3)
    i.rect(56, 50, 16, 18, "#c9a84a", r=2, width=2.5)
    i.circle(64, 60, 2.5, INK, stroke=False)
    for k in range(3):
        i.line(18, 68 + k * 12, 28, 68 + k * 12, shade(color, -0.3), 2)
        i.line(46, 68 + k * 12, 80, 68 + k * 12, shade(color, -0.3), 2)
    return i


def chest_kit():
    return chest("#7a5434", "#5a5e62")


def large_chest_kit():
    return chest("#5a6066", "#3a3c40")


def furnace_kit():
    i = Icon()
    i.path("M22 108 L28 40 Q64 18 100 40 L106 108 Z", "#6c6962")
    for (y, off) in [(56, 0), (72, 10), (88, 0)]:
        for k in range(4):
            i.line(26 + off + k * 22, y, 26 + off + k * 22, y + 16, "#4a4844", 2)
        i.line(26, y, 102, y, "#4a4844", 2)
    i.path("M44 108 L44 80 Q64 64 84 80 L84 108 Z", "#2a1a14")
    i.path("M50 106 Q50 90 60 84 Q62 94 68 88 Q78 96 76 106 Z", "#d4702a", stroke=False)
    i.path("M58 106 Q60 98 64 94 Q68 100 68 106 Z", "#f0c050", stroke=False)
    i.rect(56, 10, 16, 20, "#4a4844")
    return i


def bedroll_kit():
    i = Icon()
    i.rect(16, 44, 82, 48, "#4a5a3a", r=24)
    i.ellipse(98, 68, 18, 24, "#5a6a48")
    i.path("M98 68 m-12 0 a12 16 0 1 0 24 0 a12 16 0 1 0 -24 0", "#3a4a2c", width=2)
    i.path("M98 68 m-6 0 a6 8 0 1 0 12 0 a6 8 0 1 0 -12 0", "#6a7a58", width=1.5)
    for x in (36, 70):
        i.rect(x, 40, 9, 56, "#6b4a2a", r=2, width=2)
    i.polyline([(24, 52), (90, 52)], "#7a8a68", 3, opacity=0.6)
    return i


def rain_collector_kit():
    i = Icon()
    i.path("M14 22 L114 22 L80 52 L48 52 Z", "#5a6066")
    i.path("M22 26 L106 26 L78 48 L50 48 Z", "#3c8cc0", stroke=False, opacity=0.8)
    i.rect(30, 54, 68, 56, "#3a5a7a", r=6)
    for y in (66, 96):
        i.rect(30, y, 68, 6, "#2a4058", stroke=False)
    i.rect(56, 48, 16, 8, "#4a4e54", width=2)
    i.polyline([(38, 60), (38, 104)], "#6a8aaa", 3, opacity=0.6)
    for (x, y) in [(44, 12), (64, 8), (86, 14)]:
        i.path(f"M{x} {y} Q{x - 4} {y + 6} {x} {y + 9} Q{x + 4} {y + 6} {x} {y} Z", "#6ab0e0", width=1.5)
    return i


# --- Divers ----------------------------------------------------------------------------------

def keycard():
    i = Icon()
    i.group("rotate(-15 64 64)", lambda c: (
        c.rect(14, 36, 100, 62, "#d8d4c8", r=8),
        c.rect(14, 36, 100, 18, "#8a2e24", r=6),
        c.rect(14, 48, 100, 6, "#8a2e24", stroke=False),
        c.rect(24, 62, 18, 14, "#c9a84a", r=2, width=2),
        c.line(28, 66, 38, 66, "#8a7030", 1.5), c.line(28, 72, 38, 72, "#8a7030", 1.5),
        c.line(52, 66, 100, 66, "#4a4640", 3), c.line(52, 76, 88, 76, "#8a8478", 2.5),
        c.line(52, 86, 94, 86, "#8a8478", 2.5),
        c.rect(20, 40, 30, 8, "#e8d8c0", r=2, stroke=False, opacity=0.6)))
    return i


def scrap_note():
    i = Icon()
    i.path("M26 18 L98 14 L104 44 L96 52 L106 74 L100 112 L30 114 L24 84 L32 76 L22 50 Z", "#d8cfb2")
    i.path("M26 18 L98 14 L100 24 L28 28 Z", "#c4b998", stroke=False)
    for k in range(7):
        y = 36 + k * 10
        i.polyline([(36, y), (52, y - 1), (66, y + 1), (84 - (k % 3) * 8, y)], "#3a342a", 2, opacity=0.8)
    i.circle(80, 96, 7, "#8a4a2a", stroke=False, opacity=0.35)
    return i


# --- Icônes d'interface (statistiques, effets, curseurs) -------------------------------

def _heart(i, col):
    i.path("M64 108 Q18 78 16 48 Q16 22 40 20 Q56 20 64 36 Q72 20 88 20 Q112 22 112 48 Q110 78 64 108 Z", col, width=5)
    i.path("M34 34 Q42 28 50 34", "none", stroke=False)
    i.polyline([(32, 44), (38, 32), (50, 30)], "#ffffff", 6, opacity=0.35)


def _drop(i, col, cx=64, top=14, scale=1.0):
    s = scale
    i.path(f"M{cx} {top} Q{cx + 40 * s} {top + 54 * s} {cx + 36 * s} {top + 74 * s} Q{cx + 30 * s} {top + 98 * s} {cx} {top + 98 * s} "
           f"Q{cx - 30 * s} {top + 98 * s} {cx - 36 * s} {top + 74 * s} Q{cx - 40 * s} {top + 54 * s} {cx} {top} Z", col, width=5)
    i.polyline([(cx - 20 * s, top + 64 * s), (cx - 20 * s, top + 80 * s), (cx - 10 * s, top + 90 * s)], "#ffffff", 6, opacity=0.35)


def _drumstick(i, col):
    i.group("rotate(-40 64 64)", lambda c: (
        c.rect(58, 70, 12, 34, "#e8dcc0", r=5, width=5),
        c.circle(56, 108, 9, "#e8dcc0", width=5), c.circle(72, 108, 9, "#e8dcc0", width=5),
        c.rect(58, 70, 12, 30, "#e8dcc0", stroke=False),
        c.path("M64 12 Q100 16 100 48 Q100 76 70 80 L58 80 Q28 76 28 48 Q28 16 64 12 Z", col, width=5),
        c.polyline([(40, 40), (48, 26), (62, 22)], "#ffffff", 6, opacity=0.3)))


def _moon(i, col):
    i.path("M78 14 Q34 18 30 64 Q34 110 80 114 Q50 96 50 64 Q50 32 78 14 Z", col, width=5)
    i.circle(84, 40, 4, col, stroke=False)
    i.circle(98, 62, 3, col, stroke=False)


def _bolt(i, col):
    i.poly([(72, 8), (30, 72), (60, 72), (50, 120), (98, 50), (66, 50), (80, 8)], col, width=5)


def _cross(i):
    i.line(18, 18, 110, 110, "#cf4a3c", 12)
    i.line(18, 18, 110, 110, "#15110d", 4, opacity=0.4)


def ui_stat_health():
    i = Icon(); _heart(i, "#b9372e"); return i


def ui_stat_hunger():
    i = Icon(); _drumstick(i, "#c97b2b"); return i


def ui_stat_thirst():
    i = Icon(); _drop(i, "#3c8cc0"); return i


def ui_stat_energy():
    i = Icon(); _moon(i, "#c4b24a"); return i


def ui_stat_stamina():
    i = Icon(); _bolt(i, "#8db36a"); return i


def ui_fx_bleeding():
    i = Icon()
    _drop(i, "#b9372e", 46, 10, 0.7)
    _drop(i, "#8e2232", 84, 40, 0.6)
    return i


def ui_fx_food_poisoning():
    i = Icon()
    i.circle(64, 64, 46, "#6a8a2a", width=5)
    i.polyline([(30, 52), (44, 44), (58, 52), (72, 44), (86, 52), (98, 44)], "#15110d", 6)
    i.polyline([(30, 80), (44, 72), (58, 80), (72, 72), (86, 80), (98, 72)], "#15110d", 6)
    return i


def ui_fx_infection():
    import math
    i = Icon()
    for k in range(8):
        a = k / 8 * math.tau
        x1, y1 = 64 + math.cos(a) * 30, 64 + math.sin(a) * 30
        x2, y2 = 64 + math.cos(a) * 52, 64 + math.sin(a) * 52
        i.line(x1, y1, x2, y2, "#15110d", 9)
        i.line(x1, y1, x2, y2, "#7a9a3a", 4)
        i.circle(x2, y2, 7, "#9aba4a", width=4)
    i.circle(64, 64, 32, "#7a9a3a", width=5)
    i.circle(56, 58, 6, "#4a6a2a", stroke=False)
    i.circle(74, 72, 5, "#4a6a2a", stroke=False)
    return i


def ui_fx_toxic():
    i = Icon()
    i.circle(64, 64, 54, "#c4b02a", width=5)
    for (x, y) in [(64, 36), (40, 78), (88, 78)]:
        i.circle(x, y, 18, "#15110d", stroke=False)
    i.circle(64, 64, 10, "#c4b02a", width=4)
    return i


def ui_fx_painkillers():
    i = Icon()
    i.group("rotate(-40 64 64)", lambda c: (
        c.rect(22, 44, 84, 40, "#e8e4dc", r=20, width=5),
        c.path("M64 44 L86 44 Q106 44 106 64 Q106 84 86 84 L64 84 Z", "#c4742a", width=5),
        c.polyline([(34, 54), (54, 54)], "#ffffff", 6, opacity=0.6)))
    return i


def ui_fx_well_fed():
    i = Icon(); _drumstick(i, "#86b356"); return i


def ui_fx_warm():
    i = Icon()
    i.path("M64 10 Q100 46 98 78 Q96 112 64 116 Q32 112 30 78 Q30 56 48 40 Q50 60 60 64 Q54 36 64 10 Z", "#d4702a", width=5)
    i.path("M64 62 Q82 80 78 96 Q74 108 64 108 Q52 108 50 96 Q50 82 64 62 Z", "#f0c050", stroke=False)
    return i


def ui_fx_starving():
    i = Icon(); _drumstick(i, "#cf4a3c"); _cross(i); return i


def ui_fx_hungry():
    i = Icon(); _drumstick(i, "#e0a63e"); return i


def ui_fx_dehydrated():
    i = Icon(); _drop(i, "#cf4a3c"); _cross(i); return i


def ui_fx_thirsty():
    i = Icon(); _drop(i, "#e0a63e"); return i


def ui_fx_exhausted():
    i = Icon(); _moon(i, "#cf4a3c"); _cross(i); return i


def ui_fx_tired():
    i = Icon(); _moon(i, "#e0a63e"); return i


def ui_fx_overloaded():
    i = Icon()
    i.path("M46 30 Q46 12 64 12 Q82 12 82 30", "none", width=10)
    i.path("M46 30 Q46 12 64 12 Q82 12 82 30", "none", stroke=False)
    i.polyline([(46, 32), (46, 16), (82, 16), (82, 32)], "#6a6c70", 6)
    i.path("M30 40 L98 40 L114 112 L14 112 Z", "#4a4c50", width=5)
    i.path("M56 66 L72 66 L72 94 L56 94 Z", "#e0a63e", stroke=False)
    return i


def ui_armor():
    i = Icon()
    i.path("M64 10 L106 24 Q108 84 64 118 Q20 84 22 24 Z", "#7a8088", width=5)
    i.path("M64 22 L94 32 Q94 78 64 104 Z", "#9aa0a8", stroke=False)
    return i


def ui_level():
    import math
    i = Icon()
    pts = []
    for k in range(10):
        a = -math.pi / 2 + k * math.pi / 5
        r = 54 if k % 2 == 0 else 24
        pts.append((64 + math.cos(a) * r, 68 + math.sin(a) * r))
    i.poly(pts, "#d8b25a", width=5)
    return i


def ui_sun():
    import math
    i = Icon()
    for k in range(8):
        a = k / 8 * math.tau
        i.line(64 + math.cos(a) * 36, 64 + math.sin(a) * 36, 64 + math.cos(a) * 56, 64 + math.sin(a) * 56, "#e0a63e", 8)
    i.circle(64, 64, 28, "#e0a63e", width=5)
    return i


def ui_moon():
    i = Icon(); _moon(i, "#a8b8d8"); return i


def ui_skull():
    i = Icon()
    i.path("M64 10 Q110 10 110 56 Q110 78 94 86 L94 108 L34 108 L34 86 Q18 78 18 56 Q18 10 64 10 Z", "#ddd6c1", width=5)
    i.circle(44, 58, 13, "#15110d", stroke=False)
    i.circle(84, 58, 13, "#15110d", stroke=False)
    i.poly([(64, 70), (56, 86), (72, 86)], "#15110d", stroke=False)
    for x in (50, 64, 78):
        i.line(x, 94, x, 108, "#15110d", 4)
    return i


def ui_lock():
    i = Icon()
    i.path("M38 56 L38 38 Q38 14 64 14 Q90 14 90 38 L90 56", "none", width=14)
    i.polyline([(38, 56), (38, 38), (46, 20), (64, 16), (82, 20), (90, 38), (90, 56)], "#8a8e94", 8)
    i.rect(24, 54, 80, 62, "#c9a84a", r=8, width=5)
    i.circle(64, 80, 9, "#15110d", stroke=False)
    i.rect(60, 82, 8, 18, "#15110d", stroke=False)
    return i


def ui_cursor_crosshair():
    i = Icon()
    for (x1, y1, x2, y2) in [(64, 16, 64, 46), (64, 82, 64, 112), (16, 64, 46, 64), (82, 64, 112, 64)]:
        i.line(x1, y1, x2, y2, "#15110d", 14)
        i.line(x1, y1, x2, y2, "#efe6cf", 6)
    i.circle(64, 64, 6, "#d49a3a", width=4)
    return i


def ui_cursor_arrow():
    i = Icon()
    i.poly([(8, 6), (8, 100), (34, 76), (52, 118), (70, 110), (52, 70), (88, 70)], "#ddd6c1", width=7)
    i.poly([(18, 28), (18, 76), (30, 64)], "#ffffff", stroke=False, opacity=0.5)
    return i


def ui_build_floor():
    i = Icon()
    i.poly([(64, 30), (116, 56), (64, 82), (12, 56)], "#8a6a44", width=4)
    for k in range(1, 5):
        i.line(12 + k * 10.4, 56 - k * 5.2, 64 + k * 10.4, 82 - k * 5.2, "#5a4026", 2.5)
    i.poly([(12, 56), (64, 82), (64, 96), (12, 70)], "#6a4a2c", width=4)
    i.poly([(64, 82), (116, 56), (116, 70), (64, 96)], "#4e3420", width=4)
    return i


def ui_build_wall():
    i = Icon()
    i.poly([(20, 40), (84, 18), (84, 92), (20, 114)], "#8a6a44", width=4)
    i.poly([(84, 18), (108, 30), (108, 104), (84, 92)], "#5a4026", width=4)
    for k in range(1, 5):
        x = 20 + k * 12.8
        i.line(x, 40 - k * 4.4, x, 114 - k * 4.4, "#5a4026", 2.5)
    i.line(20, 70, 84, 48, "#3a2a1a", 4)
    return i


def ui_build_door():
    i = Icon()
    i.poly([(22, 34), (90, 12), (90, 96), (22, 118)], "#6a6058", width=4)
    i.poly([(38, 38), (74, 26), (74, 96), (38, 108)], "#2a2420", width=3)
    i.poly([(38, 38), (60, 44), (60, 114), (38, 108)], "#8a6a44", width=4)
    i.circle(55, 76, 3.5, "#c9a84a", width=2)
    return i


def ui_build_manage():
    i = Icon()
    i.group("rotate(-45 64 64)", lambda c: (
        c.rect(56, 40, 16, 76, "#7a5434", r=4, width=4),
        c.rect(30, 12, 68, 30, "#7a8088", r=4, width=4),
        c.rect(30, 12, 22, 30, "#5a6068", r=3, width=3)))
    return i


def generate_ui():
    out = os.path.join(os.path.dirname(__file__), "..", "assets", "ui")
    os.makedirs(out, exist_ok=True)
    n = 0
    for name, fn in list(globals().items()):
        if name.startswith("ui_") and callable(fn):
            with open(os.path.join(out, name[3:] + ".svg"), "w") as f:
                f.write(fn().svg(shadow=False))
            n += 1
    print(f"{n} icônes d'interface générées")


ICONS = {name: fn for name, fn in globals().items() if callable(fn) and not name.startswith("_")}


def main():
    os.makedirs(OUT, exist_ok=True)
    items = json.load(open(os.path.join(os.path.dirname(__file__), "..", "data", "items.json")))
    missing = []
    count = 0
    for it in items:
        name = it.get("icon", it["id"])
        fn = ICONS.get(name)
        if fn is None:
            missing.append(name)
            continue
        icon = fn()
        with open(os.path.join(OUT, name + ".svg"), "w") as f:
            f.write(icon.svg())
        count += 1
    print(f"{count} icônes générées")
    if missing:
        print("Sans dessin :", ", ".join(missing))
    generate_ui()


if __name__ == "__main__":
    main()
