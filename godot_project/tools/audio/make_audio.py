"""Dźwięki, szum wiatru i muzyka gry - w całości syntezowane tutaj, bez
gotowych nagrań, więc nie ma żadnych licencji do pilnowania.

Użycie (z katalogu projektu; wymaga numpy i ffmpeg z libvorbis):
    python3 tools/audio/make_audio.py assets/audio

Muzyka to spokojny kujawiak w a-moll: szarpane struny grają bas i akordy na
trzy, melodię prowadzi fujarka, pod spodem cichy pad. Pogłos i ogony nut
zawijają się z końca na początek, więc pętla nie ma słyszalnego szwu.
"""
import os
import subprocess
import sys

import numpy as np

SR = 44100
rng = np.random.default_rng(7)
out_dir = sys.argv[1]


def save(name, x, peak=0.8, quality=3):
    x = np.asarray(x, dtype=np.float64)
    x = x / np.max(np.abs(x)) * peak
    channels = 1 if x.ndim == 1 else 2
    data = (x.T if channels == 2 else x).astype("<f4").tobytes()
    subprocess.run(
        ["ffmpeg", "-y", "-loglevel", "error", "-f", "f32le", "-ar", str(SR), "-ac", str(channels), "-i", "-",
         "-map_metadata", "-1", "-c:a", "libvorbis", "-q:a", str(quality), os.path.join(out_dir, name + ".ogg")],
        input=data, check=True)


def t(seconds):
    return np.arange(int(seconds * SR)) / SR


def decay(seconds, tau):
    return np.exp(-t(seconds) / tau)


def band(x, low, high):
    """Miękki filtr pasmowy w dziedzinie częstotliwości (sygnał kołowy)."""
    f = np.fft.rfftfreq(len(x), 1 / SR)
    gain = 1 / (1 + (low / np.maximum(f, 1e-3)) ** 4) / (1 + (f / high) ** 4)
    return np.fft.irfft(np.fft.rfft(x) * gain, len(x))


def noise(seconds, low, high):
    x = band(rng.standard_normal(int(seconds * SR)), low, high)
    return x / np.max(np.abs(x))


def mix(length, *parts):
    y = np.zeros(int(length * SR))
    for start, x in parts:
        i = int(start * SR)
        x = x[: len(y) - i]
        y[i:i + len(x)] += x
    fade = int(0.01 * SR)
    y[-fade:] *= np.linspace(1, 0, fade)
    return y


def knock(freq, tau=0.05, length=0.25, bend=0.5):
    """Stuknięcie w drewno: szybko opadający ton i trochę trzasku."""
    x = t(length)
    phase = 2 * np.pi * freq * (x + bend * 0.02 * (1 - np.exp(-x / 0.02)))
    body = np.sin(phase) * np.exp(-x / tau) + 0.35 * np.sin(2.76 * phase) * np.exp(-x / (tau * 0.4))
    return body + 0.35 * noise(length, 900, 5000) * np.exp(-x / 0.006)


def bell(freq, tau=0.6, length=1.6):
    x = t(length)
    return sum(a * np.sin(2 * np.pi * freq * r * x) * np.exp(-x / (tau * d))
               for r, a, d in ((1, 1, 1), (2.0, 0.5, 0.7), (3.01, 0.25, 0.45), (5.4, 0.12, 0.2)))


def pluck(freq, seconds, bright=0.5, damp=0.996):
    """Szarpana struna (Karplus-Strong), dostrojona filtrem ułamkowym."""
    period = SR / freq - 0.5
    n = int(period)
    frac = period - n
    buf = band(rng.uniform(-1, 1, max(n, 8)), 1, 900 + 7000 * bright) if n > 8 else rng.uniform(-1, 1, n)
    y = np.zeros(int(seconds * SR) + n + 2)
    y[1:n + 1] = buf[:n]
    # Blokami po n próbek - w obrębie bloku nic nie zależy od siebie nawzajem.
    i = n + 2
    while i < len(y):
        k = min(n - 1, len(y) - i)
        a = y[i - n:i - n + k]
        b = y[i - n - 1:i - n - 1 + k]
        c = y[i - n - 2:i - n - 2 + k] if i - n - 2 >= 0 else np.zeros(k)
        delayed = (1 - frac) * a + frac * b
        delayed2 = (1 - frac) * b + frac * c
        y[i:i + k] = damp * 0.5 * (delayed + delayed2)
        i += k
    y = y[n + 2:][: int(seconds * SR)]
    y = y / (np.max(np.abs(y)) + 1e-9)
    fade = min(len(y), int(0.03 * SR))
    y[-fade:] *= np.linspace(1, 0, fade)
    return y


