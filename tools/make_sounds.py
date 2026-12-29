#!/usr/bin/env python3
"""Erzeugt alle Geräusche und Musikstücke aus Rechenvorschriften.

Aufruf: tools/make_sounds.py   (braucht Python 3 mit numpy und ffmpeg mit libvorbis)
Ergebnis: assets/sounds/*.ogg. Gleicher Code ergibt gleiche Klänge.
"""
import pathlib
import subprocess
import wave

import numpy as np

RATE = 32000
TARGET = pathlib.Path(__file__).resolve().parent.parent / "assets" / "sounds"
random = np.random.default_rng(7)


# --- Bausteine ---------------------------------------------------------------

def span(seconds):
    return np.arange(int(seconds * RATE)) / RATE


def fade(time, attack, decay):
    return np.minimum(time / max(attack, 1e-4), 1.0) * np.exp(-time / decay)


def noise(seconds, low, high, slope=1.0):
    """Rauschen im Band low..high Hz mit weichen Flanken."""
    count = int(seconds * RATE)
    spectrum = np.fft.rfft(random.standard_normal(count))
    pitch = np.maximum(np.fft.rfftfreq(count, 1 / RATE), 1.0)
    shape = 1 / (1 + (low / pitch) ** 4) / (1 + (pitch / high) ** 4) * (pitch / low) ** (1 - slope)
    result = np.fft.irfft(spectrum * shape, count)
    return result / (np.abs(result).max() + 1e-9)


def ring(seconds, partials):
    """Schwingender Körper: (Frequenz, Lautstärke, Abklingzeit) je Teilton."""
    time = span(seconds)
    return sum(loud * np.sin(2 * np.pi * pitch * time) * np.exp(-time / decay) for pitch, loud, decay in partials)


def mix(seconds, *layers):
    """layers: (Beginn in Sekunden, Lautstärke, Klang)"""
    result = np.zeros(int(seconds * RATE))
    for start, loud, sound in layers:
        at = int(start * RATE)
        length = min(len(sound), len(result) - at)
        if length > 0:
            result[at:at + length] += loud * sound[:length]
    return result


def level(sound, peak):
    ends = np.minimum(1.0, np.arange(len(sound))[::-1] / (0.01 * RATE))
    sound = sound * ends if sound.ndim == 1 else sound * ends[:, None]
    return sound / (np.abs(sound).max() + 1e-9) * peak


def seamless(sound, overlap):
    """Blendet das Ende in den Anfang, damit die Schleife nicht knackt."""
    count = int(overlap * RATE)
    rise = np.sin(np.linspace(0, np.pi / 2, count)) if sound.ndim == 1 else np.sin(np.linspace(0, np.pi / 2, count))[:, None]
    fall = rise[::-1]
    body = sound[:-count].copy()
    body[:count] = body[:count] * rise + sound[-count:] * fall
    return body


def save(name, sound, quality=3):
    TARGET.mkdir(parents=True, exist_ok=True)
    raw = TARGET / (name + ".wav")
    with wave.open(str(raw), "wb") as file:
        file.setnchannels(1 if sound.ndim == 1 else 2)
        file.setsampwidth(2)
        file.setframerate(RATE)
        file.writeframes((np.clip(sound, -1, 1) * 32767).astype("<i2").tobytes())
    subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", str(raw), "-map_metadata", "-1", "-fflags", "+bitexact",
                    "-flags:a", "+bitexact", "-c:a", "libvorbis", "-q:a", str(quality), str(TARGET / (name + ".ogg"))], check=True)
    raw.unlink()


# --- Arbeit und Kampf --------------------------------------------------------

def knock(pitch, hardness=1.0, length=0.28):
    """Schlag auf Holz: dumpfer Körper, heller Anschlag."""
    time = span(length)
    body = ring(length, [(pitch, 1.0, 0.045), (pitch * 1.83, 0.5, 0.030), (pitch * 2.71, 0.25, 0.018)])
    return body + hardness * 0.6 * noise(length, 900, 4500) * fade(time, 0.001, 0.012)


