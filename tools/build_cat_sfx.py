"""Generate realistic stylized cat WAV SFX (22050 Hz, 16-bit mono PCM)."""

import os
import wave
import numpy as np
from scipy import signal

SR = 22050
OUT_DIR = os.path.join(
    os.path.dirname(os.path.dirname(os.path.abspath(__file__))),
    "godot-app",
    "assets",
    "audio",
    "sfx",
)


def write_wav(path: str, audio: np.ndarray, peak: float = 0.82) -> None:
    os.makedirs(os.path.dirname(path), exist_ok=True)
    max_val = float(np.max(np.abs(audio)))
    if max_val > 1e-8:
        audio = audio * (peak / max_val)
    pcm = np.clip(audio * 32767.0, -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as wf:
        wf.setnchannels(1)
        wf.setsampwidth(2)
        wf.setframerate(SR)
        wf.writeframes(pcm.tobytes())


def lorentzian_gain(freq: np.ndarray, center: np.ndarray, bw: float) -> np.ndarray:
    return 1.0 / (1.0 + ((freq - center) / (0.5 * bw)) ** 2)


def build_meow_soft() -> np.ndarray:
    dur = 0.65
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    u = t / dur

    # Smooth pitch glide: 520 -> 740 -> 460 Hz with tiny organic vibrato
    f0 = np.interp(u, [0.0, 0.12, 0.34, 0.72, 1.0], [520.0, 620.0, 740.0, 520.0, 460.0])
    f0 += 6.0 * np.sin(2.0 * np.pi * 5.8 * t) * np.sin(np.pi * u)

    # Vowel formants: /i/ -> /a/ -> /u/
    f1 = np.interp(u, [0.0, 0.18, 0.45, 0.80, 1.0], [360.0, 480.0, 790.0, 430.0, 370.0])
    f2 = np.interp(u, [0.0, 0.18, 0.45, 0.80, 1.0], [2200.0, 1950.0, 1360.0, 960.0, 860.0])
    f3 = np.interp(u, [0.0, 0.18, 0.45, 0.80, 1.0], [2950.0, 2800.0, 2600.0, 2450.0, 2350.0])

    base_phase = 2.0 * np.pi * np.cumsum(f0) / SR
    voice = np.zeros(n, dtype=np.float64)

    for k in range(1, 20):
        fk = k * f0
        # Soft anti-aliased cutoff below Nyquist
        nyq_fade = np.clip((SR * 0.45 - fk) / 800.0, 0.0, 1.0)
        glottal = (1.0 / (k ** 0.95)) * nyq_fade
        formant = (
            1.15 * lorentzian_gain(fk, f1, 110.0)
            + 0.75 * lorentzian_gain(fk, f2, 160.0)
            + 0.30 * lorentzian_gain(fk, f3, 220.0)
        )
        voice += glottal * (0.12 + formant) * np.sin(k * base_phase)

    # Soft breathy aspiration layer filtered around upper formants
    rng = np.random.default_rng(42)
    noise = rng.standard_normal(n)
    sos = signal.butter(3, [1100.0, 3400.0], btype="bandpass", fs=SR, output="sos")
    breath = signal.sosfilt(sos, noise) * 0.09

    # Breathy soft envelope (gentle attack, expressive peak, smooth tail)
    env = np.interp(u, [0.0, 0.08, 0.28, 0.68, 0.92, 1.0], [0.0, 0.78, 1.0, 0.80, 0.22, 0.0])
    env = env * np.sin(np.pi * np.clip(u, 0.0, 1.0)) ** 0.25

    out = (voice * 0.65 + breath) * env
    # High-pass gently above 240 Hz to guarantee zero low rumble / bark character
    hp = signal.butter(2, 240.0, btype="highpass", fs=SR, output="sos")
    return signal.sosfilt(hp, out)


def build_purr_soft() -> np.ndarray:
    dur = 1.2
    n = int(SR * dur)
    t = np.linspace(0.0, dur, n, endpoint=False)
    u = t / dur

    # Warm harmonic rumble between 90 and 450 Hz
    rng = np.random.default_rng(108)
    rumble = np.zeros(n, dtype=np.float64)
    # 26 Hz pulse rate harmonics & warm sub-harmonics in 90-450 Hz range
    for freq, amp in [
        (104.0, 1.00),
        (130.0, 0.95),
        (156.0, 0.82),
        (182.0, 0.68),
        (208.0, 0.54),
        (260.0, 0.42),
        (312.0, 0.30),
        (364.0, 0.20),
        (416.0, 0.14),
    ]:
        phase_jit = 0.2 * np.sin(2.0 * np.pi * 2.1 * t + freq * 0.03)
        rumble += amp * np.sin(2.0 * np.pi * freq * t + phase_jit)

    # Filtered warm air texture 90-450 Hz
    noise = rng.standard_normal(n)
    bp = signal.butter(3, [90.0, 450.0], btype="bandpass", fs=SR, output="sos")
    air_tex = signal.sosfilt(bp, noise) * 2.4

    # 26 Hz amplitude modulation for purr flutter
    purr_mod = 0.38 + 0.62 * (0.5 + 0.5 * np.sin(2.0 * np.pi * 26.0 * t)) ** 1.4

    # Gentle inhale (0..0.6s) / exhale (0.6..1.2s) cycle
    breath_cycle = 0.68 + 0.32 * np.sin(2.0 * np.pi * 1.65 * t - 0.3)
    # Smooth fade in/out
    fade = np.minimum(np.clip(t / 0.10, 0.0, 1.0), np.clip((dur - t) / 0.12, 0.0, 1.0))

    raw = (rumble * 0.28 + air_tex * 0.72) * purr_mod * breath_cycle * fade
    # Gentle low-pass to keep it cozy and velvety
    lp = signal.butter(2, 520.0, btype="lowpass", fs=SR, output="sos")
    return signal.sosfilt(lp, raw)


def build_eat_crunch() -> np.ndarray:
    dur = 1.1
    n = int(SR * dur)
    out = np.zeros(n, dtype=np.float64)
    rng = np.random.default_rng(777)

    bite_times = [0.06, 0.32, 0.58, 0.83]
    for idx, bt in enumerate(bite_times):
        start = int(bt * SR)
        bite_len = int(0.18 * SR)
        if start + bite_len > n:
            bite_len = n - start
        lt = np.linspace(0.0, bite_len / SR, bite_len, endpoint=False)

        # Crisp kibble crunch micro-fractures (4-5 tiny pops per bite)
        noise = rng.standard_normal(bite_len)
        crunch_env = np.zeros(bite_len, dtype=np.float64)
        for p_idx in range(5):
            pt = 0.012 + p_idx * 0.022 + rng.uniform(-0.004, 0.004)
            p_amp = rng.uniform(0.55, 1.0) * (0.85 ** p_idx)
            mask = lt >= pt
            crunch_env[mask] += p_amp * np.exp(-(lt[mask] - pt) / 0.011)

        hi_lo = 1050.0 + idx * 120.0
        hi_hi = 4600.0 - idx * 150.0
        bp_crisp = signal.butter(2, [hi_lo, hi_hi], btype="bandpass", fs=SR, output="sos")
        crisp = signal.sosfilt(bp_crisp, noise) * crunch_env

        # Soft playful munch body
        munch_noise = rng.standard_normal(bite_len)
        bp_body = signal.butter(2, [260.0, 780.0], btype="bandpass", fs=SR, output="sos")
        body_env = np.exp(-lt / 0.055) * (1.0 - np.exp(-lt / 0.005))
        body = signal.sosfilt(bp_body, munch_noise) * body_env * 0.85

        bite_audio = crisp * 0.85 + body * 0.55
        # Smooth edges of bite window
        win = np.minimum(np.clip(lt / 0.004, 0.0, 1.0), np.clip((lt[-1] - lt) / 0.015, 0.0, 1.0))
        out[start : start + bite_len] += bite_audio * win

    return out


def main() -> None:
    specs = [
        ("meow_soft.wav", build_meow_soft(), 0.80),
        ("purr_soft.wav", build_purr_soft(), 0.72),
        ("eat_crunch.wav", build_eat_crunch(), 0.85),
    ]
    for filename, audio, peak in specs:
        path = os.path.join(OUT_DIR, filename)
        write_wav(path, audio, peak=peak)
        print(f"Generated {path} ({os.path.getsize(path)} bytes)")


if __name__ == "__main__":
    main()
