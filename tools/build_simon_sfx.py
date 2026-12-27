"""Generate Simon animal WAV SFX (22050 Hz, 16-bit mono PCM) using Python stdlib only."""

import math
import os
import random
import struct
import wave

SR = 22050
OUT_DIR = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "godot-app",
    "assets",
    "audio",
    "sfx",
)


def write_wav(path: str, samples: list[float], peak: float = 0.80) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    max_val = max((abs(s) for s in samples), default=0.0)
    scale = (peak / max_val) if max_val > 1e-8 else 1.0
    frames = bytearray()
    for s in samples:
        val = max(-32768, min(32767, int(round(s * scale * 32767.0))))
        frames.extend(struct.pack("<h", val))
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(bytes(frames))


def lerp_curve(u: float, points: list[tuple[float, float]]) -> float:
    if u <= points[0][0]:
        return points[0][1]
    for i in range(len(points) - 1):
        x0, y0 = points[i]
        x1, y1 = points[i + 1]
        if u <= x1:
            t = (u - x0) / max(1e-9, x1 - x0)
            return y0 + (y1 - y0) * t
    return points[-1][1]


def build_simon_cat() -> list[float]:
    dur = 0.46
    n = int(SR * dur)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        u = t / dur
        f0 = lerp_curve(u, [(0.0, 520.0), (0.18, 760.0), (0.55, 660.0), (1.0, 410.0)])
        f0 += 8.0 * math.sin(2.0 * math.pi * 6.5 * t)
        phase += 2.0 * math.pi * f0 / SR
        f1 = lerp_curve(u, [(0.0, 380.0), (0.30, 920.0), (0.85, 390.0), (1.0, 350.0)])
        f2 = lerp_curve(u, [(0.0, 2100.0), (0.30, 1450.0), (1.0, 820.0)])
        voice = 0.0
        for k in range(1, 10):
            fk = k * f0
            g1 = 1.0 / (1.0 + ((fk - f1) / 140.0) ** 2)
            g2 = 0.6 / (1.0 + ((fk - f2) / 220.0) ** 2)
            voice += (1.0 / k) * (0.15 + g1 + g2) * math.sin(k * phase)
        env = lerp_curve(u, [(0.0, 0.0), (0.09, 0.85), (0.32, 1.0), (0.78, 0.72), (1.0, 0.0)])
        out[i] = voice * env
    return out


def build_simon_frog() -> list[float]:
    dur = 0.40
    n = int(SR * dur)
    out = [0.0] * n
    pulses = [(0.00, 0.14, 130.0, 215.0, 520.0), (0.18, 0.19, 145.0, 255.0, 640.0)]
    for start_t, p_dur, f_start, f_end, res_f in pulses:
        start_i = int(start_t * SR)
        p_len = min(n - start_i, int(p_dur * SR))
        phase = 0.0
        for j in range(p_len):
            lt = j / SR
            u = lt / p_dur
            f0 = f_start + (f_end - f_start) * (u ** 0.75)
            f0 += 18.0 * math.sin(2.0 * math.pi * 36.0 * lt)
            phase += 2.0 * math.pi * f0 / SR
            s = 0.0
            for k in range(1, 12):
                fk = k * f0
                formant = 1.0 / (1.0 + ((fk - res_f) / 180.0) ** 2)
                s += (1.0 / (k ** 0.8)) * (0.1 + 1.4 * formant) * math.sin(k * phase)
            pulse_mod = 0.55 + 0.45 * math.sin(2.0 * math.pi * 32.0 * lt)
            env = lerp_curve(u, [(0.0, 0.0), (0.08, 1.0), (0.72, 0.85), (1.0, 0.0)])
            out[start_i + j] += s * pulse_mod * env
    return out


def build_simon_butterfly() -> list[float]:
    dur = 0.38
    n = int(SR * dur)
    out = [0.0] * n
    rng = random.Random(42)
    notes = [(1046.5, 0.00), (1318.5, 0.055), (1568.0, 0.11), (2093.0, 0.165)]
    prev_noise = 0.0
    for i in range(n):
        t = i / SR
        # Gentle wing flutter air sound
        raw_n = rng.uniform(-1.0, 1.0)
        lp_n = 0.78 * prev_noise + 0.22 * raw_n
        prev_noise = lp_n
        wing_mod = 0.5 + 0.5 * math.sin(2.0 * math.pi * 15.0 * t)
        wing_env = max(0.0, 1.0 - t / dur) * 0.12 * wing_mod
        out[i] += lp_n * wing_env
    for freq, off in notes:
        start_i = int(off * SR)
        note_len = min(n - start_i, int(0.19 * SR))
        for j in range(note_len):
            lt = j / SR
            env = min(1.0, lt / 0.008) * math.exp(-lt / 0.065)
            tone = math.sin(2.0 * math.pi * freq * lt) + 0.3 * math.sin(4.0 * math.pi * freq * lt)
            out[start_i + j] += tone * env * 0.45
    return out


def build_simon_bee() -> list[float]:
    dur = 0.42
    n = int(SR * dur)
    out = [0.0] * n
    phase = 0.0
    for i in range(n):
        t = i / SR
        u = t / dur
        f0 = lerp_curve(u, [(0.0, 185.0), (0.38, 215.0), (1.0, 172.0)])
        f0 += 13.0 * math.sin(2.0 * math.pi * 30.0 * t)
        phase += 2.0 * math.pi * f0 / SR
        buzz = 0.0
        for k in range(1, 10):
            fk = k * f0
            bp = 1.0 / (1.0 + ((fk - 880.0) / 360.0) ** 2)
            buzz += (1.0 / k) * (0.15 + 1.2 * bp) * math.sin(k * phase)
        tremolo = 0.72 + 0.28 * math.sin(2.0 * math.pi * 28.0 * t)
        env = lerp_curve(u, [(0.0, 0.0), (0.07, 1.0), (0.78, 0.90), (1.0, 0.0)])
        out[i] = buzz * tremolo * env
    return out


def main() -> None:
    specs = [
        ("simon_cat.wav", build_simon_cat(), 0.78),
        ("simon_frog.wav", build_simon_frog(), 0.80),
        ("simon_butterfly.wav", build_simon_butterfly(), 0.76),
        ("simon_bee.wav", build_simon_bee(), 0.76),
    ]
    for filename, samples, peak in specs:
        path = os.path.join(OUT_DIR, filename)
        write_wav(path, samples, peak=peak)
        print(f"Generated {path} ({os.path.getsize(path)} bytes)")


if __name__ == "__main__":
    main()
