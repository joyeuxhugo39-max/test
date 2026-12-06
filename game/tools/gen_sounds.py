#!/usr/bin/env python3
"""Synthèse procédurale de tous les sons du jeu (effets, voix, ambiances, musique).

Aucun échantillon externe : chaque son est fabriqué à partir de bruit filtré,
d'oscillateurs, d'enveloppes, de synthèse de formants (voix) et d'une
réverbération par convolution. Résultat : WAV mono 16 bits dans assets/sounds/.

Usage (depuis le dossier game/) :  python3 tools/gen_sounds.py
"""
import os
import wave

import numpy as np

SR = 22050
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "sounds")
rng = np.random.default_rng(1234)


# --- Outils de base ------------------------------------------------------------------

def secs(t):
    return int(t * SR)


def tvec(t):
    return np.arange(secs(t)) / SR


def noise(t):
    return rng.uniform(-1.0, 1.0, secs(t))


def brown(t):
    x = np.cumsum(rng.uniform(-1, 1, secs(t)))
    x -= np.linspace(x[0], x[-1], len(x))  # pas de dérive : boucle propre
    return x / (np.max(np.abs(x)) + 1e-9)


def norm(x):
    return x / (np.max(np.abs(x)) + 1e-9)


def lfo(t, speed):
    """Modulation lente aléatoire normalisée dans [-1, 1]."""
    return norm(band(rng.uniform(-1, 1, secs(t)), hi=speed, order=1))


def spectral(x, response):
    """Filtre dans le domaine fréquentiel ; response(f) -> gain."""
    n = len(x)
    spec = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    return np.fft.irfft(spec * response(f), n)


def band(x, lo=None, hi=None, order=2):
    def resp(f):
        g = np.ones_like(f)
        if hi:
            g /= np.sqrt(1.0 + (f / hi) ** (2 * order))
        if lo:
            r = (f / lo) ** order
            g *= r / np.sqrt(1.0 + r * r)
        return g
    return spectral(x, resp)


def formants(x, peaks):
    """peaks : [(fréquence, largeur, gain)] -> filtre en résonances (voix)."""
    def resp(f):
        g = np.zeros_like(f)
        for fr, bw, a in peaks:
            g += a * np.exp(-((f - fr) / bw) ** 2)
        return g + 0.02
    return spectral(x, resp)


def env(n, attack=0.005, decay=0.2, hold=0.0, curve=1.0):
    """Enveloppe attaque linéaire / maintien / décroissance exponentielle."""
    t = np.arange(n) / SR
    e = np.ones(n)
    a = max(attack, 1e-4)
    e[t < a] = t[t < a] / a
    rel = t > a + hold
    e[rel] = np.exp(-(t[rel] - a - hold) / max(decay, 1e-4) * curve)
    return e


def ad(n, attack, release):
    """Enveloppe montée puis descente linéaires (bouffées, souffles)."""
    t = np.arange(n) / SR
    total = n / SR
    e = np.minimum(t / max(attack, 1e-4), 1.0)
    e *= np.clip((total - t) / max(release, 1e-4), 0.0, 1.0)
    return e


def osc(freq, t, shape="sine", jitter=0.0):
    """Oscillateur ; freq scalaire ou tableau (glissando)."""
    n = secs(t)
    f = np.full(n, float(freq)) if np.isscalar(freq) else np.asarray(freq, dtype=float)[:n]
    if jitter > 0:
        f = f * (1.0 + jitter * norm(band(rng.uniform(-1, 1, n), hi=30)))
    ph = np.cumsum(f) / SR
    if shape == "sine":
        return np.sin(2 * np.pi * ph)
    if shape == "saw":
        return 2.0 * (ph % 1.0) - 1.0
    if shape == "square":
        return np.sign(np.sin(2 * np.pi * ph))
    if shape == "pulse":  # train d'impulsions glottiques (voix)
        p = ph % 1.0
        return np.where(p < 0.35, np.sin(np.pi * p / 0.35), 0.0) * 2.0 - 0.6
    raise ValueError(shape)


def glide(f0, f1, t, curve=1.0):
    k = np.linspace(0, 1, secs(t)) ** curve
    return f0 + (f1 - f0) * k


def bell(freq, t, decay, partials=((1, 1), (2.76, 0.5), (5.4, 0.25), (8.9, 0.12))):
    out = np.zeros(secs(t))
    for ratio, amp in partials:
        out += amp * osc(freq * ratio, t) * env(secs(t), 0.001, decay / ratio ** 0.5)
    return out


def reverb(x, t60=1.2, mix=0.25, tone=4000):
    n_ir = secs(t60)
    ir = rng.uniform(-1, 1, n_ir) * np.exp(-6.9 * np.arange(n_ir) / n_ir)
    ir = band(ir, hi=tone)
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    n = len(x) + n_ir
    wet = np.fft.irfft(np.fft.rfft(x, n) * np.fft.rfft(ir, n), n)
    out = np.concatenate([x, np.zeros(n_ir)]) * (1 - mix) + wet * mix
    return out


def pad(x, t):
    """Allonge (silence) ou tronque un son à la durée t."""
    n = secs(t)
    return np.concatenate([x, np.zeros(max(0, n - len(x)))])[:n]


def place(dst, src, at, gain=1.0):
    i = secs(at)
    end = min(len(dst), i + len(src))
    if end > i:
        dst[i:end] += src[: end - i] * gain
    return dst


def fade(x, fin=0.004, fout=0.02):
    x = x.copy()
    a, b = secs(fin), secs(fout)
    if a > 0:
        x[:a] *= np.linspace(0, 1, a)
    if b > 0:
        x[-b:] *= np.linspace(1, 0, b)
    return x


def loopable(x, cross=1.5):
    """Fond enchaîné : la fin se mélange au début pour une boucle sans couture."""
    c = secs(cross)
    head, body = x[:c], x[c:]
    w = np.linspace(0, 1, c)
    body = body.copy()
    body[-c:] = body[-c:] * (1 - w) + head * w
    return body


# Sons ajoutés en phase 7 : attaque plus nette et queue silencieuse coupée (poids du jeu web).
# Les sons plus anciens gardent l'ancien traitement pour rester identiques.
CRISP = False


def save(name, x, peak=0.9, is_loop=False):
    x = np.asarray(x, dtype=float)
    x = x - np.mean(x) if is_loop else x
    m = np.max(np.abs(x)) + 1e-9
    x = x / m * peak
    if not is_loop:
        if CRISP:
            loud = np.nonzero(np.abs(x) > peak * 0.004)[0]
            if len(loud):
                x = x[: min(len(x), loud[-1] + secs(0.03))]
            x = fade(x, 0.0008, 0.03)
        else:
            x = fade(x)
    data = (np.clip(x, -1, 1) * 32767).astype("<i2").tobytes()
    path = os.path.join(OUT, name + ".wav")
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data)
    return path


# --- Briques sonores ------------------------------------------------------------------------

def thump(freq=90, t=0.18, decay=0.06):
    f = glide(freq * 1.8, freq, t, 0.3)
    return osc(f, t) * env(secs(t), 0.001, decay)


def click(t=0.03, lo=1500, hi=7000, decay=0.006):
    return band(noise(t), lo, hi) * env(secs(t), 0.0005, decay)


def whoosh(t=0.25, lo=300, hi=2500, peak_at=0.45):
    n = noise(t)
    x = band(n, lo, hi)
    e = ad(secs(t), t * peak_at, t * (1 - peak_at))
    return x * e ** 1.5


def rustle(t=0.5, lo=1500, hi=7000, density=40):
    x = band(noise(t), lo, hi)
    flutter = np.clip(0.35 + norm(band(rng.uniform(-1, 1, secs(t)), hi=density)), 0.0, None) ** 2
    return x * flutter * ad(secs(t), 0.03, t * 0.4)


def metal_hit(freq=900, t=0.6, decay=0.25):
    partials = ((1, 1), (1.47, 0.7), (2.09, 0.5), (2.56, 0.35), (3.72, 0.2))
    return bell(freq, t, decay, partials) + pad(click(0.02, 2000, 9000), t) * 0.6


def wood_knock(freq=380, t=0.2, decay=0.04):
    body = osc(freq, t) * env(secs(t), 0.0005, decay) + 0.5 * osc(freq * 2.3, t) * env(secs(t), 0.0005, decay * 0.6)
    return body + band(noise(t), 800, 5000) * env(secs(t), 0.0005, 0.01) * 0.8


def stone_clack(t=0.15):
    return band(noise(t), 1200, 8000) * env(secs(t), 0.0003, 0.012) + 0.3 * osc(1700, t) * env(secs(t), 0.0003, 0.02)


def voice(f0, t, vowel, rough=0.0, vib=0.0, breath=0.15, attack=0.04, release=0.2):
    """Synthèse de voix par formants (râles, grognements, cris)."""
    n = secs(t)
    f = np.full(n, float(f0)) if np.isscalar(f0) else np.asarray(f0, dtype=float)[:n]
    if vib:
        f = f * (1 + vib * np.sin(2 * np.pi * 5.5 * np.arange(n) / SR))
    src = osc(f, t, "pulse", jitter=rough)
    if rough:
        src *= 1 + np.clip(rough * 4, 0, 0.9) * norm(band(rng.uniform(-1, 1, n), hi=60))
    src += breath * noise(t)
    vowels = {
        "a": [(750, 110, 1), (1200, 130, 0.6), (2600, 220, 0.25)],
        "o": [(480, 90, 1), (850, 120, 0.55), (2500, 220, 0.15)],
        "u": [(330, 80, 1), (750, 110, 0.4), (2300, 200, 0.12)],
        "e": [(450, 90, 1), (1900, 160, 0.5), (2600, 220, 0.3)],
        "er": [(550, 120, 1), (1400, 160, 0.5), (1800, 220, 0.4)],
        "growl": [(280, 120, 1), (650, 150, 0.6), (1500, 300, 0.3)],
    }
    x = formants(src, vowels[vowel])
    return x * ad(n, attack, release)


# --- Interface --------------------------------------------------------------------------------