def flute(freq, seconds, volume=1.0):
    x = t(seconds + 0.12)
    vibrato = 0.004 * np.sin(2 * np.pi * 4.8 * x) * np.clip((x - 0.25) / 0.4, 0, 1)
    phase = 2 * np.pi * np.cumsum(freq * (1 + vibrato)) / SR
    tone = np.sin(phase) + 0.28 * np.sin(2 * phase) + 0.10 * np.sin(3 * phase) + 0.03 * np.sin(4 * phase)
    env = np.minimum(x / 0.07, 1) * np.clip((seconds + 0.12 - x) / 0.14, 0, 1) * (0.82 + 0.18 * np.exp(-x / 0.5))
    breath = noise(seconds + 0.12, freq * 0.9, freq * 3) * 0.05
    return (tone + breath) * env * volume


# --- Efekty ---------------------------------------------------------------------
def coin(freq):
    return bell(freq, 0.09, 0.35) + 0.6 * bell(freq * 1.53, 0.06, 0.35)


A = 440.0
save("click", mix(0.12, (0, knock(620, 0.018, 0.12))), 0.45)
save("step", mix(0.16, (0, knock(230, 0.03, 0.16)), (0, 0.3 * noise(0.16, 300, 1800) * decay(0.16, 0.02))), 0.5)
save("annex", mix(0.95, (0, 1.2 * knock(150, 0.07)), (0.05, 0.4 * noise(0.35, 500, 3500) * np.hanning(int(0.35 * SR))),
                  (0.12, 0.45 * pluck(A * 0.75, 0.8)), (0.22, 0.5 * pluck(A * 1.125, 0.7))), 0.7)
save("repair", mix(0.75, *[(d, v * (knock(1180, 0.05, 0.3) + 0.5 * bell(2350, 0.05, 0.3)))
                          for d, v in ((0, 0.8), (0.2, 1.0), (0.4, 0.9))]), 0.55)
save("harvest", mix(0.95, (0, knock(310, 0.05)), (0.27, 1.1 * knock(290, 0.05)),
                    (0.5, 0.5 * noise(0.42, 200, 2200) * np.hanning(int(0.42 * SR)) ** 0.7), (0.72, 0.9 * knock(110, 0.07, 0.2))), 0.7)
save("coins", mix(0.6, (0, coin(2100)), (0.07, 0.8 * coin(2500)), (0.15, 0.9 * coin(1900)), (0.21, 0.6 * coin(2800))), 0.45)
save("unlock", mix(1.7, *[(0.11 * i, v * (pluck(f, 1.2, 0.7) + 0.5 * bell(f * 2, 0.35, 1.2)))
                         for i, (f, v) in enumerate(((A, 0.8), (A * 1.25, 0.8), (A * 1.5, 0.9), (A * 2, 1.0)))]), 0.65)
save("notify", mix(1.2, (0, bell(784, 0.35, 1.0)), (0.16, 0.9 * bell(1046.5, 0.4, 1.0))), 0.45)
save("round_end", mix(2.4, (0, bell(294, 0.8, 2.4)), (0, 0.5 * bell(440, 0.7, 2.4)), (0, 0.6 * knock(98, 0.12))), 0.6)
save("takeover", mix(0.9, (0, knock(130, 0.1)), (0.02, 0.6 * bell(1650, 0.18, 0.6) + 0.5 * bell(2230, 0.12, 0.6)),
                     (0.24, 0.5 * bell(1420, 0.22, 0.6) + 0.4 * noise(0.6, 2500, 8000) * decay(0.6, 0.05)), (0.24, knock(105, 0.12))), 0.65)
save("extinguish", noise(0.9, 1500, 9000) * decay(0.9, 0.22) * np.minimum(t(0.9) / 0.03, 1), 0.4)
save("error", mix(0.4, (0, knock(190, 0.06)), (0.13, 1.1 * knock(150, 0.07))), 0.55)


# --- Wiatr: 24 s, kołowo -----------------------------------------------------------
def wind():
    length = 24.0
    n = int(length * SR)
    x = np.arange(n) / n * 2 * np.pi
    channels = []
    for side in range(2):
        low = noise(length, 90, 420)
        high = noise(length, 500, 1100)
        swell = 0.55 + 0.3 * np.sin(x * 2 + side * 0.5) + 0.15 * np.sin(x * 5 + 1.3)
        gust = np.clip(np.sin(x * 3 + 0.4 + side * 0.3), 0, 1) ** 3
        channels.append(low * swell + 0.5 * high * gust)
    return np.array(channels)


save("wind", wind(), 0.5, 1)

# --- Muzyka --------------------------------------------------------------------------
BEAT = 60 / 92.0
BAR = 3 * BEAT
NOTE = {n: i for i, n in enumerate(("C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"))}


def hz(name):
    return 440.0 * 2 ** ((NOTE[name[:-1]] + 12 * (int(name[-1]) + 1) - 69) / 12)


