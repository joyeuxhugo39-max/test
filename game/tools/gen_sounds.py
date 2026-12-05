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


def save(name, x, peak=0.9, is_loop=False):
    x = np.asarray(x, dtype=float)
    x = x - np.mean(x) if is_loop else x
    m = np.max(np.abs(x)) + 1e-9
    x = x / m * peak
    if not is_loop:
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
    files = sorted(f for f in os.listdir(OUT) if f.endswith(".wav"))
    print("%d sons générés dans %s" % (len(files), OUT))


if __name__ == "__main__":
    main()