def gen_ui():
    save("ui_click", click(0.04, 1800, 6000, 0.006) + 0.4 * osc(1900, 0.04) * env(secs(0.04), 0.0005, 0.012), 0.6)
    save("click", click(0.03, 2500, 8000, 0.004), 0.5)
    save("ui_hover", osc(1300, 0.03) * env(secs(0.03), 0.001, 0.008) + click(0.03, 3000, 8000, 0.003) * 0.3, 0.25)
    save("ui_open", whoosh(0.2, 300, 2200, 0.7) + 0.5 * thump(110, 0.2, 0.05), 0.5)
    save("ui_close", whoosh(0.18, 250, 1800, 0.25) + 0.4 * thump(90, 0.18, 0.04), 0.45)
    save("ui_pick", rustle(0.12, 900, 5000, 120) + click(0.12, 1000, 4000, 0.01) * 0.6, 0.5)
    save("ui_drop", thump(120, 0.15, 0.04) + rustle(0.15, 800, 4000, 100) * 0.6, 0.55)
    x = np.zeros(secs(0.25))
    for i in range(2):
        place(x, band(osc(170, 0.08, "square"), hi=1800) * env(secs(0.08), 0.002, 0.05), i * 0.11)
    save("ui_error", x, 0.45)
    save("hitmarker", osc(2600, 0.05) * env(secs(0.05), 0.0005, 0.012) + click(0.05, 3000, 9000, 0.004), 0.5)
    x = np.zeros(secs(1.8))
    for i, f in enumerate([220, 277.2, 329.6, 440, 554.4]):
        place(x, bell(f * 2, 1.4, 0.7), i * 0.09, 0.8)
    place(x, band(noise(1.6), 4000, 10000) * env(secs(1.6), 0.3, 0.5) * 0.15, 0.2)
    save("level_up", reverb(x, 1.5, 0.3)[: secs(2.4)], 0.7)
    x = np.zeros(secs(0.5))
    place(x, metal_hit(1400, 0.3, 0.08), 0.0, 0.6)
    place(x, metal_hit(1100, 0.3, 0.07), 0.16, 0.5)
    save("craft_start", x, 0.5)
    x = np.zeros(secs(1.0))
    place(x, wood_knock(260, 0.2, 0.05), 0.0)
    place(x, bell(880, 0.9, 0.35), 0.06, 0.7)
    place(x, bell(1318.5, 0.8, 0.3), 0.14, 0.5)
    save("craft_done", reverb(x, 0.8, 0.2)[: secs(1.3)], 0.6)


# --- Joueur et objets ---------------------------------------------------------------------------

def gen_player():
    for i in range(1, 5):
        t = 0.16
        x = thump(70 + i * 8, t, 0.03) * 0.7 + band(noise(t), 700, 3500) * env(secs(t), 0.001, 0.025) * (0.6 + 0.1 * i)
        save("step_%d" % i, x, 0.35)
    for i in range(1, 4):
        save("swing_%d" % i, whoosh(0.24 + 0.03 * i, 350 + 80 * i, 2600), 0.55)
    save("dodge", whoosh(0.3, 200, 1500, 0.3) + rustle(0.3, 1000, 5000, 60) * 0.5 + thump(80, 0.3, 0.05) * 0.4, 0.55)
    for i in range(1, 4):
        f0 = 150 + 20 * i
        g = voice(glide(f0 * 1.1, f0 * 0.85, 0.32), 0.32, "er" if i != 2 else "a", rough=0.02, breath=0.25, attack=0.015, release=0.2)
        save("player_hurt_%d" % i, g + thump(80, 0.32, 0.05) * 0.5, 0.75)
    x = voice(glide(170, 85, 1.4, 0.7), 1.4, "o", rough=0.04, breath=0.3, attack=0.05, release=0.8)
    x = place(pad(x, 2.0), thump(60, 0.4, 0.12), 1.2, 0.8)
    save("player_death", reverb(x, 1.2, 0.25), 0.8)
    x = np.zeros(secs(0.3))
    place(x, click(0.05, 1500, 6000, 0.008), 0.0)
    place(x, metal_hit(2200, 0.15, 0.03), 0.08, 0.4)
    save("equip", x, 0.5)
    x = np.zeros(secs(0.9))
    for k in range(5):
        place(x, band(noise(0.08), 900, 4500) * env(secs(0.08), 0.002, 0.02) * rng.uniform(0.5, 1.0), 0.05 + k * 0.16 + rng.uniform(0, 0.04))
    save("eat", x, 0.55)
    x = np.zeros(secs(1.0))
    for k in range(3):
        g = osc(glide(180, 420, 0.12, 0.5), 0.12) * env(secs(0.12), 0.005, 0.04)
        place(x, g + band(noise(0.12), 300, 1500) * env(secs(0.12), 0.002, 0.03) * 0.4, 0.1 + k * 0.28)
    save("drink", x, 0.55)
    x = band(noise(0.7), 1800, 7000)
    crackle = (rng.uniform(0, 1, secs(0.7)) > 0.82).astype(float)
    x = x * band(crackle, hi=400) * ad(secs(0.7), 0.05, 0.2)
    save("bandage", x + rustle(0.7, 1000, 5000) * 0.4, 0.5)
    x = np.zeros(secs(0.9))
    place(x, metal_hit(1800, 0.12, 0.02), 0.0, 0.7)
    place(x, metal_hit(1300, 0.15, 0.03) + thump(200, 0.15, 0.02) * 0.5, 0.38, 0.9)
    place(x, metal_hit(2200, 0.15, 0.025) + pad(click(0.1, 2000, 8000, 0.01), 0.15), 0.64, 0.8)
    save("reload", x, 0.55)
    save("dry_fire", metal_hit(2600, 0.1, 0.015), 0.4)
    x = np.zeros(secs(0.6))
    place(x, band(noise(0.08), 1000, 9000) * env(secs(0.08), 0.0003, 0.015), 0)
    for k in range(4):
        place(x, stone_clack(0.08) * 0.3, 0.12 + k * 0.08 + rng.uniform(0, 0.04))
    save("item_break", x, 0.6)


def gunshot(body_f, t, tail, crack_hi=12000):
    crack = band(noise(0.02), 800, crack_hi) * env(secs(0.02), 0.0002, 0.004)
    body = osc(glide(body_f * 2, body_f, 0.2, 0.25), 0.2) * env(secs(0.2), 0.0005, 0.04)
    boom = band(noise(t), 60, 1800) * env(secs(t), 0.0005, tail * 0.25)
    x = pad(crack, t) * 1.0 + pad(body, t) * 0.8 + boom * 0.9
    return reverb(x, tail, 0.35, 3000)


def gen_weapons():
    save("gunshot_pistol", gunshot(150, 0.6, 0.9), 0.95)
    save("gunshot_rifle", gunshot(100, 0.9, 1.5, 9000), 0.95)
    t = 2.4
    boom = band(brown(t), hi=320) * env(secs(t), 0.002, 0.45)
    crack = band(noise(0.05), 300, 6000) * env(secs(0.05), 0.0002, 0.01)
    x = boom * 1.0 + pad(crack, t) * 0.6
    for k in range(10):
        place(x, stone_clack(0.1) * rng.uniform(0.05, 0.2), 0.3 + rng.uniform(0, 1.2))
    place(x, band(noise(1.5), 200, 1500) * env(secs(1.5), 0.05, 0.4) * 0.3, 0.05)
    save("explosion", reverb(x, 1.8, 0.3, 1500), 0.95)


# --- Monde ------------------------------------------------------------------------------------------

def gen_world():
    for i in range(1, 4):
        x = wood_knock(330 + 40 * i, 0.3, 0.05) + band(noise(0.3), 300, 2500) * env(secs(0.3), 0.001, 0.06) * 0.6
        save("chop_wood_%d" % i, x, 0.7)
    for i in range(1, 4):
        x = metal_hit(2100 + 250 * i, 0.4, 0.1) * 0.6 + band(noise(0.4), 1500, 9000) * env(secs(0.4), 0.0003, 0.03)
        save("mine_rock_%d" % i, x, 0.7)
    t = 2.6
    creak = band(osc(glide(320, 140, 0.9), 0.9, "saw", jitter=0.08), 300, 2200) * ad(secs(0.9), 0.1, 0.2)
    crash = band(brown(1.6), hi=600) * env(secs(1.6), 0.005, 0.35) + rustle(1.6, 1200, 7000, 30) * 0.7
    x = np.zeros(secs(t))
    place(x, creak, 0.0, 0.5)
    place(x, crash, 0.85, 1.0)
    save("tree_fall", reverb(x, 1.0, 0.2), 0.85)
    for i in range(1, 3):
        save("gather_leaves_%d" % i, rustle(0.5 + 0.1 * i, 1500, 7000, 35), 0.5)
    x = np.zeros(secs(0.35))
    place(x, stone_clack(), 0.0)
    place(x, stone_clack() * 0.7, 0.12)
    save("pickup_stone", x, 0.55)
    x = wood_knock(240, 0.3, 0.06) + rustle(0.3, 1000, 5000, 80) * 0.4
    save("pickup_wood", x, 0.6)
    x = np.zeros(secs(0.9))
    for k in range(5):
        place(x, metal_hit(rng.uniform(700, 1800), 0.5, rng.uniform(0.08, 0.2)) * rng.uniform(0.4, 1.0), k * 0.09 + rng.uniform(0, 0.05))
    save("scrap_metal", x, 0.6)
    x = rustle(1.3, 800, 5000, 25)
    for k in range(4):
        place(x, wood_knock(rng.uniform(200, 400), 0.15, 0.03) * 0.4, rng.uniform(0.1, 1.1))
    save("search", x, 0.55)
    x = band(noise(1.1), 400, 3000) * 0.15 * ad(secs(1.1), 0.1, 0.3)
    for k in range(26):
        f = rng.uniform(300, 900)
        place(x, osc(glide(f, f * 1.6, 0.04), 0.04) * env(secs(0.04), 0.002, 0.012) * rng.uniform(0.2, 0.6), rng.uniform(0, 1.0))
    save("water_fill", x, 0.5)
    creak = band(osc(glide(110, 150, 0.55), 0.55, "saw", jitter=0.15), 500, 2400) * ad(secs(0.55), 0.05, 0.15)
    x = place(pad(creak * 0.6, 0.8), click(0.05, 1500, 6000, 0.01), 0.6)
    save("door_open", x, 0.55)
    x = wood_knock(150, 0.4, 0.07) + pad(click(0.06, 1500, 6000, 0.01), 0.4) * 0.4
    save("door_close", x, 0.6)
    creak = band(osc(glide(140, 190, 0.35), 0.35, "saw", jitter=0.12), 600, 2600) * ad(secs(0.35), 0.03, 0.1)
    x = place(pad(creak * 0.5, 0.6), wood_knock(200, 0.2, 0.05), 0.33)
    save("chest_open", x, 0.55)
    x = np.zeros(secs(0.8))
    place(x, wood_knock(300, 0.2, 0.04) + thump(120, 0.2, 0.04), 0.0)
    place(x, wood_knock(320, 0.2, 0.04) + thump(120, 0.2, 0.04), 0.22)
    place(x, thump(80, 0.3, 0.08) + band(noise(0.3), 200, 1500) * env(secs(0.3), 0.001, 0.06) * 0.5, 0.45)
    save("build_place", x, 0.65)
    save("struct_hit_0", wood_knock(220, 0.35, 0.06) + band(noise(0.35), 400, 3000) * env(secs(0.35), 0.0005, 0.04) * 0.8, 0.7)
    save("struct_hit_1", thump(90, 0.35, 0.05) + band(noise(0.35), 800, 6000) * env(secs(0.35), 0.0003, 0.02) * 0.7, 0.7)
    save("struct_hit_2", metal_hit(520, 0.8, 0.3) + thump(100, 0.8, 0.04) * 0.6, 0.7)
    x = band(brown(1.6), hi=900) * env(secs(1.6), 0.003, 0.3)
    for k in range(12):
        place(x, (wood_knock(rng.uniform(180, 420), 0.2, 0.03) if k % 2 else stone_clack(0.12)) * rng.uniform(0.2, 0.5), rng.uniform(0.05, 1.1))
    save("struct_break", reverb(x, 0.9, 0.2), 0.8)


