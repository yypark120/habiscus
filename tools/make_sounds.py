"""Synthesizes Habiscus's sounds from scratch. Run: python3 tools/make_sounds.py"""
import math, random, struct, wave, os
R = 44100
OUT = os.path.join(os.path.dirname(__file__), "..", "Habiscus", "Sounds")
random.seed(7)

def buf(sec): return [0.0] * int(R * sec)
def mallet(b, t, f, amp=0.5, decay=6.0):
    """Soft wooden bar: a fundamental plus a quickly fading 4th partial."""
    s = int(t * R)
    for i in range(s, len(b)):
        x = (i - s) / R
        env = min(1, x / 0.004) * math.exp(-decay * x)
        b[i] += amp * env * (math.sin(2*math.pi*f*x) + 0.22*math.exp(-22*x)*math.sin(2*math.pi*f*3.93*x))
def drop(b, t, f0, f1, amp=0.5, d=0.13):
    s, ph = int(t * R), 0.0
    for i in range(s, min(len(b), s + int(d * 3 * R))):
        x = (i - s) / R
        f = f0 + (f1 - f0) * min(1, x / d)
        ph += 2 * math.pi * f / R
        b[i] += amp * min(1, x / 0.003) * math.exp(-x / (d * 0.55)) * math.sin(ph)
def rustle(b, t, d, amp=0.15):
    s, lp, lp2 = int(t * R), 0.0, 0.0
    for i in range(s, min(len(b), s + int(d * R))):
        x = (i - s) / (d * R)
        lp += 0.35 * (random.uniform(-1, 1) - lp); lp2 += 0.05 * (lp - lp2)
        b[i] += amp * math.sin(math.pi * x) ** 2 * (0.6 + 0.4 * math.sin(40 * x)) * (lp - lp2)
def save(name, b):
    n = int(0.02 * R)
    for i in range(n): b[-1 - i] *= i / n
    peak = max(abs(x) for x in b); g = 0.6 / peak
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(R)
        w.writeframes(b"".join(struct.pack("<h", int(x * g * 32767)) for x in b))

b = buf(0.25); mallet(b, 0, 784, 0.5, 22); save("tap", b)
b = buf(0.5); drop(b, 0, 420, 980); drop(b, 0.11, 520, 1250, 0.35, 0.09); save("drop", b)
b = buf(0.9); rustle(b, 0, 0.28); mallet(b, 0.08, 587.3, 0.4, 7); mallet(b, 0.19, 880, 0.45, 6); save("wake", b)
b = buf(0.5); rustle(b, 0, 0.45, 0.3); save("rustle", b)
b = buf(2.4)
for i, f in enumerate([523.25, 659.25, 783.99, 987.77, 1174.66]): mallet(b, 0.13 * i, f, 0.4, 3.2)
mallet(b, 0.78, 1046.5, 0.4, 2.2); mallet(b, 0.78, 523.25, 0.35, 2.2); save("bloom", b)
b = buf(1.3); mallet(b, 0, 659.25, 0.45, 5); mallet(b, 0.16, 987.77, 0.4, 4); drop(b, 0.34, 700, 1300, 0.12, 0.07); save("nudge", b)

# Creature voices. Each one is a small throat: harmonics of a gliding pitch, shaped by two mouth resonances.
V = 22050
def voice(name, notes, mouth, tilt=1.2, rough=0.0, breath=0.0, trill=(0, 0), knock=0.0):
    """notes: (start, length, [pitch points in Hz], loudness). mouth: two resonances in Hz. rough: growl. trill: (Hz, depth)."""
    b = [0.0] * int(V * (max(t + d for t, d, _, _ in notes) + 0.05))
    for t, d, pitch, loud in notes:
        ph, lp, s = 0.0, 0.0, int(t * V)
        for i in range(int(d * V)):
            x = i / V; u = x / d
            k = u * (len(pitch) - 1); j = min(int(k), len(pitch) - 2); m = k - j; m = m * m * (3 - 2 * m)
            f = (pitch[j] * (1 - m) + pitch[j + 1] * m) * (1 + trill[1] * math.sin(2 * math.pi * trill[0] * x))
            ph += 2 * math.pi * f / V
            open_ = 0.8 + 0.35 * math.sin(math.pi * u)   # the mouth opens and closes
            y, h = 0.0, 1
            while h * f < 5000 and h <= 24:
                near = sum(math.exp(-((h * f - r * open_) / (0.28 * r + 90)) ** 2) for r in mouth)
                y += (0.12 + near) / h ** tilt * math.sin(h * ph); h += 1
            lp += 0.4 * (random.uniform(-1, 1) - lp)
            y = y * (1 - rough * (0.5 + 0.5 * math.sin(2 * math.pi * 31 * x + 2 * math.sin(2 * math.pi * 7 * x)))) + breath * lp
            b[s + i] += loud * min(1, x / 0.012) * min(1, (d - x) / (0.35 * d)) * y
        for i in range(int(0.03 * V)) if knock else ():
            b[s + i] += knock * math.exp(-i / V * 160) * math.sin(2 * math.pi * 620 * i / V)
    peak = max(abs(x) for x in b)
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(V)
        w.writeframes(b"".join(struct.pack("<h", int(x / peak * 0.6 * 32767)) for x in b))