def clink(pitch, decay=0.16, length=0.5):
    """Metall auf Stein oder Metall mit unharmonischen Teiltönen."""
    time = span(length)
    partials = [(pitch, 1.0, decay), (pitch * 1.51, 0.7, decay * 0.8), (pitch * 2.27, 0.5, decay * 0.5), (pitch * 3.41, 0.35, decay * 0.35)]
    return ring(length, partials) + 0.7 * noise(length, 1800, 9000) * fade(time, 0.001, 0.008)


def splash(length=0.7):
    time = span(length)
    drops = mix(length, *[(random.uniform(0.05, 0.4), random.uniform(0.1, 0.35), drop(random.uniform(500, 1300))) for _ in range(9)])
    return noise(length, 400, 3500) * fade(time, 0.02, 0.13) + drops


def drop(pitch):
    time = span(0.09)
    return np.sin(2 * np.pi * pitch * (time + 3.0 * time ** 2)) * fade(time, 0.003, 0.022)


def swish(length, low, high):
    time = span(length)
    return noise(length, low, high) * np.sin(np.pi * np.minimum(time / length, 1.0)) ** 3


def saw():
    strokes = []
    for i in range(4):
        time = span(0.24)
        teeth = 0.55 + 0.45 * np.sign(np.sin(2 * np.pi * (70 + 14 * (i % 2)) * time))
        strokes.append((i * 0.27, 1.0 if i % 2 == 0 else 0.7, noise(0.24, 700, 4200) * teeth * np.sin(np.pi * time / 0.24)))
    return mix(1.15, *strokes)


def tree_falls():
    cracks = [(0.05 * i + random.uniform(0, 0.05), random.uniform(0.3, 0.8), knock(random.uniform(300, 700), 1.5, 0.15)) for i in range(9)]
    return mix(1.9, *cracks, (0.45, 0.8, noise(1.0, 300, 3500) * fade(span(1.0), 0.35, 0.3)), (1.05, 1.6, ring(0.7, [(62, 1, 0.16), (95, 0.6, 0.1)])),
               (1.05, 0.7, noise(0.6, 150, 1500) * fade(span(0.6), 0.004, 0.12)))


def bow():
    return mix(0.6, (0, 0.8, ring(0.3, [(150, 1, 0.05), (302, 0.6, 0.04), (455, 0.3, 0.03)])), (0.03, 0.5, swish(0.3, 900, 5000)))


def fire():
    time = span(1.1)
    roar = noise(1.1, 120, 900) * np.sin(np.pi * time / 1.1)
    return mix(1.1, (0, 1.0, roar), *[(random.uniform(0.1, 0.9), random.uniform(0.2, 0.6), noise(0.03, 1500, 7000) * fade(span(0.03), 0.001, 0.006)) for _ in range(14)])


# --- Oberfläche und Meldungen ------------------------------------------------

def bell(pitch, decay=0.5, length=1.4):
    return ring(length, [(pitch, 1.0, decay), (pitch * 2.0, 0.45, decay * 0.6), (pitch * 3.01, 0.22, decay * 0.35), (pitch * 4.17, 0.1, decay * 0.2)])


def horn(pitch, length):
    """Signalhorn: Obertöne öffnen sich mit dem Anblasen."""
    time = span(length)
    vibrato = 1 + 0.004 * np.sin(2 * np.pi * 5.2 * time) * np.minimum(time / 0.4, 1)
    phase = 2 * np.pi * np.cumsum(pitch * vibrato) / RATE
    blow = np.minimum(time / 0.07, 1) * np.minimum((length - time) / 0.12, 1)
    return sum(np.sin(n * phase) * 0.8 ** n * np.clip(blow, 0, 1) ** (1 + 0.35 * n) for n in range(1, 9))