# --- Ennemis ---------------------------------------------------------------------------------------------

def gen_enemies():
    for prefix, pitch, length in (("zombie", 1.0, 1.0), ("brute", 0.62, 1.35)):
        for i in range(1, 4):
            f0 = (85 + 10 * i) * pitch
            t = (1.1 + 0.25 * i) * length
            wob = f0 * (1 + 0.12 * np.sin(2 * np.pi * rng.uniform(0.8, 1.6) * tvec(t)))
            save("%s_idle_%d" % (prefix, i), voice(wob, t, ["o", "u", "a"][i - 1], rough=0.06, breath=0.35, attack=0.25, release=0.5), 0.65)
        save(prefix + "_alert", voice(glide(110 * pitch, 190 * pitch, 0.7 * length, 0.6), 0.7 * length, "a", rough=0.08, breath=0.45, attack=0.05, release=0.3), 0.8)
        save(prefix + "_attack", voice(glide(150 * pitch, 120 * pitch, 0.4 * length), 0.4 * length, "growl", rough=0.1, breath=0.6, attack=0.02, release=0.2), 0.75)
        for i in range(1, 3):
            save("%s_hurt_%d" % (prefix, i), voice(glide((140 + 20 * i) * pitch, 100 * pitch, 0.3), 0.3, "er", rough=0.08, breath=0.4, attack=0.01, release=0.15), 0.7)
        x = voice(glide(120 * pitch, 55 * pitch, 1.3 * length, 0.8), 1.3 * length, "o", rough=0.12, breath=0.5, attack=0.03, release=0.7)
        gurgle = band(noise(1.3 * length), 200, 900) * (lfo(1.3 * length, 18) > 0.3) * 0.4
        save(prefix + "_death", x + gurgle, 0.75)
    for name in ("zombie_hit", "human_hit", "wolf_hit", "brute_hit"):
        x = thump(85, 0.25, 0.05) + band(noise(0.25), 300, 2500) * env(secs(0.25), 0.001, 0.04) * 0.7
        save(name, x, 0.7)
    # Loup
    for i in range(1, 3):
        t = 1.2
        g = band(noise(t), 60, 450) * (1 + 0.8 * np.sin(2 * np.pi * (28 + 4 * i) * tvec(t))) * ad(secs(t), 0.15, 0.3)
        save("wolf_idle_%d" % i, g + voice(70 + 8 * i, t, "growl", rough=0.2, breath=0.6, attack=0.15, release=0.3) * 0.6, 0.6)
    x = np.zeros(secs(0.6))
    for k in range(2):
        place(x, voice(glide(520, 380, 0.13), 0.13, "a", rough=0.1, breath=0.4, attack=0.005, release=0.08), k * 0.22)
    save("wolf_alert", x, 0.75)
    save("wolf_attack", voice(glide(240, 300, 0.45), 0.45, "growl", rough=0.25, breath=0.8, attack=0.02, release=0.15), 0.75)
    for i in range(1, 3):
        save("wolf_hurt_%d" % i, voice(glide(900 - 60 * i, 560, 0.28), 0.28, "e", rough=0.03, breath=0.2, attack=0.005, release=0.15), 0.7)
    save("wolf_death", voice(glide(700, 300, 1.0, 0.6), 1.0, "u", rough=0.05, breath=0.3, attack=0.01, release=0.6), 0.7)
    t = 3.0
    f = np.interp(tvec(t), [0, 0.5, 1.8, 3.0], [380, 560, 600, 430])
    howl = voice(f, t, "u", vib=0.015, breath=0.12, attack=0.4, release=1.0) + 0.3 * osc(f * 2, t) * ad(secs(t), 0.4, 1.0)
    save("wolf_howl", reverb(howl, 2.2, 0.4, 2500), 0.8)
    # Pillards
    save("human_alert", voice(glide(150, 190, 0.45), 0.45, "e", rough=0.02, breath=0.15, attack=0.02, release=0.15), 0.8)
    save("human_attack", voice(glide(140, 115, 0.3), 0.3, "a", rough=0.04, breath=0.4, attack=0.01, release=0.12), 0.7)
    for i in range(1, 3):
        save("human_hurt_%d" % i, voice(glide(160 + 15 * i, 120, 0.3), 0.3, "er", rough=0.03, breath=0.25, attack=0.01, release=0.15), 0.7)
    save("human_death", voice(glide(150, 80, 1.2, 0.7), 1.2, "o", rough=0.05, breath=0.3, attack=0.03, release=0.7), 0.75)
    # Hurleur
    t = 1.8
    f = np.interp(tvec(t), [0, 0.2, 1.3, 1.8], [500, 820, 760, 520])
    x = voice(f, t, "a", rough=0.12, vib=0.04, breath=0.5, attack=0.05, release=0.4)
    x = np.tanh(x / (np.max(np.abs(x)) + 1e-9) * 3.0)
    save("screamer_scream", reverb(x, 1.6, 0.35, 3500), 0.9)


# --- Ambiances et musique ------------------------------------------------------------------------------------------

def wind(t, lo=80, hi=700, speed=0.08):
    x = band(brown(t) * 0.6 + noise(t) * 0.4, lo, hi)
    return x * np.clip(0.6 + 0.45 * lfo(t, speed), 0.15, 1.6)


def gen_ambience():
    t = 26.0
    x = wind(t, 60, 600) * 0.6 + rustle(t, 2000, 7000, 3) * 0.25
    for k in range(7):
        # Cris d'oiseaux lointains, rares et feutrés.
        bt = rng.uniform(1, t - 3)
        f0 = rng.uniform(1800, 2800)
        for j in range(rng.integers(2, 4)):
            ch = osc(glide(f0, f0 * rng.uniform(0.7, 1.3), 0.12), 0.12) * ad(secs(0.12), 0.02, 0.08)
            place(x, band(ch, hi=4000) * 0.06, bt + j * 0.18)
    for k in range(2):
        caw = voice(glide(420, 360, 0.35), 0.35, "a", rough=0.15, breath=0.5, attack=0.01, release=0.15)
        place(x, band(caw, 300, 2500) * 0.05, rng.uniform(3, t - 4))
    save("amb_forest", loopable(x, 2.0), 0.5, is_loop=True)
    x = wind(t, 50, 900, 0.12) * 0.9
    whistle = norm(formants(noise(t), [(rng.uniform(600, 900), 25, 1.0)])) * np.clip(lfo(t, 0.1), 0, 1)
    x = norm(x) + whistle * 0.12
    save("amb_wind", loopable(x, 2.0), 0.55, is_loop=True)
    x = wind(t, 50, 500) * 0.4
    tt = tvec(t)
    hum = (np.sin(2 * np.pi * 50 * tt) + 0.5 * np.sin(2 * np.pi * 100 * tt) + 0.25 * np.sin(2 * np.pi * 150 * tt)) * 0.12
    x += hum * (0.8 + 0.2 * np.sin(2 * np.pi * 0.07 * tt))
    for k in range(6):
        place(x, reverb(metal_hit(rng.uniform(300, 700), 0.8, 0.3), 2.0, 0.6, 1500) * 0.12, rng.uniform(1, t - 4))
    save("amb_industrial", loopable(x, 2.0), 0.5, is_loop=True)
    x = wind(t, 40, 400) * 0.35
    for f in (55, 58.3, 82.4, 110.7):
        x += np.sin(2 * np.pi * f * tt + rng.uniform(0, 6)) * 0.08 * (0.6 + 0.4 * np.sin(2 * np.pi * rng.uniform(0.03, 0.08) * tt))
    bub = np.zeros(secs(t))
    for k in range(60):
        fq = rng.uniform(150, 400)
        place(bub, osc(glide(fq, fq * 1.8, 0.06), 0.06) * env(secs(0.06), 0.003, 0.02) * rng.uniform(0.02, 0.07), rng.uniform(0, t - 0.1))
    x += bub
    save("amb_toxic", loopable(x, 2.0), 0.5, is_loop=True)