CHORDS = {
    "Am": ("A2", "E3", "A3", "C4"), "Dm": ("D3", "D3", "F3", "A3"), "E": ("E2", "E3", "G#3", "B3"),
    "C": ("C3", "E3", "G3", "C4"), "G": ("G2", "D3", "G3", "B3"), "F": ("F2", "F3", "A3", "C4"),
    "Em": ("E2", "E3", "G3", "B3"),
}
# Takt: akord i melodia (nuta, długość w ćwierćnutach; "-" to pauza).
PART_A = [
    ("Am", "E5 1 A4 1 C5 1"), ("Dm", "D5 1.5 C5 .5 A4 1"), ("G", "B4 1 D5 1 G5 1"), ("C", "E5 3"),
    ("F", "F5 1 E5 1 C5 1"), ("Am", "E5 1.5 C5 .5 A4 1"), ("E", "B4 1 C5 1 G#4 1"), ("Am", "A4 2 - 1"),
]
PART_A2 = PART_A[:4] + [
    ("F", "A5 1 G5 1 F5 1"), ("Am", "E5 1.5 D5 .5 C5 1"), ("E", "B4 1 D5 1 G#4 1"), ("Am", "A4 3"),
]
PART_B = [
    ("C", "G5 1 E5 1 G5 1"), ("G", "F5 1 D5 2"), ("Am", "E5 1 C5 1 E5 1"), ("Em", "D5 1 B4 2"),
    ("F", "C5 1 A4 1 C5 1"), ("C", "E5 1.5 F5 .5 G5 1"), ("Dm", "F5 1 E5 1 D5 1"), ("E", "E5 2 - 1"),
]
REST = [(c, "- 3") for c in ("Am", "F", "C", "G", "Am", "Dm", "E", "Am")]
SONG = REST[:4] + PART_A + PART_A2 + PART_B + PART_A2 + REST + PART_B + PART_A
TOTAL = len(SONG) * BAR
N = int(round(TOTAL * SR))


def add(track, start, x, volume):
    """Dodaje nutę, zawijając ogon wychodzący za koniec pętli na początek."""
    index = (int(start * SR) + np.arange(len(x))) % N
    np.add.at(track, index, x * volume)


strings, melody, pad = np.zeros(N), np.zeros(N), np.zeros(N)
for bar, (chord, line) in enumerate(SONG):
    start = bar * BAR
    bass, *notes = CHORDS[chord]
    add(strings, start, pluck(hz(bass), 2.2, 0.25), 0.75)
    solo = line == "- 3"
    for beat in (1, 2):
        for i, n in enumerate(notes):
            at = start + beat * BEAT + 0.018 * i + rng.uniform(0, 0.012)
            add(strings, at, pluck(hz(n), 1.3, 0.4), 0.22 * (1.0 if beat == 1 else 0.8))
    if solo:  # w przygrywkach akord rozkłada się na arpeggio
        for i, n in enumerate((0, 1, 2, 1, 2, 0)):
            add(strings, start + i * BEAT / 2 + rng.uniform(0, 0.01), pluck(hz(notes[n]) * 2, 1.6, 0.6), 0.34)
    length = t(BAR + 1.2)
    env = np.clip(length / 0.9, 0, 1) * np.clip((BAR + 1.2 - length) / 1.2, 0, 1)
    for n in notes:
        f = hz(n)
        add(pad, start, sum(np.sin(2 * np.pi * f * d * length + p) for d, p in ((0.997, 0), (1.003, 2))) * env, 0.055)
    at, tokens = start, line.split()
    for name, beats in zip(tokens[::2], tokens[1::2]):
        beats = float(beats)
        if name != "-":
            add(melody, at + rng.uniform(0, 0.012), flute(hz(name), beats * BEAT * 0.94), 0.24)
            add(strings, at, pluck(hz(name), 1.4, 0.55), 0.15)
        at += beats * BEAT


def reverb(x, seconds=2.2, seed=0):
    r = np.random.default_rng(seed)
    tail = r.standard_normal(int(seconds * SR)) * np.exp(-t(seconds) / (seconds / 5))
    tail = band(tail, 200, 4500)
    tail /= np.sqrt(np.sum(tail ** 2))
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(tail, N), N)


dry = strings + melody + pad
send = 0.5 * strings + 0.9 * melody + pad
music = np.array([
    dry + 0.12 * strings + 0.3 * reverb(send, seed=1),
    dry - 0.12 * strings + 0.3 * reverb(send, seed=2),
])
save("music", music, 0.75, 2)
print("muzyka: %.1f s, %d taktów" % (TOTAL, len(SONG)))

# Nowa wiadomość na czacie. Na końcu, żeby nie zmienić szumu w dźwiękach powyżej.
save("message", mix(0.3, (0, knock(900, 0.03, 0.16, -0.25)), (0.075, 0.9 * knock(1250, 0.035, 0.2, -0.2))), 0.4)