def fanfare():
    notes = [(0.0, 294, 0.28), (0.30, 370, 0.28), (0.60, 440, 0.28), (0.90, 587, 0.55), (1.50, 494, 0.28), (1.80, 587, 1.5)]
    layers = [(start, 0.8, horn(pitch, length)) for start, pitch, length in notes]
    layers += [(1.80, 0.5, horn(440, 1.5)), (1.80, 0.5, horn(370, 1.5)), (1.80, 0.4, horn(147, 1.5))]
    return room(mix(4.0, *layers), 0.35)


def lament():
    notes = [(0.0, 294, 0.7), (0.75, 262, 0.7), (1.5, 233, 0.7), (2.25, 220, 1.7)]
    return room(mix(4.6, *[(s, 0.7, horn(p * 0.5, l)) for s, p, l in notes], (2.25, 0.4, horn(147, 1.7))), 0.4)


# --- Umgebung ----------------------------------------------------------------

def bird(kind):
    """Kurze Rufe aus gleitenden Tönen; drei erfundene Arten."""
    if kind == 0:
        parts = [(0.13 * i, 0.09, 3300 + 500 * (i % 2), 700) for i in range(4)]
    elif kind == 1:
        parts = [(0.0, 0.22, 2500, -500), (0.30, 0.16, 3000, 300), (0.50, 0.30, 2700, -900)]
    else:
        parts = [(0.07 * i, 0.05, 4300 - 130 * i, 300) for i in range(9)]
    layers = []
    for start, length, pitch, glide in parts:
        time = span(length)
        curve = pitch + glide * time / length
        layers.append((start, 1.0, np.sin(2 * np.pi * np.cumsum(curve) / RATE) * np.sin(np.pi * time / length) ** 2))
    return mix(0.95, *layers)


def meadow():
    length = 27.0
    time = span(length)
    wind = np.zeros((len(time), 2))
    for side in range(2):
        gust = 0.55 + 0.45 * np.interp(time, np.linspace(0, length, 14), random.uniform(0, 1, 14))
        wind[:, side] = noise(length, 160, 700) * gust * 0.30
    for _ in range(26):
        call = bird(int(random.integers(3))) * random.uniform(0.03, 0.13)
        at, pan = int(random.uniform(0.5, length - 2.5) * RATE), random.uniform(0.15, 0.85)
        wind[at:at + len(call), 0] += call * (1 - pan)
        wind[at:at + len(call), 1] += call * pan
    return seamless(wind, 2.0)


def surf():
    length = 22.0
    time = span(length)
    result = np.zeros((len(time), 2))
    for side in range(2):
        swell = sum(np.sin(2 * np.pi * time / period + shift) for period, shift in [(6.7, side * 0.7), (4.4, 1.0 + side), (9.8, 2.0)])
        result[:, side] = noise(length, 180, 900) * (0.45 + 0.13 * swell) + noise(length, 1200, 5000) * np.clip(0.10 + 0.12 * swell, 0, 1) ** 1.5
    return seamless(result, 2.0)


# --- Musik -------------------------------------------------------------------

NAMES = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "h": 11}


def pitch_of(note):
    """Deutsche Notennamen mit Oktave: a4 = 440 Hz, # erhöht, b erniedrigt."""
    step = NAMES[note[0]] + 12 * int(note[-1]) + note.count("#") - note[1:].count("b")
    return 440.0 * 2 ** ((step - 57) / 12)


def pluck(pitch, length, softness=0.5):
    """Gezupfte Saite aus abklingenden, leicht verstimmten Teiltönen."""
    time = span(length)
    result = np.zeros(len(time))
    for n in range(1, 13):
        partial = pitch * n * np.sqrt(1 + 0.00012 * n * n)
        if partial > 9000:
            break
        loud = np.sin(np.pi * n * 0.19) / n ** (1.0 + softness)
        result += loud * np.sin(2 * np.pi * partial * time) * np.exp(-time * (0.9 + 0.55 * n) * (pitch / 260) ** 0.4)
    return result * np.minimum(time / 0.003, 1) + 0.03 * noise(length, 1200, 5000) * fade(time, 0.001, 0.01)