def gen_music():
    t = 48.0
    tt = tvec(t)
    x = np.zeros(secs(t))
    # Bourdon grave en la mineur, respiration lente.
    for f, a in ((55, 0.5), (82.4, 0.25), (110, 0.3), (164.8, 0.12)):
        swell = 0.6 + 0.4 * np.sin(2 * np.pi * (1 / 16.0) * tt + f)
        x += a * band(osc(f, t, "saw"), hi=420) * swell
    pad_noise = band(noise(t), 200, 900) * 0.05
    x += pad_noise
    notes = [440, 523.3, 392, 329.6, 440, 493.9, 349.2, 329.6]
    for k, f in enumerate(notes):
        place(x, bell(f, 5.0, 1.6) * 0.18, 2.0 + k * 5.5)
        place(x, bell(f / 2, 5.0, 2.0) * 0.08, 2.0 + k * 5.5 + 0.02)
    x = reverb(x, 3.0, 0.45, 2500)[: secs(t)]
    save("music_menu", loopable(x, 4.0), 0.55, is_loop=True)


# --- Combat : impacts selon l'arme, chutes, esquive parfaite ------------------------------------
# Générés en dernier : les tirages aléatoires des autres sons restent identiques.

def gen_combat():
    for i in range(1, 4):
        # Contondant : coup sourd, craquement, petit claquement d'os.
        t = 0.4
        x = thump(58 + 7 * i, t, 0.09) * 1.0
        x += band(noise(t), 180, 1600) * env(secs(t), 0.0008, 0.035) * 0.9
        place(x, click(0.03, 1400, 5200, 0.004), 0.012 + 0.004 * i, 0.55)
        save("impact_blunt_%d" % i, x, 0.85)
    for i in range(1, 4):
        # Tranchant : déchirure aiguë puis bruit humide.
        t = 0.32
        rip = band(noise(t), 1800 + 300 * i, 9000) * env(secs(t), 0.0004, 0.028)
        wet = band(noise(t), 260, 1300) * (0.55 + 0.45 * lfo(t, 40)) * env(secs(t), 0.003, 0.07)
        x = rip * 0.9 + wet * 0.8 + thump(105 + 10 * i, t, 0.025) * 0.45
        save("impact_blade_%d" % i, x, 0.8)
    for i in range(1, 3):
        # Estoc : pointe qui perce, choc mat.
        t = 0.3
        x = click(0.02, 2500, 9000, 0.003)
        x = pad(x, t) + thump(130 + 15 * i, t, 0.04) * 0.8
        x += band(noise(t), 350, 1600) * env(secs(t), 0.004, 0.05) * 0.6
        save("impact_pierce_%d" % i, x, 0.8)
    for i in range(1, 4):
        # Balle dans la chair : claquement bref.
        t = 0.22
        x = band(noise(t), 400 + 100 * i, 3200) * env(secs(t), 0.0003, 0.018) + thump(120 + 12 * i, t, 0.028) * 0.7
        save("impact_flesh_%d" % i, x, 0.75)
    for i in range(1, 3):
        # Protection métallique (casque, gilet) : tintement et étincelles.
        t = 0.5
        x = metal_hit(620 + 180 * i, t, 0.12) * 0.8 + thump(90, t, 0.04) * 0.6
        save("impact_armor_%d" % i, x, 0.75)
    # Coup critique ou coup final d'un enchaînement : accent grave et claquement.
    t = 0.55
    x = thump(48, t, 0.16) * 1.1 + band(noise(t), 1200, 8000) * env(secs(t), 0.0004, 0.012) * 0.9
    x += band(brown(t), hi=400) * env(secs(t), 0.002, 0.12) * 0.6
    save("impact_crit", reverb(x, 0.5, 0.15, 3000), 0.9)
    # Corps qui tombe au sol.
    for i in range(1, 3):
        t = 0.6
        x = band(brown(t), hi=260) * env(secs(t), 0.002, 0.09) * 1.0 + thump(52 + 8 * i, t, 0.08) * 0.8
        place(x, band(noise(0.2), 120, 600) * env(secs(0.2), 0.002, 0.05) * 0.5, 0.11 + 0.03 * i)
        x += rustle(t, 900, 4000, 50) * 0.25
        save("body_fall_%d" % i, x, 0.75)
    # Esquive parfaite : souffle montant et éclat clair.
    t = 0.8
    x = whoosh(0.35, 400, 4000, 0.85)
    x = pad(x, t)
    place(x, bell(1760, 0.45, 0.18, ((1, 1), (2.0, 0.4), (3.01, 0.2))) * 0.35, 0.3)
    save("perfect_dodge", reverb(x, 0.9, 0.3, 5000), 0.6)
    # Arme lourde fendant l'air.
    for i in range(1, 3):
        save("swing_heavy_%d" % i, whoosh(0.4 + 0.04 * i, 160 + 30 * i, 1500, 0.55), 0.6)


# --- Phase 7 : paysage sonore complet ---------------------------------------------------------
# Tout ce qui suit est généré après les sons existants : leurs tirages aléatoires, et donc
# leurs fichiers, restent identiques à l'octet près.

VOWELS = {
    "a": [(750, 110, 1), (1200, 130, 0.6), (2600, 220, 0.25)],
    "er": [(550, 120, 1), (1400, 160, 0.5), (1800, 220, 0.4)],
    "h": [(900, 300, 1), (1700, 400, 0.6), (2700, 500, 0.3)],
}


def mix(*parts):
    """Somme de sons de longueurs différentes (le plus long fixe la durée)."""
    n = max(len(p) for p in parts)
    out = np.zeros(n)
    for p in parts:
        out[: len(p)] += p
    return out


def grains(t, rate, lo, hi, decay=0.004):
    """Nuage de petits chocs (gravier, brindilles, gravats) : `rate` chocs par seconde."""
    x = np.zeros(secs(t) + secs(0.05))
    for _ in range(max(1, int(rate * t))):
        g = band(noise(0.03), lo * rng.uniform(0.8, 1.2), hi) * env(secs(0.03), 0.0002, decay * rng.uniform(0.6, 1.4))
        place(x, g * rng.uniform(0.25, 1.0), rng.uniform(0, t))
    return x[: secs(t)]


def creak(t, f0, f1, lo=400, hi=2600, jitter=0.12):
    """Grincement : frottement saccadé (adhérence-glissement) filtré par la caisse."""
    src = osc(glide(f0, f1, t), t, "saw", jitter=jitter)
    return band(src, lo, hi) * ad(secs(t), t * 0.2, t * 0.3)


def chirp(f0, f1, d, curve=1.0):
    x = osc(glide(f0, f1, d, curve), d) + 0.15 * osc(glide(f0 * 2, f1 * 2, d, curve), d)
    return x * ad(secs(d), d * 0.2, d * 0.5)


def ting(f, t=0.12, decay=0.04):
    """Tintement bref (douille, verre)."""
    n = secs(t)
    return (osc(f, t) * env(n, 0.0004, decay) + 0.5 * osc(f * 1.53, t) * env(n, 0.0004, decay * 0.6)
            + 0.3 * osc(f * 2.4, t) * env(n, 0.0004, decay * 0.4))


def slide(t=0.07, lo=1500, hi=7000):
    """Glissière métallique (culasse, tiroir, chargeur)."""
    return band(noise(t), lo, hi) * ad(secs(t), t * 0.3, t * 0.4) * (0.6 + 0.4 * lfo(t, 60))


def hammer_wood(f=280):
    return wood_knock(f, 0.25, 0.04) + thump(120, 0.25, 0.03) * 0.5 + pad(metal_hit(2600, 0.06, 0.01), 0.25) * 0.15


def cricket_field(t, count, base_f, near=1.0):
    """Stridulations : chaque grillon répète des trains d'impulsions à sa propre cadence."""
    x = np.zeros(secs(t) + secs(0.2))
    for _ in range(count):
        f = base_f * rng.uniform(0.88, 1.15)
        pulse_rate = rng.uniform(26, 42)
        pulses = int(rng.integers(3, 6))
        period = rng.uniform(0.32, 0.85)
        amp = rng.uniform(0.25, 1.0) ** 2 * near
        pl = 0.55 / pulse_rate
        p_env = np.sin(np.pi * np.arange(secs(pl)) / max(secs(pl), 1)) ** 2
        tone = osc(f, pl) * p_env
        gate = np.clip(0.4 + lfo(t + 0.2, 0.12), 0.0, 1.0)  # pauses de quelques secondes
        at = rng.uniform(0, period)
        while at < t:
            g = gate[min(secs(at), len(gate) - 1)] * amp
            if g > 0.02:
                for p in range(pulses):
                    place(x, tone * g, at + p / pulse_rate)
            at += period * rng.uniform(0.92, 1.08)
    return x[: secs(t)]


