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
