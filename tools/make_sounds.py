"""Synthesizes Habiscus's sounds from scratch, as 48 kHz, 24-bit files. Run: python3 tools/make_sounds.py"""
import math, random, wave, os, sys
from multiprocessing import Pool
R = 48000
OUT = os.path.join(os.path.dirname(__file__), "..", "Habiscus", "Sounds")
random.seed(7)

def buf(sec): return [0.0] * int(R * sec)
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
def room(b, wet, tail=0.28):
    """A little air around the sound, so it doesn't seem to come from nowhere: a few echoes that die away and lose their edge."""
    n = len(b) + int(tail * R); dry = b + [0.0] * (n - len(b)); out = dry[:]
    for ms, g in ((31.1, .62), (37.3, .58), (41.9, .55), (47.7, .51)):
        d, lp = int(ms * R / 1000), 0.0; line = [0.0] * d
        for i in range(n):
            y = line[i % d]; lp += .42 * (y - lp); line[i % d] = dry[i] + g * lp; out[i] += wet * .5 * y
    for ms, g in ((5.3, .5), (9.7, .38), (16.1, .27)):
        d = int(ms * R / 1000)
        for i in range(d, n): out[i] += wet * g * dry[i - d]
    return out
def loudness(b):
    """The loudest 60 ms, leaving out the low notes a phone speaker can't play."""
    k, lp, e = 1 - math.exp(-2 * math.pi * 350 / R), 0.0, []
    for x in b: lp += k * (x - lp); e.append((x - lp) ** 2)
    n = min(int(.06 * R), len(e)); t = sum(e[:n]); top = t
    for i in range(n, len(e)): t += e[i] - e[i - n]; top = max(top, t)
    return math.sqrt(top / n)