def gen_steps():
    """Pas selon la surface (4 variantes chacune), pattes, pas lourds et traînés."""
    for i in range(1, 5):
        t = 0.3
        x = np.zeros(secs(t))  # herbe : talon étouffé, froissement des brins
        place(x, thump(60 + 6 * i, 0.12, 0.02) * 0.45, 0.0)
        place(x, rustle(0.2, 1800, 7500, 110) * 0.9, 0.005)
        place(x, grains(0.12, 90, 2500, 8000, 0.002) * 0.25, 0.04)
        save("step_grass_%d" % i, x, 0.33)
        x = np.zeros(secs(t))  # terre battue
        place(x, thump(70 + 6 * i, 0.12, 0.025) * 0.7, 0.0)
        place(x, band(noise(0.12), 250, 2200) * env(secs(0.12), 0.001, 0.022) * 0.8, 0.0)
        place(x, grains(0.1, 70, 1500, 6000, 0.003) * 0.35, 0.02)
        place(x, band(noise(0.08), 400, 3000) * env(secs(0.08), 0.002, 0.018) * 0.4, 0.055 + 0.01 * rng.uniform())
        save("step_dirt_%d" % i, x, 0.35)
        x = np.zeros(secs(t))  # gravier : crissement dense en deux temps
        place(x, thump(75, 0.1, 0.02) * 0.4, 0.0)
        place(x, grains(0.09, 600, 1500, 9000, 0.0025), 0.0)
        place(x, grains(0.12, 350, 1800, 9000, 0.0025) * 0.7, 0.07)
        save("step_gravel_%d" % i, x, 0.36)
        x = np.zeros(secs(t))  # plancher : coup creux du bois
        f = rng.uniform(140, 200)
        place(x, wood_knock(f, 0.25, 0.05) * 0.9, 0.0)
        place(x, thump(90, 0.15, 0.03) * 0.6, 0.0)
        place(x, wood_knock(f * 1.4, 0.15, 0.025) * 0.35, 0.06)
        if i == 3:
            place(x, creak(0.18, 260, 330, 500, 2400) * 0.25, 0.05)
        save("step_wood_%d" % i, x, 0.4)
        x = np.zeros(secs(t))  # béton, asphalte : claquement sec et frottement
        place(x, band(noise(0.06), 900, 7000) * env(secs(0.06), 0.0003, 0.008) * 0.9, 0.0)
        place(x, thump(95 + 5 * i, 0.1, 0.018) * 0.6, 0.0)
        place(x, band(noise(0.1), 1500, 8000) * env(secs(0.1), 0.004, 0.02) * 0.35, 0.05)
        place(x, grains(0.05, 120, 2500, 9000, 0.0015) * 0.2, 0.0)
        save("step_concrete_%d" % i, reverb(x, 0.25, 0.12, 5000)[: secs(t)], 0.5)
        x = np.zeros(secs(0.4))  # tôle, caillebotis
        place(x, metal_hit(rng.uniform(280, 420), 0.35, 0.06) * 0.5, 0.0)
        place(x, thump(80, 0.15, 0.03) * 0.7, 0.0)
        place(x, band(noise(0.05), 1500, 8000) * env(secs(0.05), 0.0003, 0.006) * 0.6, 0.0)
        place(x, metal_hit(rng.uniform(500, 700), 0.2, 0.03) * 0.2, 0.06)
        save("step_metal_%d" % i, x, 0.36)
        t = 0.4  # eau peu profonde : éclaboussure et bulles
        x = band(noise(t), 300, 5000) * env(secs(t), 0.004, 0.06) * 0.7
        x += band(noise(t), 80, 500) * env(secs(t), 0.01, 0.09) * 0.6
        for _ in range(8):
            fq = rng.uniform(400, 1100)
            place(x, osc(glide(fq, fq * 1.7, 0.03), 0.03) * env(secs(0.03), 0.002, 0.01) * rng.uniform(0.1, 0.35), rng.uniform(0.02, 0.3))
        save("step_water_%d" % i, x, 0.4)
        t = 0.38  # boue toxique : succion et bulle
        x = band(noise(t), 150, 1100) * (0.5 + 0.5 * lfo(t, 25)) * env(secs(t), 0.01, 0.08) + thump(65, t, 0.03) * 0.5
        fq = rng.uniform(180, 320)
        place(x, osc(glide(fq, fq * 2.2, 0.05), 0.05) * env(secs(0.05), 0.002, 0.015) * 0.4, rng.uniform(0.12, 0.22))
        save("step_mud_%d" % i, x, 0.36)
    for i in range(1, 4):
        t = 0.15
        x = thump(95 + 10 * i, t, 0.015) * 0.5 + band(noise(t), 600, 4000) * env(secs(t), 0.001, 0.012) * 0.5
        save("step_paw_%d" % i, x, 0.3)
        t = 0.5
        x = thump(42 + 4 * i, t, 0.09) + band(brown(t), hi=300) * env(secs(t), 0.002, 0.07) * 0.6
        place(x, grains(0.15, 80, 1200, 5000, 0.004) * 0.25, 0.01)
        save("step_heavy_%d" % i, x, 0.6)
        t = 0.45
        x = band(noise(t), 500, 4000) * ad(secs(t), 0.12, 0.2) * (0.6 + 0.4 * lfo(t, 12)) * 0.6
        place(x, thump(70, 0.15, 0.025) * 0.6, 0.0)
        save("step_drag_%d" % i, x, 0.33)


