#!/usr/bin/env python3
"""Rapport d'équilibrage : ce que rapporte une expédition dans chaque zone.

Lit data/*.json et calcule, par zone, l'espérance de butin d'une visite
(conteneurs fouillés, lieux à découvrir, cache secrète, largages, ennemis
tués, ressources de cueillette) exprimée en
points de faim, de soif et de soin, en munitions et en valeur, face au
danger (points de vie et dégâts cumulés des ennemis) et à ce que coûte la
visite (faim et soif consommées).

Usage : python3 tools/balance_report.py [minutes_de_visite]
"""
import json
import os
import sys

ROOT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "data")
VISIT_MIN = float(sys.argv[1]) if len(sys.argv) > 1 else 12.0
KILL_SHARE = 0.6        # part des ennemis de jour tués pendant une visite
POI_PLACED = 0.9        # part des lieux tirés qui trouvent leur place (mesuré : 85 à 100 %)
STASH_SHARE = 0.4       # part des visites où la cache est trouvée (au hasard ou grâce à un carnet)
# Contenu des lieux (voir src/world/poi_builder.gd) : [table, nombre moyen].
POI_LOOT = {
    "camp": [["camp_poi", 1.0], ["luggage", 0.45]],
    "wreck": [["car_trunk", 1.0], ["luggage", 1.6]],
    "heli_crash": [["heli_crate", 2.0]],
}
HUNGER_PER_MIN = 100.0 / 40.0
THIRST_PER_MIN = 100.0 / 28.0


def load(name):
    with open(os.path.join(ROOT, name + ".json"), encoding="utf-8") as f:
        return json.load(f)


ITEMS = {i["id"]: i for i in load("items")}
TABLES = load("loot_tables")
ENEMIES = load("enemies")
RESOURCES = load("resources")
ZONES = load("zones")
ZONES = ZONES if isinstance(ZONES, list) else list(ZONES.values())


def mean(v):
    if isinstance(v, list):
        return (float(v[0]) + float(v[-1])) / 2.0
    return float(v)


def table_expectation(table_id):
    """Objets attendus pour une fouille : {id: nombre moyen}."""
    t = TABLES.get(table_id, {})
    out = {}
    entries = t.get("entries", [])
    total = sum(float(e.get("weight", 1)) for e in entries)
    rolls = mean(t.get("rolls", [1, 1]))
    for e in entries:
        if e["id"] == "nothing" or total <= 0:
            continue
        p = float(e.get("weight", 1)) / total
        out[e["id"]] = out.get(e["id"], 0.0) + rolls * p * mean(e.get("count", 1))
    for e in t.get("always", []):
        out[e["id"]] = out.get(e["id"], 0.0) + mean(e.get("count", 1))
    return out


def add(acc, items, factor=1.0):
    for k, v in items.items():
        acc[k] = acc.get(k, 0.0) + v * factor


def summarize(items):
    s = {"faim": 0.0, "soif": 0.0, "soin": 0.0, "munitions": 0.0, "valeur": 0.0, "rares": 0.0}
    for k, n in items.items():
        d = ITEMS.get(k, {})
        use = d.get("use", {})
        s["faim"] += n * float(use.get("hunger", 0))
        s["soif"] += n * float(use.get("thirst", 0))
        s["soin"] += n * float(use.get("health", 0))
        if d.get("category") == "ammo":
            s["munitions"] += n
        s["valeur"] += n * float(d.get("value", 0))
        if float(d.get("value", 0)) >= 40:
            s["rares"] += n
    return s


def zone_report(z):
    loot = {}
    for c in z.get("containers", []):
        add(loot, table_expectation(c["table"]), float(c.get("count", 1)))
    threat_hp = 0.0
    threat_dmg = 0.0
    n_enemies = 0
    for e in z.get("enemies", []):
        ed = ENEMIES.get(e["id"], {})
        n = float(e.get("count", 1))
        n_enemies += n
        threat_hp += n * float(ed.get("hp", 0)) / max(1.0 - float(ed.get("armor", 0)), 0.1)
        threat_dmg += n * float(ed.get("damage", 0))
        add(loot, table_expectation(ed.get("loot", "")), n * KILL_SHARE)
    for poi in z.get("poi", []):
        for table, n in POI_LOOT.get(poi["id"], []):
            add(loot, table_expectation(table), float(poi["chance"]) * POI_PLACED * n)
    if z.get("stash"):
        add(loot, table_expectation(z["stash"]), STASH_SHARE)
    # Largages : chance par heure de jeu, une heure de jeu par minute réelle.
    drops = float(z.get("events", {}).get("airdrop", 0.0)) * VISIT_MIN
    add(loot, table_expectation("airdrop"), drops)
    gather = {}
    for r in z.get("resources", []) + z.get("rare", []):
        rd = RESOURCES.get(r["id"], {})
        if rd.get("tool", "") != "":
            continue
        for y in rd.get("yield", []):
            gather[y["id"]] = gather.get(y["id"], 0.0) + float(r.get("count", 1)) * mean(y.get("count", 1))
    food_gather = {k: v for k, v in gather.items() if ITEMS.get(k, {}).get("category") in ("food", "drink")}
    s = summarize(loot)
    g = summarize(food_gather)
    return {
        "zone": z["id"], "niveau": z.get("level", 1), "ennemis": n_enemies,
        "pv_ennemis": threat_hp, "degats": threat_dmg,
        "faim": s["faim"] + g["faim"], "soif": s["soif"] + g["soif"], "soin": s["soin"],
        "munitions": s["munitions"], "valeur": s["valeur"], "rares": s["rares"], "largages": drops,
        "conteneurs": sum(int(c.get("count", 1)) for c in z.get("containers", [])),
        "ressources": sum(int(r.get("count", 1)) for r in z.get("resources", [])),
    }


def main():
    need_h = VISIT_MIN * HUNGER_PER_MIN
    need_t = VISIT_MIN * THIRST_PER_MIN
    print("Visite de %.0f min : %.0f points de faim et %.0f de soif consommés.\n" % (VISIT_MIN, need_h, need_t))
    cols = ["zone", "niveau", "conteneurs", "ressources", "ennemis", "pv_ennemis", "faim", "soif", "soin", "munitions", "rares", "largages", "valeur"]
    print(" ".join("%-10s" % c[:10] for c in cols) + " valeur/danger")
    for z in ZONES:
        r = zone_report(z)
        ratio = r["valeur"] / max(r["pv_ennemis"], 1.0) * 100.0
        print(" ".join(("%-10s" % r[c]) if isinstance(r[c], str) else ("%-10.0f" % r[c]) for c in cols) + " %.1f" % ratio)
    print("\nTables : objets attendus et valeur moyenne d'une fouille")
    for t in TABLES:
        e = table_expectation(t)
        s = summarize(e)
        print("  %-18s %4.1f objets  valeur %5.1f  faim %5.1f  soif %5.1f  soin %5.1f  rares %.2f" % (
            t, sum(e.values()), s["valeur"], s["faim"], s["soif"], s["soin"], s["rares"]))


if __name__ == "__main__":
    main()