def flute(pitch, length):
    time = span(length)
    vibrato = 1 + 0.005 * np.sin(2 * np.pi * 4.8 * time) * np.clip((time - 0.15) / 0.4, 0, 1)
    phase = 2 * np.pi * np.cumsum(pitch * vibrato) / RATE
    breath = np.clip(np.minimum(time / 0.06, (length - time) / 0.09), 0, 1)
    tone = np.sin(phase) + 0.22 * np.sin(2 * phase) + 0.10 * np.sin(3 * phase)
    return (tone + 0.05 * noise(length, pitch, pitch * 4)) * breath


def drone(pitch, length):
    """Weicher Streicherteppich."""
    time = span(length)
    swell = np.clip(np.minimum(time / 1.1, (length - time) / 1.1), 0, 1)
    voices = [sum(np.sin(2 * np.pi * pitch * detune * n * time + n) / n ** 1.8 for n in range(1, 7)) for detune in (0.997, 1.0, 1.0035)]
    return sum(voices) / 3 * swell


def drum(length=0.4):
    time = span(length)
    return np.sin(2 * np.pi * (85 * time + 1.6 * (1 - np.exp(-time * 30)))) * np.exp(-time / 0.09) + 0.15 * noise(length, 300, 1500) * fade(time, 0.001, 0.02)


def room(sound, wet):
    """Nachhall durch Faltung mit abklingendem Rauschen, je Seite anders."""
    tail = 1.6
    left_right = []
    dry = sound if sound.ndim == 2 else np.stack([sound, sound], axis=1)
    for side in range(2):
        echo = noise(tail, 200, 3200) * np.exp(-span(tail) / 0.42)
        echo /= np.sqrt((echo ** 2).sum())
        count = len(dry) + len(echo)
        both = np.fft.irfft(np.fft.rfft(dry[:, side], count) * np.fft.rfft(echo, count), count)[:len(dry)]
        left_right.append(dry[:, side] + wet * both)
    return np.stack(left_right, axis=1)


def piece(beat, bars, meter, chords, melody, lute, bass_drum, melody_voice, pad=0.10, tail=3.0):
    """chords: je Takt ein Akkord (Bass zuerst). melody: (Note oder -, Schläge).
    lute: Muster aus (Schlag, Nummer des Akkordtons)."""
    length = bars * meter * beat + tail
    out = np.zeros((int(length * RATE), 2))

    def put(start, loud, pan, sound):
        at = int(start * RATE)
        size = min(len(sound), len(out) - at)
        if size > 0:
            out[at:at + size, 0] += loud * np.cos(pan * np.pi / 2) * sound[:size]
            out[at:at + size, 1] += loud * np.sin(pan * np.pi / 2) * sound[:size]

    for bar in range(bars):
        chord = [pitch_of(note) for note in chords[bar % len(chords)].split()]
        begin = bar * meter * beat
        put(begin, 0.50, 0.5, pluck(chord[0], meter * beat * 1.3, 0.9))
        for number, pitch in enumerate(chord[1:3]):
            put(begin, pad, 0.25 + 0.5 * number, drone(pitch, meter * beat + 1.0))
        for at, which in lute:
            tone = chord[1 + which % (len(chord) - 1)] * (2 if which >= len(chord) - 1 else 1)
            put(begin + at * beat + random.uniform(0, 0.012), 0.26 * random.uniform(0.85, 1.1), 0.36, pluck(tone, 1.6))
        for at in bass_drum:
            if bar >= 4:
                put(begin + at * beat, 0.22, 0.55, drum())
    now = 0.0
    for note, beats in melody:
        if note != "-" and now < bars * meter:
            put(now * beat, 0.24, 0.62, melody_voice(pitch_of(note), beats * beat * 0.97 + (1.2 if melody_voice is pluck else 0.0)))
        now += beats
    return level(room(out, 0.30), 0.80)