def gen_soundscape():
    """Fonds jour/nuit, boucles positionnées et événements ponctuels spatialisés."""
    t = 24.0
    tt = tvec(t)
    # Forêt la nuit : brise calme, grillons proches et chœur lointain.
    x = wind(t, 50, 420, 0.06) * 0.35
    x += cricket_field(t, 7, 4300) * 0.16
    x += band(cricket_field(t, 14, 4700, 0.6), hi=5200) * 0.12
    for rate in (27.0, 33.0):
        x += band(noise(t), 3600, 5400) * (0.5 + 0.5 * np.sin(2 * np.pi * rate * tt)) * np.clip(0.5 + lfo(t, 0.1), 0, 1) * 0.02
    save("amb_forest_night", loopable(x, 2.0), 0.45, is_loop=True)
    # Nuit à découvert (carrière, ville, camp) : vent, grillons épars, rumeur sourde.
    x = wind(t, 60, 700, 0.1) * 0.5 + band(brown(t), 25, 90) * 0.12
    x += band(cricket_field(t, 4, 4600, 0.7), hi=5500) * 0.14
    save("amb_night_open", loopable(x, 2.0), 0.38, is_loop=True)
    # Ville le jour : vent qui siffle dans les ouvertures, rumeur grave.
    x = wind(t, 70, 1100, 0.1) * 0.7 + band(brown(t), 25, 120) * 0.25
    for f in (520, 780, 1130):
        w = norm(formants(noise(t), [(f * rng.uniform(0.95, 1.05), 18, 1.0)])) * np.clip(lfo(t, 0.12), 0, 1) ** 2
        x += w * 0.07
    save("amb_town", loopable(x, 2.0), 0.3, is_loop=True)
    # Carrière : grand vent, sable soulevé par les rafales.
    gust = lfo(t, 0.07)
    x = band(brown(t) * 0.6 + noise(t) * 0.4, 40, 500) * np.clip(0.6 + 0.45 * gust, 0.15, 1.6)
    x = norm(x) + band(noise(t), 2500, 8000) * np.clip(gust, 0, 1) ** 2 * 0.12 + grains(t, 14, 2000, 8000, 0.002) * 0.04
    save("amb_quarry", loopable(x, 2.0), 0.38, is_loop=True)

    # Boucles positionnées : feu, eau, mare toxique.
    t = 6.0
    x = band(brown(t), 40, 400) * (0.7 + 0.3 * lfo(t, 1.5)) * 0.5 + band(noise(t), 2000, 7000) * (0.5 + 0.5 * lfo(t, 3)) * 0.06
    for _ in range(70):
        place(x, click(0.02, rng.uniform(1200, 3000), 9000, rng.uniform(0.001, 0.004)) * rng.uniform(0.1, 0.9) ** 2, rng.uniform(0, t - 0.03))
    for _ in range(8):
        place(x, wood_knock(rng.uniform(500, 900), 0.06, 0.008) * rng.uniform(0.2, 0.5), rng.uniform(0, t - 0.1))
    save("loop_fire", loopable(x, 0.8), 0.6, is_loop=True)
    t = 8.0
    x = band(noise(t), 150, 1200) * np.clip(0.3 + lfo(t, 0.8), 0, 1.3) ** 2 * 0.4
    for _ in range(40):
        fq = rng.uniform(500, 1400)
        place(x, osc(glide(fq, fq * 1.5, 0.035), 0.035) * env(secs(0.035), 0.002, 0.01) * rng.uniform(0.05, 0.25), rng.uniform(0, t - 0.05))
    save("loop_water", loopable(x, 1.0), 0.5, is_loop=True)
    x = band(brown(t), 30, 200) * 0.3 + band(noise(t), 1500, 5000) * 0.03
    for _ in range(55):
        fq = rng.uniform(90, 260)
        d = rng.uniform(0.05, 0.12)
        place(x, osc(glide(fq, fq * 2.4, d), d) * env(secs(d), 0.004, d * 0.35) * rng.uniform(0.15, 0.6), rng.uniform(0, t - 0.15))
    save("loop_toxic", loopable(x, 1.0), 0.55, is_loop=True)

    # Oiseaux : trille, sifflement en deux notes, gazouillis, appels répétés.
    for i in range(4):
        x = np.zeros(secs(2.0))
        if i == 0:
            f = rng.uniform(3000, 4200)
            n = int(rng.integers(8, 14))
            for k in range(n):
                place(x, chirp(f, f * 0.85, 0.045), 0.1 + k * 0.06, 0.6 + 0.4 * np.sin(k / n * np.pi))
        elif i == 1:
            f = rng.uniform(2200, 3000)
            place(x, chirp(f * 1.25, f * 1.2, 0.18), 0.1)
            place(x, chirp(f, f * 0.98, 0.25), 0.36)
        elif i == 2:
            at = 0.05
            for k in range(10):
                d = rng.uniform(0.04, 0.1)
                f = rng.uniform(2500, 3800)
                place(x, chirp(f, f * rng.uniform(0.7, 1.4), d), at, rng.uniform(0.4, 1.0))
                at += d + rng.uniform(0.01, 0.06)
        else:
            f = rng.uniform(3500, 4500)
            for k in range(4):
                place(x, chirp(f * 1.1, f * 0.7, 0.07), 0.1 + k * 0.32)
        save("bird_%d" % (i + 1), reverb(x, 1.2, 0.25, 6000)[: secs(2.4)], 0.5)
    x = np.zeros(secs(1.6))
    f = rng.uniform(700, 1000)
    for k in range(16):
        place(x, wood_knock(f, 0.05, 0.008) * (1 - k / 32), 0.05 + k * 0.045)
    save("woodpecker_1", reverb(x, 1.4, 0.35, 4000), 0.5)
    for i in range(1, 3):
        x = np.zeros(secs(1.8))
        for k in range(i + 1):
            caw = voice(glide(440 - 20 * k, 360, 0.32), 0.32, "a", rough=0.15, breath=0.5, attack=0.01, release=0.15)
            place(x, band(caw, 300, 3000), 0.05 + k * 0.42)
        save("crow_%d" % i, reverb(x, 1.6, 0.35, 3000), 0.55)
    # Chouette : hululements graves, presque purs.
    for i in range(1, 3):
        x = np.zeros(secs(2.6))
        f = 360 + 25 * i
        pattern = [(0.0, 0.32), (0.45, 0.2), (0.7, 0.55)] if i == 1 else [(0.0, 0.5), (0.9, 0.25), (1.2, 0.25), (1.5, 0.6)]
        for at, d in pattern:
            g = glide(f * 1.02, f * 0.93, d)
            h = (osc(g, d) + 0.1 * osc(g * 2, d) + band(noise(d), 250, 700) * 0.06) * ad(secs(d), 0.05, d * 0.6)
            place(x, h, 0.1 + at)
        save("owl_%d" % i, reverb(x, 1.8, 0.35, 2500), 0.5)
    # Grenouilles près des mares.
    for i in range(1, 3):
        d = 0.35 + 0.1 * i
        am = band((np.sin(2 * np.pi * (22 + 4 * i) * tvec(d)) > 0.2).astype(float), hi=300)
        cr = formants(osc(rng.uniform(140, 200), d, "pulse") * am, [(800, 200, 1), (1600, 250, 0.4)]) * ad(secs(d), 0.02, 0.08)
        x = np.zeros(secs(1.4))
        place(x, cr, 0.05)
        place(x, cr * 0.8, 0.6)
        save("frog_%d" % i, reverb(x, 0.8, 0.2), 0.45)
    # Branche qui casse quelque part dans le sous-bois.
    for i in range(1, 4):
        x = np.zeros(secs(0.8))
        place(x, band(noise(0.03), 1500, 8000) * env(secs(0.03), 0.0002, 0.004), 0.0)
        place(x, wood_knock(rng.uniform(500, 800), 0.1, 0.012) * 0.7, 0.003)
        if i > 1:
            place(x, band(noise(0.02), 2000, 8000) * env(secs(0.02), 0.0002, 0.003) * 0.6, 0.05 + 0.03 * i)
        place(x, rustle(0.4, 1500, 6000, 40) * 0.35, 0.02)
        save("branch_crack_%d" % i, reverb(x, 0.9, 0.25, 5000), 0.6)
    # Bâtiments : bois qui travaille, tôle qui gémit, gravats, verre, volets.
    for i in range(1, 4):
        d = 0.8 + 0.3 * i
        x = formants(creak(d, rng.uniform(28, 45), rng.uniform(40, 70), 300, 3000, 0.2), [(700, 160, 1), (1500, 260, 0.5), (2300, 300, 0.2)])
        save("creak_wood_%d" % i, reverb(pad(x, d + 0.2), 1.0, 0.3, 3500), 0.5)
    for i in range(1, 4):
        d = 2.0 + 0.4 * i
        src = creak(d, rng.uniform(14, 22), rng.uniform(22, 34), 120, 2500, 0.25)
        x = formants(src, [(f * rng.uniform(0.9, 1.1), 20, a) for f, a in ((310, 1.0), (470, 0.8), (905, 0.5), (1340, 0.35))])
        save("creak_metal_%d" % i, reverb(band(x, hi=3000), 2.4, 0.45, 2000), 0.5)
    for i in range(1, 4):
        x = np.zeros(secs(1.6))
        at = 0.02
        for k in range(int(rng.integers(6, 12))):
            place(x, stone_clack(0.12) * rng.uniform(0.2, 1.0) * (1 - at / 1.6), at)
            at += rng.uniform(0.03, 0.15)
        place(x, band(noise(1.0), 1500, 7000) * ad(secs(1.0), 0.05, 0.6) * 0.15, 0.05)
        save("debris_%d" % i, reverb(x, 1.0, 0.3, 4000), 0.5)
    for i in range(1, 3):
        x = np.zeros(secs(1.5))
        for k in range(int(rng.integers(4, 8))):
            place(x, bell(rng.uniform(1800, 3400), 0.4, rng.uniform(0.05, 0.15), ((1, 1), (1.8, 0.6), (2.9, 0.3))) * rng.uniform(0.2, 0.8), rng.uniform(0, 0.7))
        save("glass_%d" % i, reverb(x, 1.0, 0.3, 7000), 0.45)
    for i in range(1, 3):
        x = np.zeros(secs(1.4))
        place(x, wood_knock(rng.uniform(160, 220), 0.3, 0.06) + thump(90, 0.3, 0.05) * 0.6, 0.0)
        place(x, wood_knock(rng.uniform(200, 260), 0.2, 0.03) * 0.35, 0.12)
        place(x, creak(0.6, 50, 35, 500, 2600) * 0.25, 0.3)
        save("shutter_%d" % i, reverb(x, 1.2, 0.3, 3500), 0.6)
    for i in range(1, 4):
        x = metal_hit(rng.uniform(180, 420), 1.2, 0.5) + thump(60, 1.2, 0.1) * 0.5
        save("clank_far_%d" % i, reverb(band(x, hi=3500), 2.6, 0.5, 1800), 0.55)
    # Vent : rafales qui montent et retombent.
    for i in range(1, 4):
        d = 3.5 + 0.5 * i
        x = band(noise(d) * 0.5 + brown(d) * 0.5, 120, 1500 + 300 * i) * ad(secs(d), d * 0.45, d * 0.5) ** 1.5
        x += rustle(d, 2000, 7000, 8) * 0.2 * ad(secs(d), d * 0.4, d * 0.5)
        save("gust_%d" % i, x, 0.5)
    # Menaces lointaines : coups de feu, râles d'infectés, radio grésillante.
    for i in range(1, 3):
        x = band(gunshot(120 + 30 * i, 0.5, 0.6), hi=1800)
        y = np.zeros(secs(3.0))
        place(y, x, 0.0)
        place(y, band(x, hi=900) * 0.35, 0.45 + 0.2 * i)
        save("shot_far_%d" % i, reverb(y, 2.0, 0.5, 1500), 0.5)
    for i in range(1, 4):
        d = 2.0 + 0.3 * i
        f0 = 80 + 8 * i
        wob = f0 * (1 + 0.1 * np.sin(2 * np.pi * rng.uniform(0.6, 1.2) * tvec(d)))
        v = voice(wob, d, ["o", "u", "a"][i - 1], rough=0.07, breath=0.4, attack=0.4, release=0.8)
        save("groan_far_%d" % i, reverb(band(v, hi=1600), 2.5, 0.55, 1500), 0.5)
    for i in range(1, 3):
        d = 1.6
        x = band(noise(d), 800, 5000) * (0.35 + 0.65 * (lfo(d, 20) > 0)) * ad(secs(d), 0.02, 0.3) * 0.5
        talk = voice(130 * (1 + 0.15 * lfo(d, 4)), d, "a" if i == 1 else "e", rough=0.05, breath=0.3, attack=0.05, release=0.2)
        x += band(talk, 500, 2800) * np.clip(lfo(d, 9), 0, 1) * 0.6
        if i == 2:
            place(x, osc(1000, 0.12) * env(secs(0.12), 0.002, 0.08) * 0.3, 1.35)
        save("radio_%d" % i, x, 0.4)
    # Eau, vapeur, éboulis, bulles.
    for i in range(1, 4):
        f = rng.uniform(900, 1600)
        x = osc(glide(f * 0.7, f * 1.6, 0.05, 0.5), 0.05) * env(secs(0.05), 0.001, 0.015)
        save("drip_%d" % i, reverb(pad(x, 1.0), 0.9, 0.4, 5000), 0.4)
    d = 2.5
    x = (band(noise(d), 2500, 9000) + band(noise(d), 400, 1500) * 0.2) * ad(secs(d), 0.05, 1.2)
    save("steam_1", x, 0.4)
    for i in range(1, 3):
        d = 2.5
        x = grains(2.0, 30 + 10 * i, 1200, 7000, 0.006) * pad(env(secs(2.0), 0.05, 0.7), d)[: secs(2.0)]
        x = pad(x, d) + band(brown(d), 40, 300) * ad(secs(d), 0.1, 1.2) * 0.4
        for k in range(3):
            place(x, stone_clack(0.15) * rng.uniform(0.4, 0.9), rng.uniform(0.1, 1.2))
        save("rockslide_%d" % i, reverb(x, 1.2, 0.3, 3000), 0.55)
    for i in range(1, 4):
        d = 0.18 + 0.04 * i
        fq = rng.uniform(80, 140)
        x = pad(osc(glide(fq, fq * 2.8, d, 0.6), d) * env(secs(d), 0.01, d * 0.4), 0.6)
        place(x, band(noise(0.1), 300, 2000) * env(secs(0.1), 0.001, 0.02) * 0.3, d * 0.9)
        save("bubble_%d" % i, reverb(x, 0.5, 0.2, 3000), 0.45)


