#!/usr/bin/env python3
"""Prépare les personnages du jeu à partir du pack « Scitizia : pessoas » (CC0 1.0).

Source : https://github.com/kayquer/scitizia-pessoas-64 (modèles low-poly 32 bits aux
proportions réalistes, une malle pondérée et une texture peinte 256x512 par personnage).

Pour chaque corps retenu (BODIES), l'outil écrit dans assets/characters/ :
  <id>.glb : maillage et squelette seuls (ni texture, ni matériau, ni animation) :
    - bras abaissés dans la pose de repos naturelle du clip « parado » (au lieu de la pose en A) ;
    - personnage tourné vers -Z (repère du jeu) et hauteur ramenée vers 1,78 m ;
    - os renommés comme ceux de HumanoidModel (hips, spine, head, shoulder_l...), rotations de
      repos nulles : une rotation d'os s'exprime dans le repère du personnage, comme pour
      l'ancien squelette généré par code, et les animations procédurales s'appliquent telles quelles ;
    - TEXCOORD_1 (UV2 dans Godot) = position de repos (x, y) : salissures et sang placés
      sur le corps (bas du pantalon, mains, bouche) par le shader des personnages.
  <id>.png : texture d'origine ; l'alpha code la zone de chaque texel (voir ZONES), lue par
    assets/shaders/character_tex.gdshader pour teindre les vêtements, verdir la peau des
    infectés, faire luire leurs yeux, masquer le bas du visage des pillards...
et data/characters.json : hauteur, sexe, mesures de la tête et du torse (accessoires),
luminosité moyenne des vêtements (teinture), mots-clés.

Usage (depuis game/, accès réseau à raw.githubusercontent.com la première fois) :
    python3 tools/build_characters.py /tmp/cache_scitizia
Prérequis : Python 3, Pillow, NumPy.
"""
import json
import os
import struct
import sys
import urllib.request

import numpy as np
from PIL import Image

REPO = "https://raw.githubusercontent.com/kayquer/scitizia-pessoas-64/main/"
OUT = "assets/characters"
DATA = "data/characters.json"

# id: (sexe, mots-clés). Les rôles (joueur, rôdeur, pillard...) sont choisis par le jeu
# (CharacterBodies) d'après ces mots-clés.
BODIES = {
    "multidao_01": ("m", ["civil", "jeune"]),
    "multidao_02": ("f", ["civil", "jeune"]),
    "multidao_03": ("m", ["civil", "age", "chapeau"]),
    "multidao_04": ("f", ["civil", "age", "lunettes"]),
    "multidao_05": ("m", ["civil", "barbe", "veste"]),
    "multidao_06": ("m", ["ouvrier", "chauve", "gilet"]),
    "multidao_07": ("m", ["civil", "jeune", "short"]),
    "multidao_08": ("m", ["ouvrier", "combinaison", "gants"]),
    "multidao_09": ("f", ["civil", "veste"]),
    "multidao_11": ("m", ["civil", "age", "short", "casquette"]),
    "multidao_12": ("f", ["civil", "age", "foulard"]),
    "multidao_15": ("m", ["civil", "barbe", "casquette"]),
    "multidao_17": ("m", ["civil", "costume"]),
    "multidao_18": ("m", ["ouvrier", "gilet"]),
    "multidao_19": ("f", ["civil", "jeune", "short"]),
    "multidao_20": ("m", ["civil", "veste"]),
    "multidao_21": ("m", ["civil", "age", "chauve", "lunettes"]),
    "multidao_24": ("m", ["civil", "barbe", "grand"]),
}

NAMES = {"Quadril": "hips", "Coluna": "spine", "Peito": "chest", "Pescoco": "neck", "Cabeca": "head",
         "Ombro_E": "clavicle_l", "Braco_E": "shoulder_l", "Antebraco_E": "elbow_l", "Mao_E": "hand_l",
         "Ombro_D": "clavicle_r", "Braco_D": "shoulder_r", "Antebraco_D": "elbow_r", "Mao_D": "hand_r",
         "Coxa_E": "hip_l", "Canela_E": "knee_l", "Pe_E": "foot_l",
         "Coxa_D": "hip_r", "Canela_D": "knee_r", "Pe_D": "foot_r"}