def tune(text):
    """'a4:1.5 h4:0.5 -:2' wird zu Noten mit Schlagzahl."""
    return [(part.split(":")[0], float(part.split(":")[1])) for part in text.split()]


def morning():
    chords = ["d2 a3 d4 f4", "c2 g3 c4 e4", "d2 a3 d4 f4", "a2 a3 c4 e4", "f2 a3 c4 f4", "c2 g3 c4 e4", "g2 g3 h3 d4", "d2 a3 d4 f4"]
    first = "-:4 -:4 -:4 -:4 -:4 -:4 -:4 -:4 a4:1.5 h4:0.5 c5:1 a4:1 g4:1.5 e4:0.5 g4:2 a4:1 d5:1.5 c5:0.5 h4:1 a4:3 -:1 "
    second = "c5:1.5 h4:0.5 a4:1 c5:1 g4:1 e4:1 g4:1 a4:1 h4:1.5 a4:0.5 g4:1 h4:1 a4:3 -:1 "
    third = "f5:1 e5:0.5 d5:0.5 c5:1 d5:1 e5:1.5 d5:0.5 c5:1 g4:1 a4:1 d5:1 e5:1 f5:1 e5:3 -:1 "
    fourth = "a4:1 c5:1 f5:1 e5:0.5 d5:0.5 c5:1.5 h4:0.5 c5:1 e5:1 d5:1 h4:1 g4:1 a4:0.5 h4:0.5 a4:4 "
    return piece(0.62, 40, 4, chords, tune(first + second + third + fourth + "-:4 -:4 -:4 -:4 -:4 -:4 -:4 -:4 " + third + second), [(0, 0), (0.5, 1), (1, 2), (1.5, 1), (2, 3), (2.5, 2), (3, 1), (3.5, 2)], [], flute)


def craft():
    chords = ["g2 h3 d4 g4", "c2 g3 c4 e4", "g2 h3 d4 g4", "d2 a3 d4 f#4", "e2 g3 h3 e4", "c2 g3 c4 e4", "d2 a3 d4 f#4", "g2 h3 d4 g4"]
    first = "g5:2 d5:1 h4:2 d5:1 e5:2 c5:1 g4:3 h4:1 c5:1 d5:1 g5:2 d5:1 f#5:2 e5:1 d5:3 " \
        "e5:1 f#5:1 g5:1 h5:2 g5:1 e5:2 d5:1 c5:3 d5:1 e5:1 f#5:1 a5:2 f#5:1 g5:5 -:1 "
    second = "h4:1 d5:1 g5:1 h5:2 a5:1 g5:2 e5:1 c5:3 d5:1 h4:1 d5:1 g5:3 a5:2 f#5:1 d5:3 " \
        "g5:2 f#5:1 e5:2 h4:1 c5:1 d5:1 e5:1 g5:3 f#5:2 e5:1 d5:2 a4:1 g4:5 -:1 "
    return piece(0.27, 56, 6, chords, tune("-:48 " + first + second + "-:48 " + second + first + second), [(0, 0), (1, 1), (2, 2), (3, 3), (4, 2), (5, 1)], [0, 3], pluck, 0.07)


def mist():
    chords = ["a2 e3 a3 c4", "f2 a3 c4 e4", "g2 h3 d4 g4", "e2 e3 g3 h3", "a2 e3 a3 c4", "d2 a3 d4 f4", "e2 e3 g#3 h3", "a2 e3 a3 c4"]
    first = "-:12 -:12 e4:2 a4:1 c5:3 h4:2 g4:1 e4:3 a4:1 h4:1 c5:1 d5:2 f5:1 e5:3 -:3 "
    second = "c5:2 e5:1 a4:3 h4:1 a4:1 g4:1 e4:3 c5:2 a4:1 f4:2 a4:1 g#4:3 a4:3 "
    third = "e5:2 d5:1 c5:3 d5:2 h4:1 g4:3 a4:1 c5:1 e5:1 f5:2 d5:1 e5:2 h4:1 a4:3 "
    return piece(0.78, 56, 3, chords, tune(first + second + third + "-:24 " + second + third), [(0, 0), (0.5, 1), (1, 2), (2, 1)], [], flute, 0.14)