def gen_foley():
    """Coffres et conteneurs, construction, armes, récolte."""
    # Ouverture des conteneurs, selon leur type.
    x = np.zeros(secs(0.9))
    place(x, creak(0.35, 110, 170, 700, 3000) * 0.5, 0.0)
    place(x, band(osc(glide(900, 1250, 0.15), 0.15, "saw"), 800, 4000) * ad(secs(0.15), 0.03, 0.06) * 0.2, 0.05)
    place(x, wood_knock(190, 0.3, 0.06) + thump(100, 0.3, 0.05) * 0.5, 0.45)
    save("open_crate", x, 0.55)
    x = np.zeros(secs(1.0))
    place(x, metal_hit(2300, 0.08, 0.012) + click(0.08, 2000, 8000, 0.004) * 0.6, 0.0)
    place(x, metal_hit(2100, 0.08, 0.012) + click(0.08, 2000, 8000, 0.004) * 0.6, 0.14)
    place(x, creak(0.3, 160, 220, 900, 3500) * 0.3, 0.3)
    place(x, metal_hit(420, 0.5, 0.12) * 0.5 + thump(90, 0.5, 0.05) * 0.5, 0.6)
    save("open_military", x, 0.55)
    x = np.zeros(secs(0.9))
    place(x, slide(0.35, 800, 5000) * (0.6 + 0.4 * np.sin(2 * np.pi * 60 * tvec(0.35))) * 0.6, 0.0)
    for k in range(4):
        place(x, metal_hit(rng.uniform(900, 2200), 0.3, rng.uniform(0.04, 0.1)) * rng.uniform(0.2, 0.5), 0.3 + k * 0.06 + rng.uniform(0, 0.03))
    save("open_toolbox", x, 0.55)
    x = np.zeros(secs(1.0))
    place(x, click(0.05, 1500, 6000, 0.006) * 0.5, 0.0)
    place(x, creak(0.55, 90, 140, 600, 2800) * 0.5, 0.05)
    place(x, wood_knock(230, 0.2, 0.04) * 0.4, 0.62)
    save("open_cabinet", x, 0.55)
    x = np.zeros(secs(1.0))
    place(x, band(noise(0.12), 150, 1200) * env(secs(0.12), 0.002, 0.03) + thump(110, 0.12, 0.03) * 0.6, 0.0)
    place(x, band(noise(0.3), 800, 4000) * ad(secs(0.3), 0.02, 0.2) * 0.2, 0.05)
    for k in range(3):
        place(x, ting(rng.uniform(1600, 2600), 0.15, 0.05) * rng.uniform(0.15, 0.35), 0.22 + k * 0.07 + rng.uniform(0, 0.03))
    save("open_fridge", x, 0.5)
    x = np.zeros(secs(0.9))
    place(x, metal_hit(2500, 0.06, 0.01) * 0.5, 0.0)
    place(x, creak(0.25, 170, 230, 1000, 3500) * 0.3, 0.04)
    place(x, grains(0.25, 60, 2500, 8000, 0.003) * 0.5, 0.3)
    for k in range(2):
        place(x, ting(rng.uniform(2000, 2800), 0.12, 0.04) * 0.25, 0.32 + k * 0.1)
    save("open_medical", x, 0.5)
    x = np.zeros(secs(1.1))
    place(x, metal_hit(1800, 0.1, 0.015) + pad(click(0.06, 2000, 8000, 0.004), 0.1) * 0.5, 0.0)
    place(x, creak(0.35, 140, 200, 900, 3500) * 0.35, 0.08)
    place(x, metal_hit(560, 0.6, 0.2) * 0.45 + thump(100, 0.6, 0.03) * 0.3, 0.42)
    save("open_locker", x, 0.55)
    x = np.zeros(secs(1.4))
    place(x, mix(thump(140, 0.15, 0.03), metal_hit(1500, 0.1, 0.02) * 0.4), 0.0)
    place(x, creak(0.7, 55, 85, 300, 2200) * 0.55, 0.1)
    place(x, metal_hit(260, 0.6, 0.2) * 0.3, 0.75)
    save("open_car", reverb(x, 0.6, 0.15, 3000), 0.55)

    # Construction : clouage du bois, pierre posée, tôle rivetée, amélioration, démontage.
    for i in range(1, 3):
        x = np.zeros(secs(1.3))
        for k in range(3 + i):
            place(x, hammer_wood(rng.uniform(250, 320)) * rng.uniform(0.7, 1.0), 0.02 + k * rng.uniform(0.2, 0.25))
        place(x, wood_knock(150, 0.3, 0.06) * 0.6 + thump(80, 0.3, 0.06) * 0.6, 0.02 + (3 + i) * 0.22)
        save("build_wood_%d" % i, x, 0.65)
    for i in range(1, 3):
        x = np.zeros(secs(1.2))
        place(x, band(noise(0.4), 300, 2500) * ad(secs(0.4), 0.1, 0.1) * (0.6 + 0.4 * lfo(0.4, 30)) * 0.4, 0.0)
        place(x, thump(52 + 6 * i, 0.5, 0.1) + band(brown(0.5), hi=500) * env(secs(0.5), 0.002, 0.08) * 0.5, 0.35)
        place(x, grains(0.3, 70, 1500, 7000, 0.003) * 0.4, 0.37)
        place(x, stone_clack(0.12) * 0.5, 0.5 + 0.1 * i)
        save("build_stone_%d" % i, x, 0.7)
    for i in range(1, 3):
        x = np.zeros(secs(1.6))
        place(x, metal_hit(240 + 40 * i, 1.0, 0.35) * 0.6 + thump(80, 1.0, 0.05) * 0.6, 0.0)
        for k in range(2):
            place(x, metal_hit(1200 + 100 * k, 0.2, 0.05) * 0.5 + thump(130, 0.2, 0.02) * 0.3, 0.55 + k * 0.25)
        save("build_metal_%d" % i, x, 0.65)
    x = np.zeros(secs(2.0))
    for k in range(4):
        d = 0.22
        stroke = band(noise(d), 1200, 6500) * ad(secs(d), 0.06, 0.08) * (0.7 + 0.3 * np.sin(2 * np.pi * 90 * tvec(d)))
        place(x, stroke * (0.5 if k % 2 else 0.4), 0.05 + k * 0.26)
    for k in range(2):
        place(x, hammer_wood(rng.uniform(260, 300)), 1.2 + k * 0.24)
    save("build_upgrade", x, 0.6)
    x = np.zeros(secs(1.4))
    place(x, creak(0.4, 80, 140, 500, 3000) * 0.5, 0.0)
    place(x, wood_knock(260, 0.15, 0.03) * 0.6, 0.38)
    for k in range(5):
        place(x, (wood_knock(rng.uniform(200, 380), 0.15, 0.03) if k % 2 else stone_clack(0.1)) * rng.uniform(0.25, 0.5), 0.5 + k * 0.1 + rng.uniform(0, 0.05))
    save("build_dismantle", x, 0.6)

    # Armes à feu : fusil à pompe, variantes, mécanique et douilles.
    x = gunshot(80, 1.0, 1.6, 7000)
    b = band(brown(0.6), hi=220) * env(secs(0.6), 0.0005, 0.1)
    x[: len(b)] += b * 0.9
    save("gunshot_shotgun", x, 0.95)
    save("gunshot_pistol_2", gunshot(165, 0.6, 0.85), 0.95)
    save("gunshot_rifle_2", gunshot(94, 0.9, 1.6, 9500), 0.95)
    x = np.zeros(secs(0.45))
    for k, at in enumerate((0.0, 0.18)):
        place(x, mix(slide(0.07), metal_hit(1500 + 200 * k, 0.1, 0.02) * 0.5, thump(160, 0.1, 0.02) * 0.4), at)
    save("shotgun_pump", x, 0.6)
    x = np.zeros(secs(0.6))
    place(x, metal_hit(2200, 0.06, 0.01) * 0.6, 0.0)
    place(x, slide(0.12, 1200, 6000), 0.08)
    place(x, slide(0.1, 1200, 6000) * 0.8, 0.32)
    place(x, metal_hit(1700, 0.1, 0.015) * 0.7 + thump(180, 0.1, 0.02) * 0.3, 0.45)
    save("rifle_bolt", x, 0.55)
    for i in range(1, 4):
        x = np.zeros(secs(0.45))
        f = rng.uniform(2600, 3400)
        for k, (at, g) in enumerate(((0.0, 1.0), (0.09, 0.55), (0.15, 0.3), (0.19, 0.15))):
            place(x, ting(f * rng.uniform(0.98, 1.02), 0.12, 0.05 - 0.008 * k) * g, at + rng.uniform(0, 0.01))
        save("shell_brass_%d" % i, x, 0.35)
    for i in range(1, 3):
        x = np.zeros(secs(0.35))
        place(x, wood_knock(rng.uniform(800, 1000), 0.08, 0.01), 0.0)
        place(x, wood_knock(rng.uniform(800, 1000), 0.08, 0.008) * 0.45, 0.1)
        save("shell_shotgun_%d" % i, x, 0.3)
    x = np.zeros(secs(1.45))
    place(x, metal_hit(2400, 0.06, 0.01) * 0.6, 0.05)
    place(x, slide(0.1, 1000, 5000) * 0.7, 0.12)
    place(x, slide(0.09, 1000, 5000) * 0.6 + thump(150, 0.09, 0.02) * 0.4, 0.7)
    place(x, metal_hit(1900, 0.08, 0.012) * 0.6, 0.79)
    place(x, mix(slide(0.08), metal_hit(1600, 0.1, 0.02) * 0.6), 1.15)
    save("reload_pistol", x, 0.55)
    x = np.zeros(secs(2.55))
    for k in range(4):
        place(x, mix(slide(0.06, 1200, 5000) * 0.5, metal_hit(1500 + 60 * k, 0.08, 0.012) * 0.5, thump(200, 0.08, 0.015) * 0.3), 0.25 + k * 0.4)
    for k, at in enumerate((2.0, 2.18)):
        place(x, mix(slide(0.07), metal_hit(1500 + 200 * k, 0.1, 0.02) * 0.5, thump(160, 0.1, 0.02) * 0.4), at)
    save("reload_shotgun", x, 0.55)
    x = np.zeros(secs(2.35))
    place(x, metal_hit(2200, 0.06, 0.01) * 0.6, 0.05)
    place(x, slide(0.12, 1200, 6000), 0.12)
    for k in range(3):
        place(x, mix(metal_hit(1700 + 80 * k, 0.08, 0.012) * 0.5, click(0.05, 2000, 7000, 0.004) * 0.5), 0.55 + k * 0.35)
    place(x, slide(0.1, 1200, 6000) * 0.8, 1.75)
    place(x, metal_hit(1700, 0.1, 0.015) * 0.7 + thump(180, 0.1, 0.02) * 0.3, 1.95)
    save("reload_rifle", x, 0.55)

    # Récolte : variantes supplémentaires.
    for i in range(4, 6):
        x = wood_knock(280 + 30 * i, 0.3, 0.05) + band(noise(0.3), 300, 2500) * env(secs(0.3), 0.001, 0.06) * 0.6
        place(x, grains(0.12, 80, 2000, 7000, 0.003) * 0.3, 0.01)
        save("chop_wood_%d" % i, x, 0.7)
        x = metal_hit(1900 + 200 * i, 0.4, 0.09) * 0.55 + band(noise(0.4), 1500, 9000) * env(secs(0.4), 0.0003, 0.03)
        place(x, grains(0.2, 60, 1500, 7000, 0.004) * 0.35, 0.02)
        save("mine_rock_%d" % i, x, 0.7)
    for i in range(3, 5):
        save("gather_leaves_%d" % i, rustle(0.45 + 0.1 * i, 1300, 7000, 30 + 5 * i), 0.5)
    for i in range(2, 4):
        x = np.zeros(secs(0.9))
        for k in range(4):
            place(x, metal_hit(rng.uniform(600, 1900), 0.5, rng.uniform(0.08, 0.2)) * rng.uniform(0.4, 1.0), k * 0.11 + rng.uniform(0, 0.05))
        save("scrap_metal_%d" % i, x, 0.6)
    x = np.zeros(secs(0.35))
    place(x, stone_clack() * 0.8, 0.0)
    place(x, stone_clack() * 0.6, 0.09)
    save("pickup_stone_2", x, 0.55)
    save("pickup_wood_2", wood_knock(270, 0.3, 0.05) + rustle(0.3, 1000, 5000, 80) * 0.4, 0.6)