ARM = {"Ombro_E", "Braco_E", "Antebraco_E", "Mao_E", "Ombro_D", "Braco_D", "Antebraco_D", "Mao_D"}

# Zones codées dans l'alpha de la texture : alpha = (zone * 32 + 16) / 255.
ZONES = {"upper": 0, "lower": 1, "shoes": 2, "skin": 3, "hair": 4, "eye_white": 5, "pupil": 6, "mouth": 7}
# Partie du corps (os dominant) -> zone par défaut des texels qui ne sont pas de la peau.
PART_ZONE = {"hips": "lower", "spine": "upper", "chest": "upper", "neck": "upper", "head": "hair",
             "clavicle": "upper", "shoulder": "upper", "elbow": "upper", "hand": "upper",
             "hip": "lower", "knee": "lower", "foot": "shoes"}


# --- Lecture d'un .glb ---------------------------------------------------------------

CT = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
NC = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def load_glb(path):
    data = open(path, "rb").read()
    magic, _ver, length = struct.unpack_from("<III", data, 0)
    if magic != 0x46546C67:
        raise ValueError("pas un fichier glb : " + path)
    off, js, bin_ = 12, None, b""
    while off < length:
        clen, ctype = struct.unpack_from("<II", data, off)
        chunk = data[off + 8: off + 8 + clen]
        if ctype == 0x4E4F534A:
            js = json.loads(chunk)
        else:
            bin_ = chunk
        off += 8 + clen
    return js, bin_


def accessor(js, bin_, idx):
    a = js["accessors"][idx]
    bv = js["bufferViews"][a["bufferView"]]
    dt = np.dtype(CT[a["componentType"]])
    n = NC[a["type"]]
    off = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride", 0)
    count = a["count"]
    if stride and stride != n * dt.itemsize:
        raw = np.frombuffer(bin_, dtype=np.uint8, count=stride * count, offset=off).reshape(count, stride)
        arr = raw[:, :n * dt.itemsize].copy().view(dt).reshape(count, n)
    else:
        arr = np.frombuffer(bin_, dtype=dt, count=count * n, offset=off).reshape(count, n).copy()
    if a.get("normalized"):
        arr = arr.astype(np.float32) / np.iinfo(dt).max
    return arr