def main():
    random_sounds = {
        "faellen_1": lambda: level(knock(210, 1.2), 0.8), "faellen_2": lambda: level(knock(185, 1.0), 0.8),
        "baum_faellt": lambda: level(tree_falls(), 0.8),
        "haemmern_1": lambda: level(knock(420, 1.0, 0.2), 0.7), "haemmern_2": lambda: level(knock(470, 1.0, 0.2), 0.7),
        "saegen": lambda: level(saw(), 0.55),
        "picken_1": lambda: level(clink(1250, 0.07), 0.6), "picken_2": lambda: level(clink(1130, 0.06), 0.6),
        "graben": lambda: level(swish(0.32, 300, 2400) + 0.5 * mix(0.32, (0.16, 1, knock(120, 0.6, 0.15))), 0.55),
        "angeln": lambda: level(splash(), 0.5), "jagen": lambda: level(bow(), 0.6),
        "ernten": lambda: level(mix(0.75, (0, 1, swish(0.34, 1500, 7000)), (0.38, 0.8, swish(0.34, 1300, 6500))), 0.4),
        "schmieden": lambda: level(mix(1.3, (0, 1, clink(1720, 0.3, 0.9)), (0.36, 0.5, clink(1740, 0.2, 0.6)), (0.62, 0.9, clink(1700, 0.25, 0.65))), 0.5),
        "feuer": lambda: level(fire(), 0.5),
        "schwerter_1": lambda: level(clink(2150, 0.22, 0.6), 0.6), "schwerter_2": lambda: level(clink(1890, 0.26, 0.6) + 0.4 * mix(0.6, (0.06, 1, clink(2600, 0.1, 0.4))), 0.6),
        "klick": lambda: level(knock(900, 0.4, 0.07), 0.45),
        "setzen": lambda: level(mix(0.35, (0, 1, knock(260, 0.8)), (0.07, 0.5, knock(340, 0.5, 0.2))), 0.6),
        "verboten": lambda: level(mix(0.35, (0, 1, ring(0.16, [(190, 1, 0.05), (201, 0.8, 0.05)])), (0.13, 1, ring(0.2, [(150, 1, 0.06), (159, 0.8, 0.06)]))), 0.5),
        "meldung": lambda: level(mix(1.6, (0, 1, bell(659)), (0.13, 0.8, bell(880))), 0.4),
        "warnung": lambda: level(mix(1.4, (0, 1, bell(440, 0.3)), (0.16, 1, bell(370, 0.35))), 0.4),
        "alarm": lambda: level(room(mix(2.2, (0, 1, horn(220, 0.45)), (0.5, 1, horn(294, 0.9))), 0.3), 0.6),
        "sieg": lambda: level(fanfare(), 0.75), "niederlage": lambda: level(lament(), 0.7),
        "wiese": lambda: level(meadow(), 0.45), "brandung": lambda: level(surf(), 0.5),
        "musik_morgen": morning, "musik_handwerk": craft, "musik_nebel": mist,
    }
    for name, make in random_sounds.items():
        sound = make()
        save(name, sound, 2 if name.startswith("musik") or name in ("wiese", "brandung") else 3)
        print(f"{name}: {len(sound) / RATE:.1f} s, Spitze {np.abs(sound).max():.2f}, mittel {np.sqrt((sound ** 2).mean()):.3f}")


if __name__ == "__main__":
    main()