def gen_voices():
    """Variantes de voix : râles d'infectés, pillards, brute et loup."""
    for i in range(4, 7):
        d = 1.4 + 0.2 * (i - 4)
        if i == 4:  # souffle humide et gargouillis
            x = band(noise(d), 200, 900) * (lfo(d, 16) > 0.1) * ad(secs(d), 0.2, 0.5) * 0.5
            x += voice(88, d, "er", rough=0.08, breath=0.5, attack=0.3, release=0.5) * 0.6
        elif i == 5:  # râle rauque à l'inspiration puis à l'expiration
            x = np.zeros(secs(d))
            place(x, formants(noise(0.6), VOWELS["h"]) * ad(secs(0.6), 0.3, 0.2) * 0.4, 0.0)
            place(x, voice(glide(100, 84, 0.8), 0.8, "growl", rough=0.14, breath=0.6, attack=0.1, release=0.4), 0.55)
        else:  # plainte grave qui se brise
            f = np.interp(tvec(d), [0, d * 0.4, d * 0.45, d], [96, 104, 72, 66])
            x = voice(f, d, "o", rough=0.15, breath=0.35, attack=0.25, release=0.6)
        save("zombie_idle_%d" % i, x, 0.65)
    for i, (f0, f1, vw) in ((2, (120, 210, "a")), (3, (100, 175, "er"))):
        x = voice(glide(f0, f1, 0.75, 0.6), 0.75, vw, rough=0.1, breath=0.5, attack=0.04, release=0.3)
        save("zombie_alert_%d" % i, np.tanh(norm(x) * 1.8), 0.8)
    for i in range(2, 4):
        save("zombie_attack_%d" % i, voice(glide(160 + 15 * i, 115, 0.42), 0.42, "growl", rough=0.12, breath=0.6, attack=0.02, release=0.2), 0.75)
    x = voice(glide(110, 50, 1.5, 0.7), 1.5, "u", rough=0.14, breath=0.5, attack=0.03, release=0.8)
    save("zombie_death_2", x + band(noise(1.5), 200, 900) * (lfo(1.5, 14) > 0.4) * 0.35, 0.75)
    save("brute_idle_4", voice(52 * (1 + 0.1 * np.sin(2 * np.pi * 0.9 * tvec(2.0))), 2.0, "growl", rough=0.1, breath=0.4, attack=0.3, release=0.6), 0.65)
    save("brute_alert_2", np.tanh(norm(voice(glide(60, 115, 1.0, 0.6), 1.0, "a", rough=0.1, breath=0.5, attack=0.06, release=0.4)) * 1.6), 0.85)
    save("brute_attack_2", voice(glide(100, 72, 0.55), 0.55, "growl", rough=0.14, breath=0.7, attack=0.02, release=0.25), 0.8)
    for i, (f0, f1, vw) in ((2, (165, 210, "a")), (3, (140, 175, "o"))):
        save("human_alert_%d" % i, voice(glide(f0, f1, 0.4), 0.4, vw, rough=0.03, breath=0.18, attack=0.02, release=0.12), 0.8)
    save("human_attack_2", voice(glide(150, 120, 0.32), 0.32, "e", rough=0.05, breath=0.45, attack=0.01, release=0.12), 0.7)
    # Pillard au repos : toux, reniflement, raclement de gorge (on l'entend avant de le voir).
    x = np.zeros(secs(0.9))
    for k in range(2):
        burst = formants(noise(0.22), VOWELS["a"]) * env(secs(0.22), 0.004, 0.06) + voice(150, 0.22, "er", rough=0.1, breath=0.6, attack=0.005, release=0.1) * 0.4
        place(x, burst * (1.0 - 0.3 * k), 0.02 + k * 0.3)
    save("human_idle_1", x, 0.55)
    x = np.zeros(secs(0.7))
    for k in range(2):
        place(x, band(noise(0.16), 1500, 6000) * ad(secs(0.16), 0.12, 0.03) * 0.6, 0.02 + k * 0.24)
    save("human_idle_2", x, 0.4)
    x = np.zeros(secs(1.0))
    place(x, voice(glide(120, 110, 0.35), 0.35, "er", rough=0.18, breath=0.5, attack=0.03, release=0.1), 0.02)
    place(x, voice(glide(130, 115, 0.3), 0.3, "er", rough=0.1, breath=0.3, attack=0.03, release=0.15) * 0.7, 0.45)
    save("human_idle_3", x, 0.5)
    x = np.zeros(secs(1.2))
    for k in range(6):
        place(x, band(noise(0.1), 400, 2500) * ad(secs(0.1), 0.03, 0.05) * (0.6 if k % 2 else 0.9), 0.02 + k * 0.18)
    save("wolf_idle_3", x, 0.45)
    save("wolf_attack_2", voice(glide(220, 290, 0.5), 0.5, "growl", rough=0.3, breath=0.85, attack=0.02, release=0.15), 0.75)


def gen_events():
    """Phase 8 : lieux à découvrir, largages et hordes."""
    # Avion de ravitaillement qui passe haut : hélices (bourdonnement pulsé), effet Doppler.
    d = 8.0
    t = tvec(d)
    f = 74 * (1 + 0.06 * np.tanh((d * 0.48 - t) * 0.9))
    drone = osc(f, d, "saw") * 0.6 + osc(f * 2.01, d, "saw") * 0.3 + osc(f * 3.02, d) * 0.15
    drone *= 0.55 + 0.45 * np.abs(np.sin(2 * np.pi * np.cumsum(f * 0.29) / SR))
    air = band(noise(d), 120, 1400) * 0.5
    swell = np.exp(-((t - d * 0.48) / (d * 0.24)) ** 2)
    x = band(drone, 60, 1800) * swell + air * swell ** 1.4
    save("plane_flyby", reverb(x, 1.8, 0.3, 2500), 0.7)
    # Caisse qui touche le sol : choc sourd, bois qui craque, sangles qui claquent.
    x = np.zeros(secs(1.3))
    place(x, thump(60, 0.6, 0.18), 0.0)
    place(x, band(noise(0.4), 80, 900) * env(secs(0.4), 0.001, 0.09) * 0.8, 0.0)
    place(x, wood_knock(170, 0.3, 0.05) * 0.6, 0.01)
    place(x, creak(0.25, 150, 110, 500, 2500) * 0.25, 0.1)
    for k in range(3):
        place(x, metal_hit(rng.uniform(700, 1400), 0.25, 0.05) * rng.uniform(0.1, 0.25), 0.05 + k * 0.09)
    place(x, rustle(0.6, 800, 4000, 30) * 0.25, 0.15)
    save("crate_land", reverb(x, 0.9, 0.18, 3000), 0.85)
    # Trappe en bois : gond qui grince, planche relevée qui retombe contre le sol.
    x = np.zeros(secs(1.1))
    place(x, rustle(0.3, 1200, 6000, 50) * 0.3, 0.0)
    place(x, creak(0.5, 230, 160, 800, 3800) * 0.45, 0.08)
    place(x, wood_knock(150, 0.3, 0.06) * 0.7 + thump(85, 0.3, 0.05) * 0.4, 0.68)
    save("open_trapdoor", x, 0.55)
    # Valise : deux fermoirs, puis le couvercle et le tissu.
    x = np.zeros(secs(0.9))
    place(x, metal_hit(3100, 0.05, 0.008) * 0.5, 0.0)
    place(x, click(0.04, 2500, 9000, 0.004) * 0.6, 0.0)
    place(x, metal_hit(2900, 0.05, 0.008) * 0.5, 0.12)
    place(x, click(0.04, 2500, 9000, 0.004) * 0.6, 0.12)
    place(x, rustle(0.4, 1500, 7000, 45) * 0.4, 0.28)
    place(x, thump(140, 0.2, 0.04) * 0.3, 0.55)
    save("open_suitcase", x, 0.55)
    # Lieu découvert : deux notes de cloche, discrètes.
    x = np.zeros(secs(1.4))
    place(x, bell(523, 1.2, 0.5) * 0.5, 0.0)
    place(x, bell(784, 1.0, 0.45) * 0.45, 0.16)
    save("poi_found", reverb(x, 1.2, 0.3, 5000), 0.5)
    # Horde lointaine : une foule de râles mêlés, étouffés par la distance.
    d = 4.5
    x = np.zeros(secs(d))
    for k in range(9):
        f0 = rng.uniform(80, 135)
        lt = rng.uniform(1.0, 2.0)
        v = voice(f0 * (1 + 0.1 * np.sin(2 * np.pi * rng.uniform(0.6, 1.4) * tvec(lt))), lt, ["o", "u", "a", "er"][k % 4],
                  rough=0.08, breath=0.45, attack=0.25, release=0.5)
        place(x, v * rng.uniform(0.4, 1.0), rng.uniform(0.0, d - lt))
    place(x, band(noise(d), 60, 500) * ad(secs(d), 1.0, 1.5) * 0.25, 0.0)
    save("horde_far", reverb(band(x, hi=1300), 2.8, 0.6, 1400), 0.6)


def main():
    os.makedirs(OUT, exist_ok=True)
    for f in os.listdir(OUT):
        if f.endswith(".wav"):
            os.remove(os.path.join(OUT, f))
    gen_ui()
    gen_player()
    gen_weapons()
    gen_world()
    gen_enemies()
    gen_ambience()
    gen_music()
    gen_combat()
    global CRISP
    CRISP = True
    gen_steps()
    gen_soundscape()
    gen_foley()
    gen_voices()
    gen_events()
    files = sorted(f for f in os.listdir(OUT) if f.endswith(".wav"))
    print("%d sons générés dans %s" % (len(files), OUT))


if __name__ == "__main__":
    main()