def cast(kind, hello, ask, giggle, yelp, sleepy, **throat):
    for line, notes in dict(hello=hello, ask=ask, giggle=giggle, yelp=yelp, sleepy=sleepy).items(): voice(f"{kind}-{line}", notes, **throat)

# Dewey: watery bloops that slide upward.
cast("water", [(0, .13, [380, 820], 1), (.15, .16, [460, 1020], .9)], [(0, .26, [420, 380, 900], 1)],
     [(0, .08, [520, 900], 1), (.1, .08, [600, 1050], .9), (.2, .11, [700, 1250], .8)], [(0, .2, [500, 1500, 1200], 1)],
     [(0, .5, [330, 420, 290], .8)], mouth=(700, 1500), tilt=2.4)
# Oakley: short wooden grunts.
cast("main", [(0, .12, [210, 180], 1), (.16, .17, [240, 175], 1)], [(0, .25, [180, 190, 290], 1)],
     [(0, .08, [230, 200], 1), (.11, .08, [240, 205], .9), (.22, .12, [255, 190], .9)], [(0, .2, [220, 380, 300], 1)],
     [(0, .55, [170, 190, 140], .8)], mouth=(520, 1100), tilt=.9, rough=.35, breath=.05, knock=.9)
# Sunny: bright bird chirps.
cast("outdoor", [(0, .09, [1500, 2300], 1), (.12, .13, [1900, 2600, 2100], .9)], [(0, .22, [1500, 1450, 2500], 1)],
     [(.075 * i, .055, [1800 + 130 * i, 2400 + 130 * i], 1 - .1 * i) for i in range(5)], [(0, .2, [1700, 3000, 2500], 1)],
     [(0, .5, [1250, 1450, 1050], .7)], mouth=(1900, 2900), tilt=2.2, trill=(28, .03))
# Perry: round, nasal hums.
cast("diet", [(0, .15, [330, 400], 1), (.17, .22, [440, 350], 1)], [(0, .32, [340, 320, 520], 1)],
     [(0, .1, [420, 360], 1), (.13, .1, [450, 380], 1), (.26, .15, [480, 350], .9)], [(0, .22, [380, 680, 560], 1)],
     [(0, .6, [290, 330, 240], .8)], mouth=(420, 950), tilt=1.5, trill=(6, .015))
# Rocky: gravelly rumbles. Most of it sits above 200 Hz so a phone speaker can play it.
cast("reading", [(0, .3, [125, 110, 95], 1)], [(0, .36, [100, 105, 155], 1)],
     [(0, .11, [130, 110], 1), (.14, .11, [135, 110], .95), (.28, .16, [140, 100], .9)], [(0, .24, [120, 200, 150], 1)],
     [(0, .7, [95, 105, 80], .8)], mouth=(380, 800), tilt=.7, rough=.75, breath=.12)
# Aubrey: thin, rubbery squeaks.
cast("photo", [(0, .1, [850, 1250], 1), (.13, .14, [1300, 950], .9)], [(0, .25, [900, 820, 1500], 1)],
     [(0, .07, [1100, 1350], 1), (.09, .07, [1000, 1250], .95), (.18, .1, [1150, 1500], .9)], [(0, .22, [1000, 1900, 1650], 1)],
     [(0, .5, [760, 900, 640], .7)], mouth=(1150, 2300), tilt=1.1, breath=.06, trill=(11, .02))