def quat_mat(q):
    x, y, z, w = q
    return np.array([
        [1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
        [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
        [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]])


def node_local(n, rot=None):
    if "matrix" in n:
        return np.array(n["matrix"], dtype=float).reshape(4, 4).T
    m = np.eye(4)
    s = np.array(n.get("scale", [1, 1, 1]), dtype=float)
    q = rot if rot is not None else n.get("rotation", [0, 0, 0, 1])
    m[:3, :3] = quat_mat(q) * s
    m[:3, 3] = n.get("translation", [0, 0, 0])
    return m


# --- Conversion d'un corps -----------------------------------------------------------

def convert(js, b):
    nodes = js["nodes"]
    parent = {}
    for i, n in enumerate(nodes):
        for c in n.get("children", []):
            parent[c] = i
    skin = js["skins"][0]
    joints = skin["joints"]
    # Bras : rotations locales de la première image du clip « parado ».
    pose_rot = {}
    for an in js.get("animations", []):
        if an["name"] != "parado":
            continue
        for ch in an["channels"]:
            node = ch["target"]["node"]
            if ch["target"]["path"] == "rotation" and nodes[node].get("name") in ARM:
                q = accessor(js, b, an["samplers"][ch["sampler"]]["output"])[0].astype(float)
                pose_rot[node] = q / np.linalg.norm(q)
    glob = {}

    def posed(i):
        if i not in glob:
            m = node_local(nodes[i], pose_rot.get(i))
            glob[i] = posed(parent[i]) @ m if i in parent else m
        return glob[i]

    prim = js["meshes"][0]["primitives"][0]
    att = prim["attributes"]
    pos = accessor(js, b, att["POSITION"]).astype(float)
    nor = accessor(js, b, att["NORMAL"]).astype(float)
    uv = accessor(js, b, att["TEXCOORD_0"]).astype(np.float32)
    jt = accessor(js, b, att["JOINTS_0"]).astype(np.uint8)
    wt = accessor(js, b, att["WEIGHTS_0"]).astype(float)
    wt /= wt.sum(1, keepdims=True)
    idx = accessor(js, b, prim["indices"]).reshape(-1).astype(np.uint32)
    ibm = accessor(js, b, skin["inverseBindMatrices"]).reshape(-1, 4, 4).transpose(0, 2, 1).astype(float)
    skinm = np.stack([posed(j) @ ibm[k] for k, j in enumerate(joints)])
    ph = np.concatenate([pos, np.ones((len(pos), 1))], 1)
    newp = np.zeros_like(pos)
    newn = np.zeros_like(nor)
    for c in range(4):
        m = skinm[jt[:, c]]
        w = wt[:, c:c + 1]
        newp += w * np.einsum("nij,nj->ni", m, ph)[:, :3]
        newn += w * np.einsum("nij,nj->ni", m[:, :3, :3], nor)
    newn /= np.linalg.norm(newn, axis=1, keepdims=True)
    flip = np.array([-1.0, 1.0, -1.0])
    h0 = newp[:, 1].max() - newp[:, 1].min()
    target = 1.78 + (h0 - 1.75) * 0.5
    scale = target / h0
    newp = newp * flip * scale
    newn = newn * flip
    jpos = {j: posed(j)[:3, 3] * flip * scale for j in joints}
    names = [NAMES[nodes[j]["name"]] for j in joints]
    # Os dominant de chaque sommet (zones de la texture, mesures).
    dom = jt[np.arange(len(jt)), wt.argmax(1)]
    return {
        "pos": newp, "nor": newn, "uv": uv, "jt": jt, "wt": wt, "idx": idx, "dom": dom,
        "joints": joints, "names": names, "jpos": [jpos[j] for j in joints],
        "parent": [joints.index(parent[j]) if parent.get(j) in joints else -1 for j in joints],
        "height": float(newp[:, 1].max()), "src_height": float(h0),
    }


def write_glb(c, path):
    joints, names, jpos, par = c["joints"], c["names"], c["jpos"], c["parent"]
    nodes = []
    roots = []
    for k in range(len(joints)):
        t = jpos[k] - (jpos[par[k]] if par[k] >= 0 else 0)
        n = {"name": names[k], "translation": [round(float(x), 6) for x in t]}
        kids = [i for i in range(len(joints)) if par[i] == k]
        if kids:
            n["children"] = kids
        nodes.append(n)
        if par[k] < 0:
            roots.append(k)
    mesh_node = len(nodes)
    nodes.append({"name": "Body", "mesh": 0, "skin": 0})
    nodes.append({"name": "Skeleton", "children": roots + [mesh_node]})
    ibm = []
    for p in jpos:
        m = np.eye(4)
        m[:3, 3] = -p
        ibm.append(m.T.reshape(-1))
    blob = bytearray()
    views, accs = [], []

    def add(arr, ctype, typ, target=None, minmax=False):
        while len(blob) % 4:
            blob.append(0)
        data = np.ascontiguousarray(arr).tobytes()
        v = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(data)}
        if target:
            v["target"] = target
        views.append(v)
        blob.extend(data)
        a = {"bufferView": len(views) - 1, "componentType": ctype, "count": int(arr.shape[0]), "type": typ}
        if minmax:
            a["min"] = [float(x) for x in arr.min(0)]
            a["max"] = [float(x) for x in arr.max(0)]
        accs.append(a)
        return len(accs) - 1

    attrs = {
        "POSITION": add(c["pos"].astype(np.float32), 5126, "VEC3", 34962, True),
        "NORMAL": add(c["nor"].astype(np.float32), 5126, "VEC3", 34962),
        "TEXCOORD_0": add(c["uv"], 5126, "VEC2", 34962),
        "TEXCOORD_1": add(c["pos"][:, :2].astype(np.float32), 5126, "VEC2", 34962),
        "JOINTS_0": add(c["jt"], 5121, "VEC4", 34962),
        "WEIGHTS_0": add(c["wt"].astype(np.float32), 5126, "VEC4", 34962),
    }
    ind = add(c["idx"].astype(np.uint16), 5123, "SCALAR", 34963)
    ibm_acc = add(np.array(ibm, dtype=np.float32), 5126, "MAT4")
    while len(blob) % 4:
        blob.append(0)
    out = {
        "asset": {"version": "2.0", "generator": "Cendres tools/build_characters.py",
                  "copyright": "Scitizia: pessoas, CC0 1.0"},
        "scene": 0, "scenes": [{"nodes": [len(nodes) - 1]}], "nodes": nodes,
        "meshes": [{"name": "Body", "primitives": [{"attributes": attrs, "indices": ind}]}],
        "skins": [{"joints": list(range(len(joints))), "inverseBindMatrices": ibm_acc, "skeleton": roots[0]}],
        "accessors": accs, "bufferViews": views, "buffers": [{"byteLength": len(blob)}],
    }
    jb = json.dumps(out, separators=(",", ":")).encode()
    while len(jb) % 4:
        jb += b" "
    with open(path, "wb") as f:
        f.write(struct.pack("<III", 0x46546C67, 2, 12 + 8 + len(jb) + 8 + len(blob)))
        f.write(struct.pack("<II", len(jb), 0x4E4F534A))
        f.write(jb)
        f.write(struct.pack("<II", len(blob), 0x004E4942))
        f.write(blob)


# --- Zones de la texture -------------------------------------------------------------

def part_of(name):
    return name.rsplit("_", 1)[0] if name.endswith(("_l", "_r")) else name


def raster_parts(c, w, h):
    """Pour chaque texel couvert par le maillage : partie du corps (os dominant), hauteur
    de repos et orientation (composante z de la normale, < 0 = vers l'avant)."""
    part = np.full((h, w), -1, dtype=np.int32)
    ymap = np.zeros((h, w))
    nzmap = np.zeros((h, w))
    uvp = c["uv"] * np.array([w, h])
    for t in c["idx"].reshape(-1, 3):
        p = uvp[t]
        bone = np.bincount(c["dom"][t]).argmax()
        x0, y0 = np.floor(p.min(0)).astype(int)
        x1, y1 = np.ceil(p.max(0)).astype(int)
        x0, y0 = max(x0, 0), max(y0, 0)
        x1, y1 = min(x1, w - 1), min(y1, h - 1)
        if x1 < x0 or y1 < y0:
            continue
        xs, ys = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(y0, y1 + 1) + 0.5)
        a, bb, cc = p
        den = (bb[1] - cc[1]) * (a[0] - cc[0]) + (cc[0] - bb[0]) * (a[1] - cc[1])
        if abs(den) < 1e-9:
            continue
        l0 = ((bb[1] - cc[1]) * (xs - cc[0]) + (cc[0] - bb[0]) * (ys - cc[1])) / den
        l1 = ((cc[1] - a[1]) * (xs - cc[0]) + (a[0] - cc[0]) * (ys - cc[1])) / den
        l2 = 1 - l0 - l1
        inside = (l0 >= -0.02) & (l1 >= -0.02) & (l2 >= -0.02)
        py = c["pos"][t][:, 1]
        nz = c["nor"][t][:, 2]
        part[y0:y1 + 1, x0:x1 + 1][inside] = bone
        ymap[y0:y1 + 1, x0:x1 + 1][inside] = (l0 * py[0] + l1 * py[1] + l2 * py[2])[inside]
        nzmap[y0:y1 + 1, x0:x1 + 1][inside] = (l0 * nz[0] + l1 * nz[1] + l2 * nz[2])[inside]
    return part, ymap, nzmap


