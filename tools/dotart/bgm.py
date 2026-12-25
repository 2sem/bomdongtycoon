"""Cozy 8-bit chiptune BGM loops, stdlib only.

    python3 tools/dotart/bgm.py

Generates seamless bar-aligned WAV loops into Resources/Sounds/ (mono 22050 Hz 16-bit)
matching the 3.0 dot-art aesthetic. Notes wrap modulo the loop length so there is no
click or drop at the loop seam.
"""

import math
import os
import struct
import wave

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(os.path.dirname(os.path.dirname(HERE)), "Resources", "Sounds")
RATE = 22050
PEAK = 0.26  # gentle bed that sits below SFX (PEAK 0.45)

# Pitch table (Hz)
NOTE_NAMES = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}


def hz(name):
    """Parse e.g. 'C5', 'Bb4', 'F#4' into Hz."""
    letter = name[0]
    rest = name[1:]
    semi = NOTE_NAMES[letter]
    if rest.startswith("#"):
        semi += 1
        rest = rest[1:]
    elif rest.startswith("b"):
        semi -= 1
        rest = rest[1:]
    octave = int(rest)
    midi = (octave + 1) * 12 + semi
    return 440.0 * (2.0 ** ((midi - 69) / 12.0))


def synth_note(kind, freq, dur, vol=1.0, duty=0.25, attack_s=0.012, release_s=0.06, cutoff=0.35):
    """Render one note with soft attack/release and optional 1-pole low-pass warmth."""
    n = max(1, int(round(RATE * dur)))
    out = []
    phase = 0.0
    lp = 0.0
    atk_n = max(1, int(RATE * attack_s))
    rel_n = max(1, int(RATE * min(release_s, dur * 0.5)))
    for i in range(n):
        phase += freq / RATE
        p = phase % 1.0
        if kind == "pulse":
            raw = 1.0 if p < duty else -1.0
            lp += cutoff * (raw - lp)
            v = lp
        elif kind == "triangle":
            v = 4.0 * abs(p - 0.5) - 1.0
        else:  # soft sine-like bell for warm accompaniment
            v = math.sin(2.0 * math.pi * p)
        env = 1.0
        if i < atk_n:
            env = i / atk_n
        elif i >= n - rel_n:
            env = (n - i) / rel_n
        # Slight natural decay across the note body so sustained notes breathe
        body = 1.0 - 0.25 * (i / n)
        out.append(v * vol * env * body)
    return out


def mix_loop(buf, samples, start_sec):
    """Add `samples` into `buf` at `start_sec`, wrapping seamlessly around the loop."""
    total = len(buf)
    start = int(round(start_sec * RATE)) % total
    for i, v in enumerate(samples):
        buf[(start + i) % total] += v


def render_track(bpm, bars, melody, bass, chords):
    """Render a seamless 4/4 loop of `bars` bars at `bpm`.

    melody/bass: list of (beat_offset, note_name, duration_beats)
    chords: list of (bar_index, [note_names]) played as a gentle eighth-note arpeggio.
    """
    beat = 60.0 / bpm
    total_beats = bars * 4
    total_samples = int(round(total_beats * beat * RATE))
    buf = [0.0] * total_samples

    for pos, name, dur_beats in melody:
        samples = synth_note("pulse", hz(name), dur_beats * beat * 0.92,
                             vol=0.55, duty=0.25, attack_s=0.012, release_s=0.05, cutoff=0.32)
        mix_loop(buf, samples, pos * beat)

    for pos, name, dur_beats in bass:
        samples = synth_note("triangle", hz(name), dur_beats * beat * 0.9,
                             vol=0.70, attack_s=0.010, release_s=0.05)
        mix_loop(buf, samples, pos * beat)

    for bar_idx, notes in chords:
        base_beat = bar_idx * 4.0
        for step in range(8):
            name = notes[step % len(notes)]
            samples = synth_note("sine", hz(name), 0.45 * beat,
                                 vol=0.22, attack_s=0.008, release_s=0.06)
            mix_loop(buf, samples, (base_beat + step * 0.5) * beat)

    peak = max((abs(v) for v in buf), default=1.0)
    if peak > 0:
        scale = PEAK / peak
        buf = [v * scale for v in buf]
    return buf


