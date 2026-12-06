#!/usr/bin/env python3
"""Prépare une version Web exportée pour la mise en ligne.

GitHub Pages laisse les navigateurs garder les fichiers en cache une dizaine de
minutes : juste après une mise à jour, un joueur pouvait recevoir la nouvelle page
avec l'ancien paquet du jeu (ou l'inverse). Ce script :

- renomme index.pck en index-<version>.pck et l'indique à la page (mainPack),
  pour qu'une nouvelle page charge forcément le nouveau paquet ;
- ajoute ?v=<version> au script du moteur ;
- inscrit l'identifiant de la version dans la page (window.CENDRES_BUILD),
  que le menu principal affiche.

Usage : python3 tools/web_release.py <dossier de l'export> <version> "<libellé>"
"""
import json
import re
import sys
from pathlib import Path


def main() -> int:
    if len(sys.argv) != 4:
        print(__doc__)
        return 2
    out = Path(sys.argv[1])
    version = re.sub(r"[^A-Za-z0-9_-]", "", sys.argv[2])
    label = sys.argv[3]
    html_path = out / "index.html"
    pck = out / "index.pck"
    if not version or not html_path.is_file() or not pck.is_file():
        print("Export introuvable ou version vide.", file=sys.stderr)
        return 1
    html = html_path.read_text(encoding="utf-8")

    match = re.search(r"const GODOT_CONFIG = (\{.*?\});", html)
    if match is None:
        print("GODOT_CONFIG introuvable dans index.html.", file=sys.stderr)
        return 1
    config = json.loads(match.group(1))
    packed = f"index-{version}.pck"
    sizes = config.get("fileSizes", {})
    if "index.pck" in sizes:
        sizes[packed] = sizes.pop("index.pck")
    config["mainPack"] = packed
    html = html.replace(match.group(0), "const GODOT_CONFIG = %s;" % json.dumps(config, separators=(",", ":"), ensure_ascii=False), 1)

    if '<script src="index.js"></script>' not in html:
        print("Script du moteur introuvable dans index.html.", file=sys.stderr)
        return 1
    html = html.replace('<script src="index.js"></script>', f'<script src="index.js?v={version}"></script>', 1)
    build = "<script>window.CENDRES_BUILD = %s;</script>\n" % json.dumps(label, ensure_ascii=False)
    html = html.replace("</head>", build + "</head>", 1)

    pck.rename(out / packed)
    html_path.write_text(html, encoding="utf-8")
    print(f"Version Web prête : {packed}, « {label} »")
    return 0


if __name__ == "__main__":
    sys.exit(main())