def zone_map(c, img):
    h, w = img.shape[:2]
    rgb = img[:, :, :3].astype(float) / 255.0
    lum = rgb @ np.array([0.299, 0.587, 0.114])
    part, ymap, nzmap = raster_parts(c, w, h)
    names = c["names"]
    zone = np.full((h, w), ZONES["upper"], dtype=np.int32)
    for k, nm in enumerate(names):
        zone[part == k] = ZONES[PART_ZONE[part_of(nm)]]
    covered = part >= 0
    head = part == names.index("head")
    hy = c["jpos"][names.index("head")][1]
    front = nzmap < -0.6
    # Hauteurs mesurées sur le pack (au-dessus de l'os de la tête) : barbe jusqu'à +0,10 m,
    # yeux vers +0,14 m, frange au-delà de +0,17 m.
    # Teinte de peau de référence : haut du visage (yeux, nez) ; à défaut, le dos des mains.
    band = head & front & (ymap > hy + 0.10) & (ymap < hy + 0.17)
    ref = rgb[band]
    if len(ref) < 30:
        ref = rgb[np.isin(part, [names.index("hand_l"), names.index("hand_r")])]
    skin = np.median(ref, 0)
    skin_lum = float(skin @ np.array([0.299, 0.587, 0.114]))
    chroma = rgb / np.maximum(lum[..., None], 1e-3)
    skin_chroma = skin / max(skin_lum, 1e-3)
    # Peau : même teinte que la référence (ombrages compris), hors pieds.
    # Écart de luminosité relatif : une peau foncée se distingue ainsi de cheveux bruns.
    is_skin = covered & (np.linalg.norm(chroma - skin_chroma, axis=2) < 0.2) & (np.abs(lum - skin_lum) < 0.3 * skin_lum)
    is_skin |= covered & (np.linalg.norm(rgb - skin, axis=2) < 0.09)
    foot = np.isin(part, [k for k, nm in enumerate(names) if part_of(nm) == "foot"])
    is_skin &= ~foot
    # Taille (bassin et bas du dos) : chemise ou pantalon selon la couleur la plus proche
    # (les triangles de la taille, pondérés sur l'un ou l'autre os, débordent sur l'autre tissu).
    def median_of(parts):
        sel = np.isin(part, [names.index(p) for p in parts]) & ~is_skin
        return np.median(rgb[sel], 0) if sel.sum() > 20 else None
    up_med = median_of(["spine", "chest"])
    low_med = median_of(["hip_l", "hip_r", "knee_l", "knee_r"])
    if up_med is not None and low_med is not None:
        waist = np.isin(part, [names.index("hips"), names.index("spine")]) & ~is_skin
        closer_up = np.linalg.norm(rgb - up_med, axis=2) < np.linalg.norm(rgb - low_med, axis=2)
        zone[waist & closer_up] = ZONES["upper"]
        zone[waist & ~closer_up] = ZONES["lower"]
    zone[is_skin] = ZONES["skin"]
    # Yeux (bande des yeux, face avant) : blanc presque neutre ; pupille/iris = texels sombres
    # collés au blanc sur la même ligne.
    eyes = head & front & (ymap > hy + 0.115) & (ymap < hy + 0.17)
    sat = rgb.max(2) - rgb.min(2)
    white = eyes & (rgb.min(2) > 0.68) & (sat < 0.18)
    zone[white] = ZONES["eye_white"]
    near = np.zeros_like(white)
    for dx in (-3, -2, -1, 1, 2, 3):
        near |= np.roll(white, dx, axis=1)
    pupil = eyes & ~white & near & (lum < skin_lum * 0.7)
    zone[pupil] = ZONES["pupil"]
    # Bouche : texels plus rouges que la peau, sous le nez.
    redder = rgb[..., 0] / np.maximum(rgb[..., 1], 1e-3) > skin[0] / max(skin[1], 1e-3) + 0.12
    mouth = head & front & (ymap > hy + 0.02) & (ymap < hy + 0.10) & redder & ~white & (lum > skin_lum * 0.5)
    zone[mouth] = ZONES["mouth"]
    zone[~covered] = ZONES["upper"]
    return zone, skin, covered


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    cache = sys.argv[1]
    os.makedirs(os.path.join(cache, "modelos"), exist_ok=True)
    os.makedirs(os.path.join(cache, "texturas"), exist_ok=True)
    os.makedirs(OUT, exist_ok=True)
    meta = {}
    for bid, (sex, tags) in BODIES.items():
        for sub, ext in (("modelos", ".glb"), ("texturas", ".png")):
            p = os.path.join(cache, sub, bid + ext)
            if not os.path.exists(p):
                print("téléchargement", sub + "/" + bid + ext)
                urllib.request.urlretrieve(REPO + sub + "/" + bid + ext, p)
        js, b = load_glb(os.path.join(cache, "modelos", bid + ".glb"))
        c = convert(js, b)
        write_glb(c, os.path.join(OUT, bid + ".glb"))
        img = np.array(Image.open(os.path.join(cache, "texturas", bid + ".png")).convert("RGBA"))
        zone, skin, covered = zone_map(c, img)
        img[:, :, 3] = (zone * 32 + 16).astype(np.uint8)
        Image.fromarray(img, "RGBA").save(os.path.join(OUT, bid + ".png"), optimize=True)
        # Mesures pour les accessoires (casque, gilet, sac) et la teinture des vêtements.
        names, pos, dom = c["names"], c["pos"], c["dom"]
        hv = pos[dom == names.index("head")]
        top = float(pos[:, 1].max())
        band = hv[hv[:, 1] > top - 0.2]
        torso_ids = [names.index(n) for n in ("spine", "chest")]
        tv = pos[np.isin(dom, torso_ids)]
        jp = {n: c["jpos"][k] for k, n in enumerate(names)}
        chest_band = tv[(tv[:, 1] > jp["chest"][1] + 0.05) & (tv[:, 1] < jp["neck"][1] - 0.05)]
        rgb = img[:, :, :3].astype(float) / 255.0
        lum = rgb @ np.array([0.299, 0.587, 0.114])
        lums = {}
        for zn in ("upper", "lower", "shoes", "hair"):
            sel = covered & (zone == ZONES[zn])
            lums[zn] = round(float(np.median(lum[sel])) if sel.sum() > 20 else 0.4, 3)
        meta[bid] = {
            "sex": sex, "tags": tags, "height": round(c["height"], 3),
            "head": {"top": round(top, 3), "y": round(float(jp["head"][1]), 3),
                     "cz": round(float((band[:, 2].max() + band[:, 2].min()) / 2), 3),
                     "hw": round(float(np.abs(band[:, 0]).max()), 3),
                     "hd": round(float((band[:, 2].max() - band[:, 2].min()) / 2), 3)},
            "torso": {"hips": round(float(jp["hips"][1]), 3), "neck": round(float(jp["neck"][1]), 3),
                      "hw": round(float(np.abs(chest_band[:, 0]).max()), 3),
                      "cz": round(float((chest_band[:, 2].max() + chest_band[:, 2].min()) / 2), 3),
                      "hd": round(float((chest_band[:, 2].max() - chest_band[:, 2].min()) / 2), 3)},
            "skin": "%02x%02x%02x" % tuple(int(round(x * 255)) for x in skin),
            "lum": lums,
        }
        print("%-12s %.2f m (source %.2f m), %d triangles" % (bid, c["height"], c["src_height"], len(c["idx"]) // 3))
    with open(DATA, "w") as f:
        json.dump(meta, f, indent=1, ensure_ascii=False)
        f.write("\n")


if __name__ == "__main__":
    main()