def write(name, b, gain, bits=24):
    n = int(0.03 * R)
    for i in range(n): b[-1 - i] *= .5 - .5 * math.cos(math.pi * i / n)
    top = 2 ** (bits - 1) - 1
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(bits // 8); w.setframerate(R)
        # A hair of noise before rounding keeps the quiet tail smooth.
        w.writeframes(b"".join(int(round(x * gain * top + random.random() - random.random())).to_bytes(bits // 8, "little", signed=True) for x in b))
def save(name, b, wet=0.1, bits=24):
    b = room(b, wet, .05 if name == "tap" else .28)
    write(name, b, 0.6 / max(abs(x) for x in b), bits)

def tap(kind):
    """The sound of an ordinary button, heard all day: short, soft at the edges and with no ring to it."""
    b = buf(0.14)
    if kind == "bubble": pop(b, 0, 430, 690, 0.5, 0.016)
    if kind == "moss": pop(b, 0, 520, 400, 0.5, 0.020)
    if kind == "pebble": pop(b, 0, 880, 760, 0.35, 0.007); pop(b, 0.021, 640, 590, 0.5, 0.010)
    if kind == "twig": knock(b, 0, 700, 0.5, 95)
    if kind == "leaf": brush(b, 0, 0.055, 0.5)
    return b
def pop(b, t, f0, f1, amp, fade):
    """A small round note that slides from one pitch to another and is gone."""
    s, ph = int(t * R), 0.0
    for i in range(s, len(b)):
        x = (i - s) / R; ph += 2 * math.pi * (f0 + (f1 - f0) * smooth(x / .045)) / R
        b[i] += amp * smooth(x / .005) * math.exp(-x / fade) * (math.sin(ph) + .06 * math.sin(2 * ph))
def brush(b, t, d, amp):
    s, air = int(t * R), Band()
    for i in range(int(d * R)): b[s + i] += amp * math.sin(math.pi * (i / (d * R)) ** .6) ** 2 * air(random.uniform(-1, 1), 1500, 1.1)

def app_sounds():
    save("tap", tap("bubble"))
    save("back", tap("moss"))
    b = buf(0.5); drop(b, 0, 420, 980); drop(b, 0.11, 520, 1250, 0.35, 0.09); save("drop", b)
    b = buf(0.5); rustle(b, 0, 0.45, 0.3); save("rustle", b)
    b = buf(1.1) # the button's bubble, climbing
    for i in range(5): pop(b, .13 * i, 430 * 1.16 ** i, 690 * 1.16 ** i, .36 + .03 * i, .024)
    pop(b, .78, 430, 690, .45, .034); pop(b, .8, 860, 1380, .4, .034); save("bloom", b)
    b = buf(0.9)
    for t in (0, .42): pop(b, t, 430, 690, .5, .03); pop(b, t + .13, 570, 920, .5, .03)
    save("nudge", b, bits=16) # iOS plays this one for reminders

# Creature voices. Each one sounds like what it's made of, so you can tell them apart with your eyes shut.
def blank(sec): return [0.0] * int(R * (sec + 0.03))
def smooth(u): u = min(max(u, 0), 1); return u * u * (3 - 2 * u)
def glide(points, u):
    k = min(max(u, 0), 1) * (len(points) - 1); j = min(int(k), len(points) - 2); m = smooth(k - j)
    return points[j] * (1 - m) + points[j + 1] * m
class Band:
    """Lets through the part of a noise around one pitch."""
    def __init__(s): s.lo = s.bd = 0.0
    def __call__(s, x, f, q):
        g = math.tan(math.pi * min(f, R * .45) / R); k = 1 / q; h = (x - (k + g) * s.bd - s.lo) / (1 + k * g + g * g)
        v = g * h + s.bd; s.bd = g * h + v; y = g * v + s.lo; s.lo = g * v + y
        return v * k

def bubble(b, t, f, rise=1.9, d=0.09, amp=1.0):
    """Dewey, a water drop: a bubble that rises and pops, with a wet plink on top."""
    ph, s, drip = 0.0, int(t * R), Band()
    for i in range(int(d * R)):
        u = i / (d * R); ph += 2 * math.pi * f * (1 + (rise - 1) * u * u) / R
        wet = drip(random.uniform(-1, 1), f * 4.2 * (1 + .5 * u), 14)
        b[s + i] += amp * smooth(i / 140) * smooth((1 - u) / .5) * (math.sin(ph) + .16 * math.sin(2 * ph) + .05 * math.sin(3 * ph) + 1.1 * wet * math.exp(-9 * u))
def knock(b, t, f, amp=1.0, ring=30):
    """Oakley, an acorn: a tap on a hollow shell. Uneven wooden notes, the high ones gone first."""
    s, skin = int(t * R), Band(); ps = [random.uniform(0, .6) for _ in range(5)]
    for i in range(min(int(.3 * R), len(b) - s)):
        x = i / R; y = sum(a * math.exp(-ring * k * x) * math.sin(2 * math.pi * f * m * x * (1 + .01 * math.exp(-60 * x)) + p)
            for (m, a, k), p in zip(((1, 1, 1), (1.52, .28, 1.5), (2.71, .42, 2.1), (4.3, .2, 3.2), (6.9, .09, 5)), ps))
        b[s + i] += amp * smooth(i / 40) * (y + 1.6 * math.exp(-260 * x) * skin(random.uniform(-1, 1), 1900, 1.2))
def whistle(b, t, d, points, amp=1.0, warble=(0, 0)):
    """Hibby, a hibiscus: the hummingbird that visits it. A clear high whistle with a breath of air in it."""
    ph, s, air = 0.0, int(t * R), Band()
    for i in range(int(d * R)):
        u = i / (d * R); f = glide(points, u) * (1 + warble[1] * math.sin(2 * math.pi * warble[0] * i / R)); ph += 2 * math.pi * f / R
        b[s + i] += amp * math.sin(math.pi * u) ** .8 * (math.sin(ph) + .1 * math.sin(2 * ph) + .035 * math.sin(3 * ph) + .22 * air(random.uniform(-1, 1), f, 7))
def mwop(b, t, d, notes, mouth, amp=1.0, wob=0):
    """Perry, a plump pear: a soft, round voice. The lips open and shut around a low hum."""
    ph, s = 0.0, int(t * R)
    for i in range(int(d * R)):
        x = i / R; u = x / d; f0 = glide(notes, u) * (1 + .03 * wob * math.sin(2 * math.pi * 6.5 * x)); ph += 2 * math.pi * f0 / R
        o = glide(mouth, u); f1, f2 = 290 + 480 * o, 680 + 620 * o; y = 0.0 # o is how wide the mouth is
        for h in range(1, 17):
            q = h * f0
            if q > 4200: break
            y += h ** -.75 * (1 / (1 + ((q - f1) / 110) ** 2) + (.15 + .45 * o) / (1 + ((q - f2) / 130) ** 2) + .05 * o / (1 + ((q - 2500) / 300) ** 2)) * math.sin(h * ph)
        b[s + i] += amp * smooth(u / .12) * smooth((1 - u) / .35) * (.35 + .65 * o) * y
def grind(b, t, d, points, amp=1.0, grains=75):
    """Rocky, a rock: stone dragged over stone. Small cracks and grit over a deep growl."""
    s, n = int(t * R), int(d * R); ph = jig = 0.0; grit, body = Band(), Band()
    for i in range(n):
        u = i / n; jig += .002 * (random.uniform(-1, 1) - jig); f = glide(points, u) * (1 + 1.6 * jig); ph += 2 * math.pi * f / R
        e = math.sin(math.pi * u) ** .5; rough = .5 + .5 * math.sin(ph / 4) * math.sin(2 * math.pi * 17 * i / R)
        growl = sum(h ** -.55 * math.sin(h * ph + h * h) for h in range(1, 10))
        x = random.uniform(-1, 1)
        b[s + i] += amp * e * (.26 * growl * (.55 + .45 * rough) + rough * (.8 * grit(x, 1250, 1.3) + .7 * body(x, 430, 2)))
    for _ in range(int(d * grains * 2)):
        u = random.random(); p = s + int(u * n); f = random.uniform(420, 1500); a = amp * random.uniform(.15, .8) * math.sin(math.pi * u) ** .5
        for i in range(min(int(.03 * R), len(b) - p)):
            x = i / R; b[p + i] += a * smooth(i / 20) * math.exp(-190 * x) * (math.sin(2 * math.pi * f * x) + .5 * math.exp(-150 * x) * math.sin(2 * math.pi * f * 2.37 * x))
def squeak(b, t, d, points, amp=1.0, grip=1.0):
    """Aubrey, an eggplant: a thumb rubbed over waxy skin. It catches and slips many times a second as it slides."""
    ph, jig, s, rub = 0.0, 0.0, int(t * R), Band()
    for i in range(int(d * R)):
        u = i / (d * R); jig += .01 * (random.uniform(-1, 1) - jig)
        f = glide(points, u) * (1 + .25 * jig); ph += 2 * math.pi * f / R
        y = sum(a * math.sin(h * ph) for h, a in ((1, 1), (2, .42), (3, .3), (4, .12), (5, .08)))
        slip = 1 - .38 * grip * (.5 + .5 * math.sin(2 * math.pi * (46 + 24 * u) * i / R)) ** 2
        b[s + i] += amp * smooth(u / .1) * smooth((1 - u) / .3) * slip * (.7 * y + .5 * rub(random.uniform(-1, 1), f * 2.6, 1.6))

def splash(b, t, d, amp=1.0):
    """Water thrown up and falling back: a wide slap that darkens, then drips."""
    s, a, c = int(t * R), Band(), Band()
    for i in range(int(d * R)):
        u = i / (d * R); x = random.uniform(-1, 1)
        b[s + i] += amp * smooth(i / 90) * ((1 - u) ** 2.6 * 1.3 * a(x, 2600 - 1700 * u, .8) + .5 * math.sin(math.pi * u) ** 2 * c(x, 4200, 1.5))
def thud(b, t, amp=1.0):
    """Something heavy landing on turf, with enough of a knock to hear on a phone speaker."""
    s, ph, dirt = int(t * R), 0.0, Band()
    for i in range(int(.3 * R)):
        x = i / R; ph += 2 * math.pi * (62 + 150 * math.exp(-38 * x)) / R
        b[s + i] += amp * smooth(i / 50) * (1.1 * math.exp(-13 * x) * math.sin(ph) + .5 * math.exp(-24 * x) * math.sin(3.1 * ph) + 2.2 * math.exp(-34 * x) * dirt(random.uniform(-1, 1), 620, .9))
def shutter(b, t, amp=1.0):
    """A camera: two small clicks."""
    for at, f in ((0, 2400), (.055, 1700)):
        s, c = int((t + at) * R), Band()
        for i in range(int(.03 * R)): b[s + i] += amp * math.exp(-i / R * 190) * (2.4 * c(random.uniform(-1, 1), f, 2) + .3 * math.sin(2 * math.pi * f * .6 * i / R))
def mixed(b, make, *a): make(b, *a)

CAST = {}
def cast(kind, make, wet, **lines):
    """Each line is (length, [arguments for one sound after another])."""
    for line, (sec, parts) in lines.items(): CAST[f"{kind}-{line}"] = (make, wet, sec, parts)
def perform(name):
    make, wet, sec, parts = CAST[name]; random.seed(name); b = blank(sec)
    for p in parts: make(b, *p)
    b = room(b, wet)
    write(name, b, min(0.2 / loudness(b), 0.8 / max(abs(x) for x in b))) # all equally loud, and never clipped

cast("water", bubble, .16, hello=(.34, [(0, 420), (.10, 560), (.19, 760, 2.1, .12)]), ask=(.42, [(0, 360, 1.3, .12, .8), (.2, 480, 3.0, .2)]),
     giggle=(.5, [(.055 * i, f, 1.8, .06, .9) for i, f in enumerate([520, 800, 600, 940, 700, 1080, 820])]),
     yelp=(.34, [(0, 500, 4.0, .26), (.27, 1500, 1.5, .05, .5)]), sleepy=(.9, [(0, 300, 1.35, .2, .8), (.45, 260, 1.3, .24, .6)]))
cast("main", knock, .12, hello=(.36, [(0, 430), (.13, 560)]), ask=(.55, [(0, 400, .8), (.11, 400, .8), (.30, 690, 1)]),
     giggle=(.6, [(.07 * i, f, .9) for i, f in enumerate([470, 520, 470, 590, 520, 660])]),
     yelp=(.3, [(0, 820, 1, 24), (.045, 700, .8, 24)]), sleepy=(.9, [(0, 330, .8, 20), (.5, 290, .6, 18)]))
cast("outdoor", whistle, .2, hello=(.36, [(0, .1, [2300, 3300]), (.14, .2, [3500, 2500, 3100])]), ask=(.4, [(0, .09, [2500, 2400], .8), (.14, .24, [2400, 2600, 4000])]),
     giggle=(.56, [(.06 * i, .05, [2700 + 110 * i, 3500 + 110 * i], 1 - .06 * i) for i in range(9)]),
     yelp=(.34, [(0, .32, [2400, 4300, 3500], 1, (34, .05))]), sleepy=(.8, [(0, .32, [2300, 2000], .8), (.42, .34, [2100, 1700], .6)]))
cast("diet", mwop, .1, hello=(.4, [(0, .36, [185, 250, 215], [0, 1, .15])]), ask=(.52, [(0, .18, [200, 190], [.1, .6, .1], .8), (.22, .28, [195, 210, 310], [.1, .5, 1])]),
     giggle=(.66, [(.13 * i, .12, [f, f * .88], [.1, 1, .2], 1 - .07 * i) for i, f in enumerate([250, 275, 262, 290, 245])]),
     yelp=(.42, [(0, .4, [230, 420, 350], [.2, 1, .7], 1, 1)]), sleepy=(1.05, [(0, 1, [165, 185, 130], [0, .75, 0], .8, .5)]))
cast("reading", grind, .1, hello=(.42, [(0, .38, [115, 90])]), ask=(.56, [(0, .2, [95, 100], .8), (.26, .28, [100, 165])]),
     giggle=(.62, [(0, .13, [125, 105]), (.18, .13, [135, 110]), (.36, .2, [145, 100])]),
     yelp=(.32, [(0, .28, [130, 230, 160], 1, 130)]), sleepy=(1.1, [(0, 1.05, [85, 95, 70], .8, 34)]))
cast("photo", squeak, .14, hello=(.36, [(0, .13, [640, 900]), (.17, .17, [940, 680])]), ask=(.42, [(0, .38, [620, 580, 1120])]),
     giggle=(.54, [(0, .09, [740, 930]), (.11, .08, [920, 760], .8), (.21, .09, [790, 990]), (.32, .08, [980, 810], .8), (.42, .1, [840, 1100])]),
     yelp=(.36, [(0, .34, [720, 1450, 1250], 1, .6)]), sleepy=(1, [(0, .42, [560, 630], .7), (.5, .46, [610, 440], .55)]))

# More to say when tapped (hey, hum, chatter, trill), when tapped asleep (murmur) and when picked up (whoa).
cast("water", bubble, .16, hey=(.3, [(0, 310, 2.7, .24)]), hum=(.95, [(0, 520, 1.5, .13, .9), (.23, 660, 1.5, .13, .9), (.46, 590, 1.5, .13, .9), (.69, 790, 1.7, .2)]),
     chatter=(.72, [(0, 380, 1.4, .08), (.1, 610, 1.7, .06, .8), (.16, 450, 1.6, .07), (.32, 720, 2, .07), (.4, 520, 1.5, .07, .8), (.55, 880, 1.4, .05, .7), (.61, 620, 2.3, .1)]),
     trill=(.46, [(.05 * i, 400 * 1.2 ** i, 1.6, .055, .6 + .06 * i) for i in range(6)] + [(.32, 1150, 1.5, .12)]),
     murmur=(.95, [(0, 250, 1.25, .18, .8), (.27, 300, 1.2, .14, .55), (.62, 235, 1.2, .26, .7)]), whoa=(.5, [(0, 360, 3.2, .18), (.17, 620, 2.6, .15), (.33, 1100, .5, .15, .8)]))
cast("main", knock, .12, hey=(.35, [(0, 500, 1, 14)]), hum=(1.1, [(.19 * i, f, .9) for i, f in enumerate([430, 540, 645, 540, 720])]),
     chatter=(.9, [(t, f, a) for t, f, a in ((0, 520, 1), (.15, 440, .7), (.23, 440, .7), (.31, 480, .8), (.46, 440, .9), (.7, 560, .9), (.83, 620, 1))]),
     trill=(.55, [(.036 * i, 590 + 9 * i, .5 + .055 * i, 36) for i in range(10)]),
     murmur=(.95, [(0, 310, .7, 18), (.2, 300, .45, 18), (.62, 270, .7, 16)]), whoa=(.55, [(0, 800, 1, 26), (.07, 660, .9, 26), (.16, 540, .9, 24), (.28, 430, 1, 20)]))
cast("outdoor", whistle, .2, hey=(.24, [(0, .2, [2600, 3900, 3300])]), hum=(1, [(0, .26, [2500, 2900], .8), (.28, .24, [2900, 2650], .8), (.56, .4, [2650, 3350, 3200], 1, (11, .02))]),
     chatter=(.78, [(0, .05, [3300, 2700]), (.08, .05, [3300, 2700]), (.17, .09, [2500, 3700]), (.33, .05, [3500, 2900]), (.41, .05, [3500, 2900]), (.52, .2, [3000, 3900, 2800])]),
     trill=(.66, [(0, .62, [3800, 1900, 1800, 3000], 1, (13, .09))]),
     murmur=(.9, [(0, .2, [2150, 2000], .7), (.26, .16, [2250, 2100], .5), (.5, .36, [2050, 1650], .6)]), whoa=(.5, [(0, .42, [4700, 3600, 1700], 1, (20, .03))]))
cast("diet", mwop, .1, hey=(.28, [(0, .26, [260, 205], [.2, 1, .1])]), hum=(1.15, [(0, .3, [196, 200], [0, .25, .05], .9), (.3, .3, [247, 245], [.05, .3, .05], .9), (.6, .5, [294, 262, 247], [.05, .5, 0], 1, .6)]),
     chatter=(.86, [(0, .1, [220, 240], [.1, .9, .2]), (.13, .1, [245, 210], [.1, .7, .2], .9), (.28, .16, [205, 290], [.1, 1, .3]), (.5, .1, [270, 240], [.1, .8, .1], .9), (.63, .2, [235, 190], [.2, 1, 0])]),
     trill=(.66, [(0, .62, [190, 330, 390], [.1, .9, .4, 1, .4, 1, .3, 1, .2])]),
     murmur=(1, [(0, .34, [170, 160], [0, .4, 0], .8), (.42, .54, [155, 175, 125], [0, .6, .2, 0], .7)]), whoa=(.56, [(0, .52, [300, 440, 210], [.3, 1, 1, .3], 1, 1)]))
cast("reading", grind, .1, hey=(.24, [(0, .2, [150, 95], 1, 120)]), hum=(1.1, [(0, .3, [90, 92], .8, 30), (.34, .3, [110, 112], .85, 30), (.68, .38, [124, 98], .9, 30)]),
     chatter=(.84, [(0, .09, [120, 110]), (.13, .08, [100, 120], .9), (.28, .16, [110, 150]), (.5, .08, [140, 120], .9), (.62, .18, [130, 85])]),
     trill=(.56, [(.075 * i, .06, [95 + 13 * i, 105 + 13 * i], .65 + .06 * i, 110) for i in range(7)]),
     murmur=(1, [(0, .36, [80, 72], .8, 24), (.5, .44, [76, 88, 66], .7, 24)]), whoa=(.5, [(0, .14, [110, 200], 1, 120), (.16, .3, [220, 120], 1, 130)]))
cast("photo", squeak, .14, hey=(.22, [(0, .18, [700, 1180])]), hum=(1, [(0, .24, [660, 700], .8, .5), (.28, .24, [830, 800], .8, .5), (.56, .38, [750, 990, 940], .9, .5)]),
     chatter=(.8, [(0, .08, [900, 760]), (.11, .07, [780, 900], .9), (.24, .14, [700, 1050]), (.45, .07, [980, 860], .9), (.56, .2, [860, 1120, 700])]),
     trill=(.52, [(.07 * i, .055, [700 + 75 * i, 820 + 75 * i], .6 + .07 * i, .6) for i in range(7)]),
     murmur=(.95, [(0, .3, [580, 520], .65, .7), (.4, .5, [500, 600, 430], .55, .7)]), whoa=(.5, [(0, .15, [760, 1400]), (.17, .28, [1380, 700, 820], 1, .7)]))

# Said as a task is finished, in time with Act.steps in Acts.swift.
cast("water", mixed, .16, cheer=(1.15, [(bubble, 0, 340, .8, .12, .5), (bubble, .2, 420, 3.2, .2, .7), (splash, .6, .42, .9), (bubble, .72, 620, 1.9, .07, .6), (bubble, .84, 860, 1.9, .06, .5), (bubble, .98, 740, 2, .07, .35)]))
cast("main", mixed, .12, cheer=(1.4, [(knock, .17, 400, .8), (knock, .54, 450, .85), (knock, .91, 505, .9), (knock, 1.05, 680, 1, 16), (knock, 1.05, 1010, .5, 18)]))
cast("outdoor", mixed, .2, cheer=(1.15, [(whistle, .11 * i, .07, [2300 + 120 * i, 2900 + 120 * i], .55 + .04 * i) for i in range(7)] + [(whistle, .8, .3, [3000, 4200, 3700], 1, (22, .02))]))
cast("diet", mixed, .1, cheer=(1.1, [(mwop, 0, .14, [170, 190], [0, .4, .1], .6), (mwop, .2, .46, [210, 380, 400], [.1, .8, 1], 1, 1), (mwop, .74, .24, [330, 270], [.3, 1, .1], .9)]))
cast("reading", mixed, .1, cheer=(1.05, [(grind, .12, .4, [85, 150], .45, 40), (thud, .6, 1.6), (grind, .68, .22, [110, 80], .35, 110)]))
cast("photo", mixed, .14, cheer=(.9, [(squeak, .04, .2, [620, 1000], .8), (shutter, .4, 1.2), (squeak, .58, .1, [860, 1060], .55), (squeak, .7, .14, [1000, 1240], .6)]))

if __name__ == "__main__":
    with Pool(4) as pool:
        # Names after the command make just those, such as "hum water-hey". With none it makes everything.
        want = sys.argv[1:]
        a = None if want else pool.apply_async(app_sounds)
        pool.map(perform, [n for n in CAST if not want or n in want or n.split("-")[1] in want], 1)
        if a: a.get()