def build():
    tracks = {}

    # 1. Spring Walk (봄날 산책): C major, 116 BPM, 8 bars (~16.55s)
    # Progression: C | G | Am | F | C | G | F | G
    spring_melody = [
        # Bar 0 (C)
        (0.0, "E5", 1.0), (1.0, "G5", 0.5), (1.5, "A5", 0.5), (2.0, "G5", 1.0), (3.0, "E5", 1.0),
        # Bar 1 (G)
        (4.0, "D5", 1.0), (5.0, "E5", 0.5), (5.5, "G5", 0.5), (6.0, "D5", 2.0),
        # Bar 2 (Am)
        (8.0, "C5", 1.0), (9.0, "E5", 0.5), (9.5, "G5", 0.5), (10.0, "A5", 1.0), (11.0, "G5", 1.0),
        # Bar 3 (F)
        (12.0, "A5", 1.0), (13.0, "G5", 0.5), (13.5, "E5", 0.5), (14.0, "F5", 2.0),
        # Bar 4 (C)
        (16.0, "E5", 0.5), (16.5, "G5", 0.5), (17.0, "C6", 1.0), (18.0, "A5", 1.0), (19.0, "G5", 1.0),
        # Bar 5 (G)
        (20.0, "B5", 1.0), (21.0, "A5", 0.5), (21.5, "G5", 0.5), (22.0, "D5", 2.0),
        # Bar 6 (F)
        (24.0, "F5", 1.0), (25.0, "A5", 1.0), (26.0, "G5", 1.0), (27.0, "E5", 1.0),
        # Bar 7 (G -> resolves cleanly back to C)
        (28.0, "D5", 1.0), (29.0, "E5", 1.0), (30.0, "G5", 1.5), (31.5, "D5", 0.5),
    ]
    spring_bass = [
        (0.0, "C3", 1.5), (2.0, "G3", 1.5),
        (4.0, "G2", 1.5), (6.0, "D3", 1.5),
        (8.0, "A2", 1.5), (10.0, "E3", 1.5),
        (12.0, "F2", 1.5), (14.0, "C3", 1.5),
        (16.0, "C3", 1.5), (18.0, "G3", 1.5),
        (20.0, "G2", 1.5), (22.0, "D3", 1.5),
        (24.0, "F2", 1.5), (26.0, "C3", 1.5),
        (28.0, "G2", 1.5), (30.0, "B2", 1.5),
    ]
    spring_chords = [
        (0, ["C4", "E4", "G4", "E4"]),
        (1, ["B3", "D4", "G4", "D4"]),
        (2, ["C4", "E4", "A4", "E4"]),
        (3, ["C4", "F4", "A4", "F4"]),
        (4, ["C4", "E4", "G4", "E4"]),
        (5, ["B3", "D4", "G4", "D4"]),
        (6, ["C4", "F4", "A4", "F4"]),
        (7, ["B3", "D4", "G4", "D4"]),
    ]
    tracks["bgm_spring"] = render_track(116, 8, spring_melody, spring_bass, spring_chords)

    # 2. Cozy Market (저녁 장터): F major, 104 BPM, 8 bars (~18.46s)
    # Progression: F | C | Dm | Bb | F | C | Bb | C
    market_melody = [
        # Bar 0 (F)
        (0.0, "A4", 1.0), (1.0, "C5", 1.0), (2.0, "F5", 1.5), (3.5, "E5", 0.5),
        # Bar 1 (C)
        (4.0, "G5", 1.0), (5.0, "E5", 1.0), (6.0, "C5", 2.0),
        # Bar 2 (Dm)
        (8.0, "D5", 1.0), (9.0, "F5", 0.5), (9.5, "E5", 0.5), (10.0, "D5", 1.0), (11.0, "A4", 1.0),
        # Bar 3 (Bb)
        (12.0, "Bb4", 1.0), (13.0, "D5", 1.0), (14.0, "C5", 2.0),
        # Bar 4 (F)
        (16.0, "F5", 1.0), (17.0, "G5", 0.5), (17.5, "A5", 0.5), (18.0, "F5", 1.0), (19.0, "C5", 1.0),
        # Bar 5 (C)
        (20.0, "E5", 1.0), (21.0, "G5", 1.0), (22.0, "E5", 1.5), (23.5, "D5", 0.5),
        # Bar 6 (Bb)
        (24.0, "D5", 1.0), (25.0, "C5", 1.0), (26.0, "Bb4", 1.0), (27.0, "A4", 1.0),
        # Bar 7 (C -> resolves back to F)
        (28.0, "G4", 1.0), (29.0, "A4", 1.0), (30.0, "C5", 2.0),
    ]
    market_bass = [
        (0.0, "F2", 2.0), (2.0, "C3", 2.0),
        (4.0, "C3", 2.0), (6.0, "G2", 2.0),
        (8.0, "D3", 2.0), (10.0, "A2", 2.0),
        (12.0, "Bb2", 2.0), (14.0, "F2", 2.0),
        (16.0, "F2", 2.0), (18.0, "C3", 2.0),
        (20.0, "C3", 2.0), (22.0, "G2", 2.0),
        (24.0, "Bb2", 2.0), (26.0, "F2", 2.0),
        (28.0, "C3", 2.0), (30.0, "E2", 2.0),
    ]
    market_chords = [
        (0, ["F3", "A3", "C4", "A3"]),
        (1, ["E3", "G3", "C4", "G3"]),
        (2, ["F3", "A3", "D4", "A3"]),
        (3, ["F3", "Bb3", "D4", "Bb3"]),
        (4, ["F3", "A3", "C4", "A3"]),
        (5, ["E3", "G3", "C4", "G3"]),
        (6, ["F3", "Bb3", "D4", "Bb3"]),
        (7, ["E3", "G3", "C4", "G3"]),
    ]
    tracks["bgm_market"] = render_track(104, 8, market_melody, market_bass, market_chords)

    return tracks


USES = {
    "bgm_spring": "cozy daytime spring loop (C major, 116 BPM)",
    "bgm_market": "warm evening market loop (F major, 104 BPM)",
}
_built = build()
TRACKS = [(name, len(data) / RATE, USES[name]) for name, data in _built.items()]


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, data in _built.items():
        path = os.path.join(OUT, f"{name}.wav")
        with wave.open(path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(RATE)
            w.writeframes(b"".join(
                struct.pack("<h", int(max(-1.0, min(1.0, v)) * 32767)) for v in data))
        print(f"{name}.wav {len(data) / RATE:.2f}s ({os.path.getsize(path) // 1024} KB)")


if __name__ == "__main__":
    main()
