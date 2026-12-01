"""Generates Pling's original notification sounds as 44.1 kHz WAV files."""

import math
import random
import struct
import sys
import wave
from pathlib import Path

RATE = 44100


def silence(seconds):
    return [0.0] * int(RATE * seconds)


def mix(buffer, start, samples):
    offset = int(start * RATE)
    needed = offset + len(samples)
    if len(buffer) < needed:
        buffer.extend([0.0] * (needed - len(buffer)))
    for i, sample in enumerate(samples):
        buffer[offset + i] += sample


def wave_value(kind, phase):
    if kind == "sine":
        return math.sin(phase)
    if kind == "triangle":
        return 2 / math.pi * math.asin(math.sin(phase))
    return 1.0 if math.sin(phase) >= 0 else -1.0


def tone(freq, seconds, kind="sine", gain=0.3, bend=None):
    count = int(RATE * seconds)
    samples = []
    phase = 0.0
    for i in range(count):
        t = i / RATE
        progress = i / count
        current = freq * (bend / freq) ** progress if bend else freq
        phase += 2 * math.pi * current / RATE
        attack = min(1.0, t / 0.008)
        decay = math.exp(-5.5 * progress)
        samples.append(wave_value(kind, phase) * gain * attack * decay)
    return samples


def noise(seconds, gain, freq, seed=7):
    count = int(RATE * seconds)
    rng = random.Random(seed)
    samples = []
    low = 0.0
    previous = 0.0
    alpha = 2 * math.pi * freq / RATE
    for i in range(count):
        raw = rng.uniform(-1, 1) * (1 - i / count) ** 3
        low += alpha * (raw - low)
        band = low - previous * 0.6
        previous = low
        samples.append(band * gain * 3)
    return samples


def render(parts):
    buffer = silence(0.02)
    for start, samples in parts:
        mix(buffer, start + 0.01, samples)
    buffer.extend(silence(0.05))
    peak = max(abs(s) for s in buffer)
    if peak == 0:
        raise ValueError("sound renders silent")
    scale = 0.85 / peak
    return [s * scale for s in buffer]


RISE = [523, 659, 784]

SOUNDS = {
    "builtin": {
        "Pling": [(0, tone(1318, 0.5, gain=0.35)), (0.07, tone(1976, 0.7, gain=0.28)), (0.07, tone(3952, 0.25, gain=0.05))],
        "Droplet": [(0, tone(700, 0.18, gain=0.45, bend=1500)), (0.1, tone(1200, 0.15, gain=0.15, bend=1800))],
        "Bubble": [(d, tone(400 + i * 180, 0.12, gain=0.3, bend=900 + i * 250)) for i, d in enumerate([0, 0.07, 0.13])],
        "Marimba": [(0, tone(784, 0.35, "triangle", 0.4)), (0, tone(3136, 0.06, gain=0.12)), (0.12, tone(1047, 0.4, "triangle", 0.35))],
        "Coin": [(0, tone(988, 0.09, "square", 0.12)), (0.08, tone(1319, 0.35, "square", 0.12))],
        "Soft bell": [(0, tone(f, 1.4 - i * 0.25, gain=0.22 / (i + 1))) for i, f in enumerate([523, 1046, 1569, 2093])],
        "Knock knock": [(0, noise(0.08, 0.9, 900)), (0, tone(180, 0.08, gain=0.5)), (0.14, noise(0.08, 0.9, 900)), (0.14, tone(180, 0.08, gain=0.5))],
        "Spark": [(i * 0.045, tone(f, 0.22, gain=0.16)) for i, f in enumerate([1568, 2093, 2637, 3136])],
        "Chirp": [(0, tone(1800, 0.08, gain=0.3, bend=2600)), (0.09, tone(2000, 0.1, gain=0.25, bend=3000))],
        "Ding dong": [(0, tone(988, 0.6, gain=0.3)), (0.28, tone(784, 0.8, gain=0.3))],
        "Woodblock": [(0, noise(0.05, 0.7, 1800, seed=11)), (0, tone(1100, 0.07, "triangle", 0.4))],
        "Rise": [(i * 0.07, tone(f, 0.25, "triangle", 0.2)) for i, f in enumerate(RISE)],
        "Fall": [(i * 0.07, tone(f, 0.25, "triangle", 0.2)) for i, f in enumerate(reversed(RISE))],
        "Glint": [(0, tone(2349, 0.45, gain=0.3)), (0, tone(4698, 0.12, gain=0.05))],
        "Tap tap": [(d, tone(1400, 0.05, "triangle", 0.35)) for d in (0, 0.1)],
        "Laser": [(0, tone(2400, 0.2, "square", 0.08, bend=600))],
        "Doorbell": [(0, tone(659, 0.45, "triangle", 0.3)), (0.2, tone(523, 0.45, "triangle", 0.3)), (0.4, tone(784, 0.7, "triangle", 0.3))],
        "Arcade": [(i * 0.05, tone(f, 0.07, "square", 0.09)) for i, f in enumerate([523, 784, 1047, 1568])],
        "Twinkle": [(i * 0.06, tone(f, 0.3, gain=0.12)) for i, f in enumerate([2637, 3136, 2349, 3520])],
        "Low hum": [(0, tone(220, 0.5, gain=0.4)), (0, tone(330, 0.5, gain=0.2))],
        "Zip": [(0, tone(400, 0.12, "triangle", 0.3, bend=2400))],
        "Click": [(0, noise(0.04, 0.5, 3500, seed=23)), (0, tone(2500, 0.08, "triangle", 0.5))],
        "Duet": [(0, tone(880, 0.45, gain=0.22)), (0.15, tone(1319, 0.5, gain=0.2))],
        "Triad": [(i * 0.11, tone(f, 0.16, gain=0.28)) for i, f in enumerate([1047, 1319, 1568])],
    },
    "library": {
        "Kalimba": [(0, tone(880, 0.6, gain=0.3)), (0, tone(2640, 0.12, gain=0.08)), (0.15, tone(1320, 0.6, gain=0.22))],
        "Glass rim": [(0, tone(1760, 1.1, gain=0.2)), (0, tone(1766, 1.1, gain=0.2))],
        "Pop": [(0, tone(300, 0.07, gain=0.6, bend=900)), (0, noise(0.03, 0.3, 2500))],
        "Bright chord": [(i * 0.06, tone(f, 0.7, "triangle", 0.16)) for i, f in enumerate([659, 831, 988])],
        "Blip": [(0, tone(1200, 0.06, "square", 0.1)), (0.09, tone(1600, 0.08, "square", 0.1))],
        "Harp run": [(i * 0.05, tone(f, 0.6, "triangle", 0.14)) for i, f in enumerate([523, 659, 784, 1047, 1319])],
    },
}


def main(out_dir):
    for group, sounds in SOUNDS.items():
        folder = Path(out_dir) / group
        folder.mkdir(parents=True, exist_ok=True)
        for name, parts in sounds.items():
            samples = render(parts)
            with wave.open(str(folder / f"{name}.wav"), "wb") as file:
                file.setnchannels(1)
                file.setsampwidth(2)
                file.setframerate(RATE)
                file.writeframes(b"".join(struct.pack("<h", int(s * 32767)) for s in samples))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "sounds")
