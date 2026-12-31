"""Montador cinematográfico infantil do piloto de Matemática (Happy Learning + Numberblocks + MateKids)."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import shutil
import subprocess
import time
from pathlib import Path
from urllib.parse import quote

import numpy as np
import requests
from PIL import Image, ImageDraw, ImageFilter, ImageFont
from scipy import signal
from scipy.io import wavfile

TTS_BASE = "https://estudo-exames-gpk7iv2l7a-ew.a.run.app/tts"
WIDTH = 1280
HEIGHT = 720
FPS = 24
SAMPLE_RATE = 44100

BALOO_URL = "https://github.com/google/fonts/raw/main/ofl/baloo2/Baloo2%5Bwght%5D.ttf"
NUNITO_URL = "https://github.com/google/fonts/raw/main/ofl/nunito/Nunito%5Bwght%5D.ttf"

FALLBACK_COOP = Path(r"C:\Windows\Fonts\COOPBL.TTF")
FALLBACK_COMIC = Path(r"C:\Windows\Fonts\comicbd.ttf")
FALLBACK_SEGOE = Path(r"C:\Windows\Fonts\segoeuib.ttf")

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent

AUDIO_DIR = BASE_DIR / "audio"
CLIPS_DIR = BASE_DIR / "clips"
FONTS_DIR = BASE_DIR / "fonts"
ILUST_DIR = BASE_DIR / "ilustracoes"
MUSICA_DIR = BASE_DIR / "musica"
TMP_DIR = BASE_DIR / "tmp"
OUT_DIR = BASE_DIR / "out"
ING_DIR = BASE_DIR / "ingredientes"
TTS_HASHES_PATH = AUDIO_DIR / "tts_hashes.json"

MIA_SRC = REPO_ROOT / "godot-app" / "assets" / "mia" / "mia.webp"
GATUNO_SRC = REPO_ROOT / "godot-app" / "assets" / "cat" / "gatuno.png"
SFX_DIR = REPO_ROOT / "godot-app" / "assets" / "audio" / "sfx"

# Paleta infantil quente (Happy Learning + Numberblocks + MateKids)
CREAM_BG = (255, 253, 245)       # #FFFDF5
BROWN_INK = (62, 39, 35)         # #3E2723
WARM_SHADOW = (92, 55, 28, 95)
GOLD = (245, 158, 11)            # #F59E0B
SUNNY = (251, 191, 36)           # #FBBF24
CORAL = (239, 68, 68)            # #EF4444
PINK = (236, 72, 153)            # #EC4899
BLUE = (37, 99, 235)             # #2563EB
SKY = (14, 165, 233)             # #0EA5E9
GREEN = (34, 197, 94)            # #22C55E
PURPLE = (139, 92, 246)          # #8B5CF6
WHITE = (255, 255, 255)

SS = 2

_FONT_CACHE: dict[tuple[str, int, int], ImageFont.FreeTypeFont] = {}
_FONT_META: dict[int, tuple[str, int, int]] = {}
_STICKER_CACHE: dict[tuple, Image.Image] = {}
_PILL_CACHE: dict[tuple, Image.Image] = {}
_MEDALLION_CACHE: dict[tuple, Image.Image] = {}
_SUBTITLE_CACHE: dict[str, Image.Image] = {}
_BADGE6_CACHE: dict[tuple, Image.Image] = {}
_ARC_CACHE: dict[tuple, Image.Image] = {}


def ensure_dirs() -> None:
    for d in (AUDIO_DIR, CLIPS_DIR, FONTS_DIR, ILUST_DIR, MUSICA_DIR, TMP_DIR, OUT_DIR, ING_DIR):
        d.mkdir(parents=True, exist_ok=True)


def run_cmd(cmd: list[str], cwd: Path | None = None) -> str:
    proc = subprocess.run(
        cmd,
        cwd=str(cwd) if cwd else None,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        raise RuntimeError(
            f"Comando falhou ({proc.returncode}): {' '.join(cmd)}\n{proc.stderr[-1200:]}"
        )
    return proc.stdout


def ffprobe_json(media_path: Path) -> dict:
    out = run_cmd(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration:stream=codec_type,codec_name,width,height",
            "-of",
            "json",
            str(media_path),
        ]
    )
    return json.loads(out)


def ffprobe_duration(media_path: Path) -> float:
    info = ffprobe_json(media_path)
    return float(info["format"]["duration"])


def ensure_kids_fonts() -> tuple[Path | None, Path | None]:
    """Baixa Baloo2.ttf e Nunito.ttf para piloto-video-mat/fonts/ se ausentes."""
    ensure_dirs()
    targets = [
        ("Baloo2.ttf", BALOO_URL),
        ("Nunito.ttf", NUNITO_URL),
    ]
    paths: list[Path | None] = []
    for filename, url in targets:
        dest = FONTS_DIR / filename
        if not dest.exists() or dest.stat().st_size < 10000:
            try:
                resp = requests.get(url, timeout=45, allow_redirects=True)
                resp.raise_for_status()
                if len(resp.content) > 10000:
                    dest.write_bytes(resp.content)
            except Exception:
                pass
        paths.append(dest if dest.exists() and dest.stat().st_size >= 10000 else None)
    return paths[0], paths[1]


def load_font(family: str = "baloo", size: int = 28, weight: int = 800) -> ImageFont.FreeTypeFont:
    key = (family, size, weight)
    if key in _FONT_CACHE:
        return _FONT_CACHE[key]

    baloo_path = FONTS_DIR / "Baloo2.ttf"
    nunito_path = FONTS_DIR / "Nunito.ttf"
    if family == "baloo":
        candidates = [baloo_path, FALLBACK_COOP, FALLBACK_COMIC, FALLBACK_SEGOE]
    else:
        candidates = [nunito_path, FALLBACK_COMIC, FALLBACK_COOP, FALLBACK_SEGOE]

    font_obj: ImageFont.FreeTypeFont | None = None
    for cand in candidates:
        if not cand.exists():
            continue
        try:
            f = ImageFont.truetype(str(cand), size)
            if cand in (baloo_path, nunito_path):
                try:
                    f.set_variation_by_axes([weight])
                except Exception:
                    pass
            font_obj = f
            break
        except Exception:
            continue

    if font_obj is None:
        font_obj = ImageFont.load_default()
    _FONT_CACHE[key] = font_obj
    _FONT_META[id(font_obj)] = key
    return font_obj


def _scale_font(font: ImageFont.FreeTypeFont, mult: int = SS) -> ImageFont.FreeTypeFont:
    meta = _FONT_META.get(id(font))
    if meta is not None:
        return load_font(meta[0], max(8, int(round(meta[1] * mult))), meta[2])
    try:
        return font.font_variant(size=max(8, int(round(getattr(font, "size", 28) * mult))))
    except Exception:
        return font


def clamp01(x: float) -> float:
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def ease_out_cubic(x: float) -> float:
    x = clamp01(x)
    return 1.0 - (1.0 - x) ** 3


def ease_in_out(x: float) -> float:
    x = clamp01(x)
    return x * x * (3.0 - 2.0 * x)


def ease_out_back(x: float) -> float:
    """Curva elástica com overshoot (~1.15 no pico) para entrada de adesivos."""
    x = clamp01(x)
    c1 = 2.35
    c3 = c1 + 1.0
    return 1.0 + c3 * ((x - 1.0) ** 3) + c1 * ((x - 1.0) ** 2)


def pop_anim(t: float, t_start: float | None, dur: float = 0.28) -> tuple[bool, float, float]:
    """Retorna (visível, escala 0.2->1.15->1.0, alpha 0..1)."""
    if t_start is None or t < t_start:
        return False, 0.0, 0.0
    p = clamp01((t - t_start) / max(0.05, dur))
    scale = 0.2 + 0.8 * ease_out_back(p)
    alpha = clamp01(p / 0.35)
    return True, scale, alpha


def prepare_ingredients() -> tuple[Path, Path]:
    mia_out = ING_DIR / "mia.png"
    gatuno_out = ING_DIR / "gatuno.png"
    if MIA_SRC.exists():
        with Image.open(MIA_SRC) as im:
            im.convert("RGBA").save(mia_out, "PNG")
    if GATUNO_SRC.exists():
        shutil.copy2(GATUNO_SRC, gatuno_out)
    return mia_out, gatuno_out


def load_tts_hashes() -> dict[str, str]:
    if TTS_HASHES_PATH.exists():
        try:
            data = json.loads(TTS_HASHES_PATH.read_text(encoding="utf-8"))
            if isinstance(data, dict):
                return {str(k): str(v) for k, v in data.items()}
        except Exception:
            pass
    return {}


def save_tts_hashes(hashes: dict[str, str]) -> None:
    TTS_HASHES_PATH.write_text(
        json.dumps(hashes, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )


def warm_tts() -> None:
    try:
        requests.get(f"{TTS_BASE}/warm", timeout=15)
    except requests.RequestException:
        pass


_HAS_RUBBERBAND: bool | None = None


def _ffmpeg_has_rubberband() -> bool:
    global _HAS_RUBBERBAND
    if _HAS_RUBBERBAND is None:
        out = run_cmd(["ffmpeg", "-hide_banner", "-filters"])
        _HAS_RUBBERBAND = "rubberband" in out
    return _HAS_RUBBERBAND


def _tempo_filter(tempo: float) -> str:
    if _ffmpeg_has_rubberband():
        return f"rubberband=tempo={tempo:.3f}:pitch=1.0"
    return f"atempo={tempo:.3f}"


def _sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1_048_576), b""):
            h.update(chunk)
    return h.hexdigest()


def _decode_mp3_stereo_i16(audio_path: Path, tempo: float | None = None) -> np.ndarray:
    cmd = [
        "ffmpeg",
        "-v",
        "error",
        "-i",
        str(audio_path),
    ]
    if tempo is not None and tempo < 0.999:
        cmd.extend(["-af", _tempo_filter(tempo)])
    cmd.extend([
        "-f",
        "s16le",
        "-ac",
        "2",
        "-ar",
        str(SAMPLE_RATE),
        "pipe:1",
    ])
    proc = subprocess.run(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
    )
    if proc.returncode != 0 or not proc.stdout:
        raise RuntimeError(f"Falha ao decodificar {audio_path}: {proc.stderr.decode('utf-8', 'replace')}")
    arr = np.frombuffer(proc.stdout, dtype=np.int16)
    return arr.reshape(-1, 2)


def _fetch_segment_audio(seg: dict, regen: bool, hashes: dict[str, str]) -> tuple[Path, float]:
    seg_id = seg["id"]
    text = seg["text"]
    seg_hash = hashlib.sha256(text.encode("utf-8")).hexdigest()
    audio_path = AUDIO_DIR / f"seg_{seg_id}.mp3"

    need_download = regen or not audio_path.exists() or hashes.get(seg_id) != seg_hash
    if not need_download:
        try:
            if audio_path.stat().st_size <= 1500 or ffprobe_duration(audio_path) <= 0.35:
                need_download = True
        except Exception:
            need_download = True

    if need_download:
        url = f"{TTS_BASE}?text={quote(text)}"
        last_err: Exception | None = None
        for attempt in range(1, 4):
            try:
                resp = requests.get(url, timeout=180)
                resp.raise_for_status()
                if len(resp.content) <= 1500:
                    raise ValueError(f"Áudio muito pequeno ({len(resp.content)} bytes)")
                tmp_mp3 = TMP_DIR / f"seg_{seg_id}_dl.mp3"
                tmp_mp3.write_bytes(resp.content)
                dur = ffprobe_duration(tmp_mp3)
                if dur <= 0.35:
                    raise ValueError(f"Duração TTS inválida: {dur:.2f}s")
                shutil.move(str(tmp_mp3), str(audio_path))
                last_err = None
                break
            except Exception as exc:
                last_err = exc
                if attempt < 3:
                    time.sleep(5)
        if last_err is not None:
            raise RuntimeError(f"Falha ao obter TTS para {seg_id}: {last_err}")
        hashes[seg_id] = seg_hash
        save_tts_hashes(hashes)

    dur = ffprobe_duration(audio_path)
    if audio_path.stat().st_size <= 1500 or dur <= 0.35:
        raise RuntimeError(
            f"Áudio inválido para {seg_id}: size={audio_path.stat().st_size}, dur={dur:.2f}s"
        )
    return audio_path, dur


def _resolve_sfx_path(sfx_name: str | None) -> tuple[Path | None, float]:
    if not sfx_name:
        return None, 0.0
    vols = {
        "star_chime": 0.24,
        "btn_pop": 0.22,
        "coin_bling": 0.24,
        "clap_highfive": 0.26,
    }
    p = SFX_DIR / f"{sfx_name}.wav"
    if p.exists():
        return p, vols.get(sfx_name, 0.22)
    return None, 0.0


def build_scene_audio(
    scene: dict, regen: bool, hashes: dict[str, str], song_tempo: float = 0.86
) -> tuple[Path, float, dict[str, float], list[tuple[float, float, str]], list[tuple[Path, float, float]]]:
    """Baixa seg_{id}.mp3, concatena pausas em tmp/{scene_id}_voice.wav e retorna timelines."""
    scene_id = scene["id"]
    segments = scene.get("segments") or []
    if not segments:
        raise ValueError(f"Cena {scene_id} sem segments.")

    chunks: list[np.ndarray] = []
    cue_times: dict[str, float] = {}
    subtitle_timeline: list[tuple[float, float, str]] = []
    sfx_events: list[tuple[Path, float, float]] = []
    t_cur = 0.0

    cancao_mp3 = MUSICA_DIR / "cancao_67.mp3"
    if scene.get("music_style") == "beat67" and cancao_mp3.exists():
        seg0 = segments[0]
        mp3_path, _ = _fetch_segment_audio(seg0, regen=regen, hashes=hashes)
        pcm0 = _decode_mp3_stereo_i16(mp3_path)
        seg0_dur = len(pcm0) / float(SAMPLE_RATE)
        pause0_samples = int(round(0.35 * SAMPLE_RATE))

        if seg0.get("cue"):
            cue_times[seg0["cue"]] = 0.0
        sfx_path, sfx_vol = _resolve_sfx_path(seg0.get("sfx"))
        if sfx_path is not None:
            sfx_events.append((sfx_path, 0.0, sfx_vol))

        intro_total = seg0_dur + (pause0_samples / float(SAMPLE_RATE))
        subtitle_timeline.append((0.0, intro_total, seg0.get("subtitle") or seg0.get("text", "")))
        chunks.append(pcm0)
        chunks.append(np.zeros((pause0_samples, 2), dtype=np.int16))

        tempo = max(0.75, min(1.0, float(song_tempo)))
        song_pcm = _decode_mp3_stereo_i16(cancao_mp3, tempo=tempo).astype(np.float64)
        peak = float(np.max(np.abs(song_pcm))) or 1.0
        song_pcm = (song_pcm / peak) * (0.88 * 32767.0)
        n_song = len(song_pcm)
        fi = min(n_song, int(round(0.35 * SAMPLE_RATE)))
        fo = min(n_song, int(round(1.0 * SAMPLE_RATE)))
        if fi > 0:
            song_pcm[:fi] *= np.linspace(0.0, 1.0, fi)[:, None]
        if fo > 0:
            song_pcm[-fo:] *= np.linspace(1.0, 0.0, fo)[:, None]
        song_i16 = np.clip(np.round(song_pcm), -32767, 32767).astype(np.int16)
        chunks.append(song_i16)

        song_start = intro_total
        song_dur = n_song / float(SAMPLE_RATE)
        rem_cues = [s["cue"] for s in segments[1:] if s.get("cue")]
        for idx, cue in enumerate(rem_cues):
            frac = 0.06 + (0.76 * idx / max(1, len(rem_cues) - 1))
            cue_times[cue] = round(song_start + song_dur * frac, 3)

        karaoke_lines = [
            "🎵 ¡Canción del 67! · 3 × 20 + 7",
            "🎶 Tres por veinte más siete, ¡multiplica y súmalo bien!",
            "🎶 20 + 20 + 20 + 7 → ¡ay qué fácil profe, es 67 (Six Seven)!",
            "🎶 3 × 20 = 60 · 60 + 7 = 67 (Six Seven)!",
        ]
        for idx, line in enumerate(karaoke_lines):
            st = song_start + (song_dur * idx) / len(karaoke_lines)
            en = song_start + (song_dur * (idx + 1)) / len(karaoke_lines)
            subtitle_timeline.append((st, en, line))

        full_pcm = np.vstack(chunks)
        voice_wav = TMP_DIR / f"{scene_id}_voice.wav"
        wavfile.write(str(voice_wav), SAMPLE_RATE, full_pcm)
        total_dur = len(full_pcm) / float(SAMPLE_RATE)
        return voice_wav, total_dur, cue_times, subtitle_timeline, sfx_events

    for seg in segments:
        mp3_path, _ = _fetch_segment_audio(seg, regen=regen, hashes=hashes)
        pcm = _decode_mp3_stereo_i16(mp3_path)
        seg_dur = len(pcm) / float(SAMPLE_RATE)
        pause = float(seg.get("pause_after", 0.3))
        pause_samples = max(0, int(round(pause * SAMPLE_RATE)))

        cue = seg.get("cue")
        if cue:
            cue_times[cue] = round(t_cur, 3)

        sfx_path, sfx_vol = _resolve_sfx_path(seg.get("sfx"))
        if sfx_path is not None:
            sfx_events.append((sfx_path, t_cur, sfx_vol))

        seg_total = seg_dur + (pause_samples / float(SAMPLE_RATE))
        sub_txt = seg.get("subtitle") or seg.get("text", "")
        subtitle_timeline.append((t_cur, t_cur + seg_total, sub_txt))

        chunks.append(pcm)
        if pause_samples > 0:
            chunks.append(np.zeros((pause_samples, 2), dtype=np.int16))
        t_cur += seg_total

    full_pcm = np.vstack(chunks) if chunks else np.zeros((SAMPLE_RATE, 2), dtype=np.int16)
    voice_wav = TMP_DIR / f"{scene_id}_voice.wav"
    wavfile.write(str(voice_wav), SAMPLE_RATE, full_pcm)
    total_dur = len(full_pcm) / float(SAMPLE_RATE)
    return voice_wav, total_dur, cue_times, subtitle_timeline, sfx_events


def synthetic_timelines_for_test(
    scene: dict, scene_dur: float
) -> tuple[dict[str, float], list[tuple[float, float, str]]]:
    """Gera cue_times e legendas proporcionais para --self-test sem depender de rede."""
    segments = scene.get("segments") or []
    if not segments:
        return {}, [(0.0, scene_dur, scene.get("title", "Piloto"))]
    step = scene_dur / len(segments)
    cue_times: dict[str, float] = {}
    subs: list[tuple[float, float, str]] = []
    for idx, seg in enumerate(segments):
        st = idx * step
        en = (idx + 1) * step
        if seg.get("cue"):
            cue_times[seg["cue"]] = st
        subs.append((st, en, seg.get("subtitle") or seg.get("text", "")))
    return cue_times, subs


def active_subtitle(timeline: list[tuple[float, float, str]], t: float) -> tuple[str, float]:
    for st, en, txt in timeline:
        if t <= en or txt == timeline[-1][2]:
            local_p = clamp01((t - st) / 0.16)
            return txt, local_p
    return timeline[-1][2], 1.0


def _rgba(rgb: tuple[int, int, int], alpha: float = 1.0) -> tuple[int, int, int, int]:
    return (rgb[0], rgb[1], rgb[2], int(max(0, min(255, round(255 * alpha)))))


def _mix_rgb(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = clamp01(t)
    return (
        int(round(c1[0] * (1.0 - t) + c2[0] * t)),
        int(round(c1[1] * (1.0 - t) + c2[1] * t)),
        int(round(c1[2] * (1.0 - t) + c2[2] * t)),
    )


def _darken_rgb(rgb: tuple[int, int, int], factor: float = 0.72) -> tuple[int, int, int]:
    return (
        max(0, min(255, int(round(rgb[0] * factor)))),
        max(0, min(255, int(round(rgb[1] * factor)))),
        max(0, min(255, int(round(rgb[2] * factor)))),
    )


def _saturate_darken(rgb: tuple[int, int, int], factor: float = 0.72) -> tuple[int, int, int]:
    """Escurece preservando/realçando saturação para degradês infantis vibrantes."""
    lo = min(rgb)
    hi = max(rgb)
    if hi == lo:
        return _darken_rgb(rgb, factor)
    out: list[int] = []
    for c in rgb:
        rel = (c - lo) / (hi - lo)
        val = (lo * (factor * 0.55)) + rel * (hi * factor - lo * (factor * 0.55))
        out.append(max(0, min(255, int(round(val)))))
    return (out[0], out[1], out[2])


def _apply_alpha_scale(img: Image.Image, alpha: float) -> Image.Image:
    if alpha >= 0.999:
        return img
    arr = np.array(img, dtype=np.uint8)
    arr[:, :, 3] = np.clip(arr[:, :, 3].astype(np.float32) * alpha, 0, 255).astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def _build_text_gradient_rgba(
    mask: Image.Image, y_top: int, y_bot: int, fill: tuple[int, int, int]
) -> Image.Image:
    pw, ph = mask.size
    span = max(1, y_bot - y_top)
    t_row = np.clip((np.arange(ph, dtype=np.float32) - y_top) / span, 0.0, 1.0)
    top_c = np.array(_mix_rgb(fill, WHITE, 0.28), dtype=np.float32)
    mid_c = np.array(fill, dtype=np.float32)
    bot_c = np.array(_saturate_darken(fill, 0.70), dtype=np.float32)

    u = np.clip(t_row / 0.48, 0.0, 1.0)[:, None]
    d = np.clip((t_row - 0.48) / 0.52, 0.0, 1.0)[:, None]
    rgb_1d = np.where(t_row[:, None] < 0.48, top_c * (1.0 - u) + mid_c * u, mid_c * (1.0 - d) + bot_c * d)
    spec = (np.clip(1.0 - t_row / 0.30, 0.0, 1.0) ** 1.6 * 0.24)[:, None]
    rgb_1d = np.clip(rgb_1d * (1.0 - spec) + 255.0 * spec, 0, 255)

    arr = np.empty((ph, pw, 4), dtype=np.uint8)
    arr[:, :, :3] = np.broadcast_to(rgb_1d[:, None, :].astype(np.uint8), (ph, pw, 3))
    arr[:, :, 3] = np.array(mask, dtype=np.uint8)
    return Image.fromarray(arr, "RGBA")


def _get_sticker_patch_2x(
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: tuple[int, int, int],
    stroke_fill: tuple[int, int, int],
    stroke_width: int,
) -> Image.Image:
    key = (text, _FONT_META.get(id(font), id(font)), fill, stroke_fill, stroke_width)
    cached = _STICKER_CACHE.get(key)
    if cached is not None:
        return cached

    font2 = _scale_font(font, SS)
    sw2 = stroke_width * SS
    probe = ImageDraw.Draw(Image.new("RGBA", (8, 8)))
    bb = probe.textbbox((0, 0), text, font=font2, stroke_width=sw2)
    tw = bb[2] - bb[0]
    th = bb[3] - bb[1]
    pad = sw2 + 28
    pw = max(12, tw + 2 * pad)
    ph = max(12, th + 2 * pad)
    ox = pad - bb[0]
    oy = pad - bb[1]

    patch = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    if sw2 > 0:
        sh = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        sh_d = ImageDraw.Draw(sh, "RGBA")
        sh_d.text(
            (ox, oy + 7),
            text,
            font=font2,
            fill=(75, 40, 15, 118),
            stroke_width=sw2,
            stroke_fill=(75, 40, 15, 118),
        )
        sh = sh.filter(ImageFilter.GaussianBlur(radius=6))
        patch.alpha_composite(sh)

        pd = ImageDraw.Draw(patch, "RGBA")
        pd.text(
            (ox, oy),
            text,
            font=font2,
            fill=_rgba(stroke_fill),
            stroke_width=sw2,
            stroke_fill=_rgba(stroke_fill),
        )

    mask = Image.new("L", (pw, ph), 0)
    md = ImageDraw.Draw(mask)
    md.text((ox, oy), text, font=font2, fill=255, stroke_width=0)
    bb_f = md.textbbox((ox, oy), text, font=font2, stroke_width=0)
    grad = _build_text_gradient_rgba(mask, max(0, bb_f[1]), min(ph, bb_f[3]), fill)
    patch.alpha_composite(grad)

    _STICKER_CACHE[key] = patch
    return patch


def draw_sticker_text(
    canvas: Image.Image,
    pos: tuple[float, float],
    text: str,
    font: ImageFont.FreeTypeFont,
    fill: tuple[int, int, int],
    stroke_fill: tuple[int, int, int] = WHITE,
    stroke_width: int = 9,
    scale: float = 1.0,
    angle: float = 0.0,
    alpha: float = 1.0,
) -> None:
    """Desenha texto/número estilo adesivo 3D glossy em 2x supersampling com degradê e sombra quente."""
    if scale <= 0.02 or alpha <= 0.02 or not text:
        return
    patch_2x = _get_sticker_patch_2x(text, font, fill, stroke_fill, stroke_width)
    nw = max(2, int(round((patch_2x.width / SS) * scale)))
    nh = max(2, int(round((patch_2x.height / SS) * scale)))
    patch = patch_2x.resize((nw, nh), Image.Resampling.LANCZOS)
    if abs(angle) > 0.15:
        patch = patch.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)
    if alpha < 0.999:
        patch = _apply_alpha_scale(patch, alpha)

    px = int(round(pos[0] - patch.width * 0.5))
    py = int(round(pos[1] - patch.height * 0.5))
    canvas.alpha_composite(patch, dest=(px, py))


def _get_glossy_pill_2x(
    w: int,
    h: int,
    outline: tuple[int, int, int],
    fill: tuple[int, int, int],
    outline_width: int,
    radius: int,
    lip_px: int,
    top_fill: tuple[int, int, int] | None,
    bot_fill: tuple[int, int, int] | None,
    fill_alpha: int,
) -> Image.Image:
    key = (w, h, outline, fill, outline_width, radius, lip_px, top_fill, bot_fill, fill_alpha)
    cached = _PILL_CACHE.get(key)
    if cached is not None:
        return cached

    w2 = max(10, w) * SS
    h2 = max(10, h) * SS
    r2 = min(radius * SS, min(w2, h2) // 2)
    ow2 = max(2, outline_width * SS)
    lip2 = max(0, lip_px) * SS
    pad = 24 + lip2
    pw = w2 + 2 * pad
    ph = h2 + 2 * pad

    # 1) Sombra quente difusa
    sh = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    sh_d = ImageDraw.Draw(sh, "RGBA")
    sh_d.rounded_rectangle(
        [pad, pad + 6 * SS, pad + w2, pad + h2 + lip2 + 6 * SS],
        radius=r2,
        fill=(75, 40, 15, 72),
    )
    patch = sh.filter(ImageFilter.GaussianBlur(radius=6))
    pd = ImageDraw.Draw(patch, "RGBA")

    # 2) Borda inferior 3D mais escura
    if lip2 > 0:
        lip_col = _darken_rgb(outline, 0.68)
        pd.rounded_rectangle(
            [pad, pad + lip2, pad + w2, pad + h2 + lip2],
            radius=r2,
            fill=(lip_col[0], lip_col[1], lip_col[2], 255),
        )

    # 3) Preenchimento em degradê vertical pastel suave
    tf = np.array(top_fill or _mix_rgb(fill, WHITE, 0.45), dtype=np.float32)
    bf = np.array(bot_fill or _mix_rgb(fill, outline, 0.12), dtype=np.float32)
    pill_mask = Image.new("L", (pw, ph), 0)
    ImageDraw.Draw(pill_mask).rounded_rectangle([pad, pad, pad + w2, pad + h2], radius=r2, fill=fill_alpha)
    t_row = np.clip((np.arange(ph, dtype=np.float32) - pad) / max(1, h2), 0.0, 1.0)[:, None]
    rgb_1d = np.clip(tf * (1.0 - t_row) + bf * t_row, 0, 255).astype(np.uint8)
    fill_arr = np.empty((ph, pw, 4), dtype=np.uint8)
    fill_arr[:, :, :3] = np.broadcast_to(rgb_1d[:, None, :], (ph, pw, 3))
    fill_arr[:, :, 3] = np.array(pill_mask, dtype=np.uint8)
    patch.alpha_composite(Image.fromarray(fill_arr, "RGBA"))

    # 4) Faixa de brilho branco translúcido nos 30% superiores
    inset = max(2, ow2 // 2)
    gloss_mask = Image.new("L", (pw, ph), 0)
    ImageDraw.Draw(gloss_mask).rounded_rectangle(
        [pad + inset, pad + inset, pad + w2 - inset, pad + h2 - inset],
        radius=max(4, r2 - inset),
        fill=255,
    )
    band_top = pad + inset
    band_h = max(4, int(round(h2 * 0.30)))
    band_bot = min(ph, band_top + band_h)
    gm_arr = np.array(gloss_mask, dtype=np.float32)
    gloss_alpha = np.zeros((ph, pw), dtype=np.uint8)
    if band_bot > band_top:
        gt = np.linspace(0.54, 0.05, band_bot - band_top, dtype=np.float32)[:, None]
        gloss_alpha[band_top:band_bot, :] = np.clip(gm_arr[band_top:band_bot, :] * gt, 0, 255).astype(np.uint8)
    gloss_arr = np.empty((ph, pw, 4), dtype=np.uint8)
    gloss_arr[:, :, :3] = 255
    gloss_arr[:, :, 3] = gloss_alpha
    patch.alpha_composite(Image.fromarray(gloss_arr, "RGBA"))

    # 5) Borda arredondada nítida
    pd = ImageDraw.Draw(patch, "RGBA")
    pd.rounded_rectangle(
        [pad, pad, pad + w2, pad + h2],
        radius=r2,
        outline=_rgba(outline),
        width=ow2,
    )

    _PILL_CACHE[key] = patch
    return patch


def draw_glossy_pill(
    canvas: Image.Image,
    box: tuple[int, int, int, int],
    outline: tuple[int, int, int] = GOLD,
    fill: tuple[int, int, int] = CREAM_BG,
    outline_width: int = 4,
    radius: int = 30,
    scale: float = 1.0,
    alpha: float = 1.0,
    lip_px: int = 6,
    top_fill: tuple[int, int, int] | None = None,
    bot_fill: tuple[int, int, int] | None = None,
    fill_alpha: int = 248,
) -> None:
    """Pílula estilo brinquedo 3D glossy em 2x supersampling com LANCZOS."""
    if scale <= 0.02 or alpha <= 0.02:
        return
    x0, y0, x1, y1 = box
    w = max(10, int(round(x1 - x0)))
    h = max(10, int(round(y1 - y0)))
    patch_2x = _get_glossy_pill_2x(
        w, h, outline, fill, outline_width, radius, lip_px, top_fill, bot_fill, fill_alpha
    )
    nw = max(4, int(round((patch_2x.width / SS) * scale)))
    nh = max(4, int(round((patch_2x.height / SS) * scale)))
    patch = patch_2x.resize((nw, nh), Image.Resampling.LANCZOS)
    if alpha < 0.999:
        patch = _apply_alpha_scale(patch, alpha)

    cx = (x0 + x1) * 0.5
    cy = (y0 + y1) * 0.5
    canvas.alpha_composite(
        patch, dest=(int(round(cx - patch.width * 0.5)), int(round(cy - patch.height * 0.5)))
    )


def draw_pastel_card(
    canvas: Image.Image,
    box: tuple[int, int, int, int],
    outline: tuple[int, int, int] = GOLD,
    fill: tuple[int, int, int] = CREAM_BG,
    outline_width: int = 4,
    radius: int = 30,
    scale: float = 1.0,
    alpha: float = 1.0,
) -> None:
    """Cartão 3D glossy pastel em 2x supersampling."""
    draw_glossy_pill(
        canvas,
        box,
        outline=outline,
        fill=fill,
        outline_width=outline_width,
        radius=radius,
        scale=scale,
        alpha=alpha,
        lip_px=6,
    )


def draw_kids_subtitle(
    canvas: Image.Image, text: str, alpha_scale: float = 1.0, bottom_margin: int = 16
) -> None:
    """Pílula creme 3D glossy em 2x supersampling sem borda dupla escura, borda única dourada e Nunito ExtraBold."""
    if not text or alpha_scale <= 0.02:
        return
    cached = _SUBTITLE_CACHE.get(text)
    if cached is None:
        font = load_font("nunito", 25, weight=800)
        font2 = _scale_font(font, SS)
        probe = ImageDraw.Draw(Image.new("RGBA", (8, 8)))
        bb = probe.textbbox((0, 0), text, font=font2)
        tw2 = bb[2] - bb[0]
        th2 = bb[3] - bb[1]
        pad_x2 = 28 * SS
        pad_y2 = 11 * SS
        box_w2 = min(1160 * SS, max(320 * SS, tw2 + 2 * pad_x2))
        box_h2 = th2 + 2 * pad_y2
        pad = 24
        pw = box_w2 + 2 * pad
        ph = box_h2 + 2 * pad

        # Sombra quente difusa suave (sem borda dupla escura)
        sh = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        ImageDraw.Draw(sh, "RGBA").rounded_rectangle(
            [pad, pad + 5 * SS, pad + box_w2, pad + box_h2 + 5 * SS],
            radius=box_h2 // 2,
            fill=(75, 40, 15, 62),
        )
        patch = sh.filter(ImageFilter.GaussianBlur(radius=6))

        # Preenchimento creme 3D glossy
        tf = np.array(_mix_rgb(CREAM_BG, WHITE, 0.55), dtype=np.float32)
        bf = np.array((255, 246, 224), dtype=np.float32)
        pm = Image.new("L", (pw, ph), 0)
        ImageDraw.Draw(pm).rounded_rectangle(
            [pad, pad, pad + box_w2, pad + box_h2], radius=box_h2 // 2, fill=244
        )
        t_row = np.clip((np.arange(ph, dtype=np.float32) - pad) / max(1, box_h2), 0.0, 1.0)[:, None]
        rgb_1d = np.clip(tf * (1.0 - t_row) + bf * t_row, 0, 255).astype(np.uint8)
        fill_arr = np.empty((ph, pw, 4), dtype=np.uint8)
        fill_arr[:, :, :3] = np.broadcast_to(rgb_1d[:, None, :], (ph, pw, 3))
        fill_arr[:, :, 3] = np.array(pm, dtype=np.uint8)
        patch.alpha_composite(Image.fromarray(fill_arr, "RGBA"))

        # Faixa de brilho branco translúcido nos 30% superiores
        ow2 = 3 * SS
        inset = max(2, ow2 // 2)
        gm = Image.new("L", (pw, ph), 0)
        ImageDraw.Draw(gm).rounded_rectangle(
            [pad + inset, pad + inset, pad + box_w2 - inset, pad + box_h2 - inset],
            radius=max(4, box_h2 // 2 - inset),
            fill=255,
        )
        bt = pad + inset
        bb_top = min(ph, bt + max(4, int(round(box_h2 * 0.30))))
        gm_arr = np.array(gm, dtype=np.float32)
        ga = np.zeros((ph, pw), dtype=np.uint8)
        if bb_top > bt:
            gt = np.linspace(0.52, 0.04, bb_top - bt, dtype=np.float32)[:, None]
            ga[bt:bb_top, :] = np.clip(gm_arr[bt:bb_top, :] * gt, 0, 255).astype(np.uint8)
        g_arr = np.empty((ph, pw, 4), dtype=np.uint8)
        g_arr[:, :, :3] = 255
        g_arr[:, :, 3] = ga
        patch.alpha_composite(Image.fromarray(g_arr, "RGBA"))

        # Borda única dourada (GOLD) e texto BROWN_INK Nunito ExtraBold
        pd = ImageDraw.Draw(patch, "RGBA")
        pd.rounded_rectangle(
            [pad, pad, pad + box_w2, pad + box_h2],
            radius=box_h2 // 2,
            outline=_rgba(GOLD),
            width=ow2,
        )
        tx = pad + (box_w2 - tw2) * 0.5 - bb[0]
        ty = pad + (box_h2 - th2) * 0.5 - bb[1]
        pd.text((tx, ty), text, font=font2, fill=_rgba(BROWN_INK))

        cached = patch.resize((max(4, pw // SS), max(4, ph // SS)), Image.Resampling.LANCZOS)
        _SUBTITLE_CACHE[text] = cached

    out = _apply_alpha_scale(cached, alpha_scale) if alpha_scale < 0.999 else cached
    pad_1x = 24 // SS
    px = (WIDTH - out.width) // 2
    py = HEIGHT - bottom_margin - (out.height - pad_1x)
    canvas.alpha_composite(out, dest=(px, py))


def _draw_star(
    draw: ImageDraw.ImageDraw,
    cx: float,
    cy: float,
    r_outer: float,
    fill: tuple[int, int, int],
    alpha: float = 1.0,
    rot: float = 0.0,
) -> None:
    if r_outer <= 1.0 or alpha <= 0.02:
        return
    r_inner = r_outer * 0.45
    pts: list[tuple[float, float]] = []
    for i in range(10):
        ang = rot + i * (math.pi / 5.0) - math.pi / 2.0
        r = r_outer if i % 2 == 0 else r_inner
        pts.append((cx + math.cos(ang) * r, cy + math.sin(ang) * r))
    draw.polygon(pts, fill=_rgba(fill, alpha), outline=_rgba(WHITE, alpha))


def _get_medallion_2x(
    r: int,
    label: str,
    text_color: tuple[int, int, int],
    border_color: tuple[int, int, int],
    font_size: int,
) -> Image.Image:
    key = (r, label, text_color, border_color, font_size)
    cached = _MEDALLION_CACHE.get(key)
    if cached is not None:
        return cached

    r2 = r * SS
    lip2 = 5 * SS
    pad = 24 + lip2
    size = (r2 + pad) * 2
    c = size // 2

    # 1) Sombra difusa quente
    sh = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    ImageDraw.Draw(sh, "RGBA").ellipse(
        [c - r2, c - r2 + 6 * SS, c + r2, c + r2 + lip2 + 6 * SS],
        fill=(75, 40, 15, 74),
    )
    patch = sh.filter(ImageFilter.GaussianBlur(radius=6))
    pd = ImageDraw.Draw(patch, "RGBA")

    # 2) Borda 3D inferior mais escura
    lip_col = _darken_rgb(border_color, 0.68)
    pd.ellipse(
        [c - r2, c - r2 + lip2, c + r2, c + r2 + lip2],
        fill=(lip_col[0], lip_col[1], lip_col[2], 255),
    )

    # 3) Preenchimento pastel suave em degradê vertical
    tf = np.array(_mix_rgb(CREAM_BG, WHITE, 0.50), dtype=np.float32)
    bf = np.array(_mix_rgb(CREAM_BG, border_color, 0.18), dtype=np.float32)
    cmask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(cmask).ellipse([c - r2, c - r2, c + r2, c + r2], fill=252)
    t_row = np.clip((np.arange(size, dtype=np.float32) - (c - r2)) / max(1, 2 * r2), 0.0, 1.0)[:, None]
    rgb_1d = np.clip(tf * (1.0 - t_row) + bf * t_row, 0, 255).astype(np.uint8)
    fill_arr = np.empty((size, size, 4), dtype=np.uint8)
    fill_arr[:, :, :3] = np.broadcast_to(rgb_1d[:, None, :], (size, size, 3))
    fill_arr[:, :, 3] = np.array(cmask, dtype=np.uint8)
    patch.alpha_composite(Image.fromarray(fill_arr, "RGBA"))

    # 4) Arco de brilho no topo
    ow2 = 5 * SS
    ir = max(4, r2 - ow2 // 2)
    gm = Image.new("L", (size, size), 0)
    ImageDraw.Draw(gm).ellipse([c - ir, c - ir, c + ir, c + ir], fill=255)
    bt = c - ir
    bb_top = min(size, bt + max(4, int(round(2 * ir * 0.36))))
    gm_arr = np.array(gm, dtype=np.float32)
    ga = np.zeros((size, size), dtype=np.uint8)
    if bb_top > bt:
        gt = np.linspace(0.62, 0.04, bb_top - bt, dtype=np.float32)[:, None]
        ga[bt:bb_top, :] = np.clip(gm_arr[bt:bb_top, :] * gt, 0, 255).astype(np.uint8)
    g_arr = np.empty((size, size, 4), dtype=np.uint8)
    g_arr[:, :, :3] = 255
    g_arr[:, :, 3] = ga
    patch.alpha_composite(Image.fromarray(g_arr, "RGBA"))

    pd = ImageDraw.Draw(patch, "RGBA")
    pd.arc(
        [c - ir + 6, c - ir + 6, c + ir - 6, c + ir - 6],
        start=215,
        end=325,
        fill=(255, 255, 255, 165),
        width=max(2, 3 * SS),
    )

    # 5) Borda externa nítida
    pd.ellipse(
        [c - r2, c - r2, c + r2, c + r2],
        outline=_rgba(border_color),
        width=ow2,
    )

    # 6) Número grande em degradê de alto contraste
    f2 = load_font("baloo", font_size * SS, weight=800)
    bb = pd.textbbox((0, 0), label, font=f2)
    tx = c - (bb[2] - bb[0]) * 0.5 - bb[0]
    ty = c - (bb[3] - bb[1]) * 0.5 - bb[1]
    tmask = Image.new("L", (size, size), 0)
    md = ImageDraw.Draw(tmask)
    md.text((tx, ty), label, font=f2, fill=255)
    tbb = md.textbbox((tx, ty), label, font=f2)
    tgrad = _build_text_gradient_rgba(tmask, max(0, tbb[1]), min(size, tbb[3]), text_color)
    patch.alpha_composite(tgrad)

    _MEDALLION_CACHE[key] = patch
    return patch


def _draw_medallion(
    canvas: Image.Image,
    cx: float,
    cy: float,
    r: int,
    label: str,
    text_color: tuple[int, int, int],
    border_color: tuple[int, int, int] = GOLD,
    scale: float = 1.0,
    alpha: float = 1.0,
    font_size: int = 38,
) -> None:
    """Moeda/medalhão 3D glossy em 2x supersampling com LANCZOS."""
    if scale <= 0.02 or alpha <= 0.02:
        return
    patch_2x = _get_medallion_2x(r, label, text_color, border_color, font_size)
    ns = max(4, int(round((patch_2x.width / SS) * scale)))
    patch = patch_2x.resize((ns, ns), Image.Resampling.LANCZOS)
    if alpha < 0.999:
        patch = _apply_alpha_scale(patch, alpha)
    canvas.alpha_composite(
        patch, dest=(int(round(cx - patch.width * 0.5)), int(round(cy - patch.height * 0.5)))
    )


def _draw_soft_glow_cloud(
    canvas: Image.Image,
    center: tuple[float, float],
    w: int = 410,
    h: int = 112,
    scale: float = 1.0,
    alpha: float = 1.0,
) -> None:
    """Nuvem/brilho translúcido suave atrás de equações soltas."""
    if scale <= 0.02 or alpha <= 0.02:
        return
    pad = 24
    pw, ph = w + 2 * pad, h + 2 * pad
    cloud = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    cd = ImageDraw.Draw(cloud, "RGBA")
    cd.rounded_rectangle([pad, pad + 8, pad + w, pad + h - 8], radius=h // 2, fill=(255, 253, 245, 195))
    cd.ellipse([pad + 25, pad - 4, pad + 175, pad + h + 4], fill=(255, 253, 245, 165))
    cd.ellipse([pad + 125, pad - 10, pad + 295, pad + h + 6], fill=(255, 250, 224, 175))
    cd.ellipse([pad + 235, pad - 4, pad + w - 25, pad + h + 4], fill=(255, 253, 245, 165))
    cloud = cloud.filter(ImageFilter.GaussianBlur(radius=14))
    nw = max(4, int(round(pw * scale)))
    nh = max(4, int(round(ph * scale)))
    if nw != pw or nh != ph:
        cloud = cloud.resize((nw, nh), Image.Resampling.LANCZOS)
    if alpha < 0.999:
        cloud = _apply_alpha_scale(cloud, alpha)
    canvas.alpha_composite(
        cloud, dest=(int(round(center[0] - cloud.width * 0.5)), int(round(center[1] - cloud.height * 0.5)))
    )


def _draw_colored_tokens(
    canvas: Image.Image,
    center: tuple[float, float],
    tokens: list[tuple[str, tuple[int, int, int]]],
    font: ImageFont.FreeTypeFont,
    gap: int = 10,
    stroke_width: int = 0,
    scale: float = 1.0,
    alpha: float = 1.0,
) -> None:
    if scale <= 0.02 or alpha <= 0.02:
        return
    probe = ImageDraw.Draw(canvas)
    widths = [probe.textbbox((0, 0), txt, font=font)[2] - probe.textbbox((0, 0), txt, font=font)[0] for txt, _ in tokens]
    total_w = sum(widths) + gap * (len(tokens) - 1)
    x_cur = -total_w * 0.5
    for (txt, col), w in zip(tokens, widths):
        cx = center[0] + (x_cur + w * 0.5) * scale
        draw_sticker_text(
            canvas,
            (cx, center[1]),
            txt,
            font=font,
            fill=col,
            stroke_width=stroke_width,
            scale=scale,
            alpha=alpha,
        )
        x_cur += w + gap


def _draw_smooth_jump_arc(
    canvas: Image.Image,
    x0: float,
    x1: float,
    y_base: float,
    peak_h: float,
    color: tuple[int, int, int],
    scale: float = 1.0,
    alpha: float = 1.0,
) -> None:
    """Arco suave em 2x supersampling conectando pontos de salto na reta."""
    if scale <= 0.02 or alpha <= 0.02:
        return
    w = max(12, int(round(abs(x1 - x0))))
    h = max(12, int(round(peak_h)))
    key = (w, h, color)
    patch_2x = _ARC_CACHE.get(key)
    if patch_2x is None:
        w2 = w * SS
        h2 = h * SS
        pad = 16
        pw = w2 + 2 * pad
        ph = h2 + 2 * pad
        p = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
        pd = ImageDraw.Draw(p, "RGBA")
        # Sombra suave
        pd.arc([pad, pad + 3 * SS, pad + w2, pad + 2 * h2 + 3 * SS], start=180, end=360, fill=(75, 40, 15, 65), width=6 * SS)
        p = p.filter(ImageFilter.GaussianBlur(radius=3))
        pd = ImageDraw.Draw(p, "RGBA")
        pd.arc([pad, pad, pad + w2, pad + 2 * h2], start=180, end=360, fill=_rgba(color), width=5 * SS)
        _ARC_CACHE[key] = p
        patch_2x = p

    nw = max(4, int(round((patch_2x.width / SS) * scale)))
    nh = max(4, int(round((patch_2x.height / SS) * scale)))
    out = patch_2x.resize((nw, nh), Image.Resampling.LANCZOS)
    if alpha < 0.999:
        out = _apply_alpha_scale(out, alpha)
    cx = (x0 + x1) * 0.5
    cy = y_base - peak_h * 0.5 * scale
    canvas.alpha_composite(
        out, dest=(int(round(cx - out.width * 0.5)), int(round(cy - out.height * 0.5)))
    )


def _draw_outro_badge(
    canvas: Image.Image,
    center: tuple[float, float],
    num: str,
    label: str,
    color: tuple[int, int, int],
    scale: float = 1.0,
    alpha: float = 1.0,
) -> None:
    """Badge 3D glossy compacto com círculo colorido numerado à esquerda + texto escuro nítido."""
    if scale <= 0.02 or alpha <= 0.02:
        return
    key = (num, label, color)
    patch_2x = _BADGE6_CACHE.get(key)
    if patch_2x is None:
        w, h = 232, 60
        w2, h2 = w * SS, h * SS
        lip2 = 5 * SS
        pad = 24 + lip2
        pw, ph = w2 + 2 * pad, h2 + 2 * pad

        # Base pill 3D glossy
        base = _get_glossy_pill_2x(
            w, h, color, CREAM_BG, outline_width=4, radius=30, lip_px=5, top_fill=None, bot_fill=None, fill_alpha=248
        ).copy()

        # Círculo colorido 3D numerado à esquerda
        cr = 20 * SS
        ccx = pad + 34 * SS
        ccy = pad + h2 // 2
        bd = ImageDraw.Draw(base, "RGBA")
        bd.ellipse([ccx - cr, ccy - cr + 3 * SS, ccx + cr, ccy + cr + 3 * SS], fill=_rgba(_darken_rgb(color, 0.65)))
        bd.ellipse([ccx - cr, ccy - cr, ccx + cr, ccy + cr], fill=_rgba(color), outline=_rgba(WHITE), width=2 * SS)
        # Brilho no topo do círculo
        bd.arc([ccx - cr + 6, ccy - cr + 6, ccx + cr - 6, ccy + cr - 6], start=210, end=330, fill=(255, 255, 255, 165), width=2 * SS)

        f_num = load_font("baloo", 23 * SS, weight=800)
        bbn = bd.textbbox((0, 0), num, font=f_num)
        bd.text(
            (ccx - (bbn[2] - bbn[0]) * 0.5 - bbn[0], ccy - (bbn[3] - bbn[1]) * 0.5 - bbn[1]),
            num,
            font=f_num,
            fill=_rgba(WHITE),
        )

        f_lbl = load_font("nunito", 21 * SS, weight=800)
        bbl = bd.textbbox((0, 0), label, font=f_lbl)
        lx = pad + 140 * SS - (bbl[2] - bbl[0]) * 0.5 - bbl[0]
        ly = ccy - (bbl[3] - bbl[1]) * 0.5 - bbl[1]
        bd.text((lx, ly), label, font=f_lbl, fill=_rgba(BROWN_INK))

        _BADGE6_CACHE[key] = base
        patch_2x = base

    nw = max(4, int(round((patch_2x.width / SS) * scale)))
    nh = max(4, int(round((patch_2x.height / SS) * scale)))
    out = patch_2x.resize((nw, nh), Image.Resampling.LANCZOS)
    if alpha < 0.999:
        out = _apply_alpha_scale(out, alpha)
    canvas.alpha_composite(
        out, dest=(int(round(center[0] - out.width * 0.5)), int(round(center[1] - out.height * 0.5)))
    )


def _draw_numberblocks_eq(canvas: Image.Image, center: tuple[float, float], scale: float, alpha: float) -> None:
    """Desenha '3 × 4 = 12' solto colorido estilo Numberblocks com contorno branco."""
    tokens = [
        ("3", CORAL, -3.5),
        ("×", GOLD, 0.0),
        ("4", BLUE, 3.0),
        ("=", GOLD, 0.0),
        ("12", GREEN, -2.5),
    ]
    font = load_font("baloo", 58, weight=800)
    dummy = ImageDraw.Draw(canvas)
    widths = [dummy.textbbox((0, 0), txt, font=font)[2] - dummy.textbbox((0, 0), txt, font=font)[0] for txt, _, _ in tokens]
    gap = 14
    total_w = sum(widths) + gap * (len(tokens) - 1)
    x_cur = -total_w * 0.5
    for (txt, col, ang), w in zip(tokens, widths):
        draw_sticker_text(
            canvas,
            (center[0] + (x_cur + w * 0.5) * scale, center[1]),
            txt,
            font=font,
            fill=col,
            stroke_width=10,
            scale=scale,
            angle=ang,
            alpha=alpha,
        )
        x_cur += w + gap


def draw_scene_graphics(
    canvas: Image.Image,
    scene: dict,
    t: float,
    dur: float,
    cue_times: dict[str, float],
) -> None:
    vtype = scene.get("visual_type", "intro")
    draw = ImageDraw.Draw(canvas, "RGBA")

    if vtype == "intro":
        vis, sc, al = pop_anim(t, cue_times.get("title_in", 0.0))
        if vis:
            bob = math.sin(t * 2.6) * 3.0
            f_title = load_font("baloo", 52, weight=800)
            draw_sticker_text(
                canvas,
                (640, 74 + bob),
                "¡El secreto de multiplicar!",
                font=f_title,
                fill=GOLD,
                stroke_width=10,
                scale=sc,
                angle=-1.2,
                alpha=al,
            )
            t_sp = cue_times.get("sparkles", 2.0)
            spark_boost = 1.25 if t >= t_sp else 1.0
            stars = [
                (205, 62, 16, SUNNY, 0.0),
                (245, 96, 11, PINK, 0.6),
                (1075, 62, 16, SUNNY, 1.1),
                (1035, 96, 11, SKY, 1.7),
            ]
            for sx, sy, sr, scol, ph in stars:
                twinkle = 0.75 + 0.25 * math.sin(t * 5.2 + ph)
                _draw_star(draw, sx, sy + bob, sr * sc * spark_boost * twinkle, scol, alpha=al, rot=t * 0.8 + ph)

    elif vtype == "cestas":
        f_plus = load_font("baloo", 44, weight=800)
        f_q = load_font("baloo", 78, weight=800)
        f_card = load_font("baloo", 38, weight=800)

        baskets = [
            ("basket1", 318, 446, None, None),
            ("basket2", 635, 446, 476, 446),
            ("basket3", 906, 456, 770, 451),
        ]
        for cue_k, bx, by, plus_x, plus_y in baskets:
            vis, sc, al = pop_anim(t, cue_times.get(cue_k))
            if vis:
                if plus_x is not None and plus_y is not None:
                    draw_sticker_text(canvas, (plus_x, plus_y), "+", font=f_plus, fill=SUNNY, stroke_width=8, scale=sc, alpha=al)
                _draw_medallion(canvas, bx, by, 34, "4", BLUE, border_color=GOLD, scale=sc, alpha=al, font_size=38)

        t_ask = cue_times.get("ask_sum")
        t_r12 = cue_times.get("reveal_12")
        t_mul = cue_times.get("reveal_mul")

        if t_ask is not None and t >= t_ask and (t_r12 is None or t < t_r12):
            _, sc, al = pop_anim(t, t_ask)
            jump = abs(math.sin(t * 5.5)) * -12.0
            draw_sticker_text(canvas, (985, 95 + jump), "?", font=f_q, fill=PINK, stroke_width=10, scale=sc, angle=4.0, alpha=al)

        if t_r12 is not None and t >= t_r12 and (t_mul is None or t < t_mul):
            _, sc, al = pop_anim(t, t_r12)
            draw_pastel_card(canvas, (805, 50, 1125, 134), outline=GOLD, radius=30, scale=sc, alpha=al)
            draw_sticker_text(canvas, (965, 92), "4 + 4 + 4 = 12", font=f_card, fill=BLUE, stroke_width=0, scale=sc, alpha=al)

        if t_mul is not None and t >= t_mul:
            _, sc, al = pop_anim(t, t_mul)
            bob = math.sin((t - t_mul) * 3.5) * 3.0
            _draw_soft_glow_cloud(canvas, (960, 105 + bob), w=400, h=106, scale=sc, alpha=al)
            _draw_numberblocks_eq(canvas, (960, 105 + bob), scale=sc, alpha=al)

    elif vtype == "tarta":
        t_fac = cue_times.get("factores")
        t_tar = cue_times.get("tarta_reveal")
        t_p12 = cue_times.get("prod_12")

        f_tag = load_font("nunito", 18, weight=800)
        bx_c, by_c = 1030.0, 109.0

        if t_fac is not None and t >= t_fac and (t_tar is None or t < t_tar):
            _, sc, al = pop_anim(t, t_fac)
            draw_glossy_pill(canvas, (865, 52, 1195, 166), outline=SKY, fill=CREAM_BG, outline_width=4, radius=28, scale=sc, alpha=al)
            tag_y = by_c + (53.0 - by_c) * sc
            draw_glossy_pill(
                canvas,
                (940, 36, 1120, 70),
                outline=BLUE,
                fill=SKY,
                top_fill=(110, 210, 255),
                bot_fill=BLUE,
                outline_width=3,
                radius=17,
                lip_px=4,
                scale=sc,
                alpha=al,
            )
            # Tag center scaled relative to badge center
            tag_box_cx = bx_c
            draw_sticker_text(canvas, (tag_box_cx, tag_y), "FACTORES", font=f_tag, fill=WHITE, stroke_width=0, scale=sc, alpha=al)
            val_y = by_c + (116.0 - by_c) * sc
            draw_sticker_text(canvas, (bx_c, val_y), "3 y 4", font=load_font("baloo", 48, weight=800), fill=BLUE, stroke_width=3, scale=sc, alpha=al)
            for sx_off in (-126.0, 126.0):
                _draw_star(draw, bx_c + sx_off * sc, val_y, 14.0 * sc, SUNNY, alpha=al, rot=t * 0.9)

        if t_tar is not None and t >= t_tar:
            ref_t = t_p12 if (t_p12 is not None and t >= t_p12) else t_tar
            _, sc, al = pop_anim(t, ref_t)
            draw_glossy_pill(canvas, (865, 52, 1195, 166), outline=GOLD, fill=CREAM_BG, outline_width=4, radius=28, scale=sc, alpha=al)
            tag_y = by_c + (53.0 - by_c) * sc
            draw_glossy_pill(
                canvas,
                (940, 36, 1120, 70),
                outline=CORAL,
                fill=GOLD,
                top_fill=SUNNY,
                bot_fill=GOLD,
                outline_width=3,
                radius=17,
                lip_px=4,
                scale=sc,
                alpha=al,
            )
            draw_sticker_text(canvas, (bx_c, tag_y), "PRODUCTO", font=f_tag, fill=WHITE, stroke_width=0, scale=sc, alpha=al)
            val_y = by_c + (116.0 - by_c) * sc
            draw_sticker_text(canvas, (bx_c, val_y), "12", font=load_font("baloo", 56, weight=800), fill=CORAL, stroke_width=3, scale=sc, alpha=al)
            for sx_off in (-118.0, 118.0):
                _draw_star(draw, bx_c + sx_off * sc, val_y, 15.0 * sc, SUNNY, alpha=al, rot=t * 1.1)

    elif vtype == "sixseven":
        beat_hz = 116.0 / 60.0
        beat_pulse = 1.0 + 0.045 * abs(math.sin(math.pi * t * beat_hz))
        f_cube = load_font("baloo", 52, weight=800)
        f_q = load_font("baloo", 74, weight=800)
        f_eq = load_font("baloo", 62, weight=800)
        f_top = load_font("baloo", 35, weight=800)

        cubes = [
            ("cube_20_1", (248, 245), "20", BLUE, -4.0),
            ("cube_20_2", (158, 385), "+ 20", SKY, 3.5),
            ("cube_20_3", (278, 495), "+ 20", CORAL, -3.0),
            ("cube_7", (1060, 290), "+ 7", GOLD, 4.0),
        ]
        for cue_k, pos, txt, col, ang in cubes:
            vis, sc, al = pop_anim(t, cue_times.get(cue_k))
            if vis:
                draw_sticker_text(canvas, pos, txt, font=f_cube, fill=col, stroke_width=9, scale=sc * beat_pulse, angle=ang, alpha=al)

        t_c7 = cue_times.get("cube_7")
        t_r67 = cue_times.get("reveal_67")
        t_grp = cue_times.get("group_3x20")
        t_fin = cue_times.get("final_67")

        if t_c7 is not None and t >= t_c7 and (t_r67 is None or t < t_r67):
            _, sc, al = pop_anim(t, t_c7)
            jump = abs(math.sin(t * 6.0)) * -10.0
            draw_sticker_text(canvas, (1060, 150 + jump), "?", font=f_q, fill=PINK, stroke_width=10, scale=sc, angle=4.0, alpha=al)

        if t_r67 is not None and t >= t_r67:
            _, sc, al = pop_anim(t, t_r67)
            draw_sticker_text(canvas, (1040, 135), "= 67!", font=f_eq, fill=PINK, stroke_width=10, scale=sc * beat_pulse, angle=-3.0, alpha=al)

        if t_grp is not None and t >= t_grp:
            if t_fin is not None and t >= t_fin:
                _, sc, al = pop_anim(t, t_fin)
                draw_glossy_pill(canvas, (440, 26, 840, 94), outline=PINK, fill=CREAM_BG, outline_width=4, radius=34, scale=sc, alpha=al)
                _draw_colored_tokens(
                    canvas,
                    (640, 60),
                    [("3 × 20", BLUE), ("+ 7", GOLD), ("= 67!", PINK)],
                    font=f_top,
                    gap=12,
                    stroke_width=0,
                    scale=sc,
                    alpha=al,
                )
            else:
                _, sc, al = pop_anim(t, t_grp)
                draw_glossy_pill(canvas, (485, 26, 795, 94), outline=BLUE, fill=CREAM_BG, outline_width=4, radius=34, scale=sc, alpha=al)
                _draw_colored_tokens(
                    canvas,
                    (640, 60),
                    [("3 × 20", BLUE), ("= 60", SKY)],
                    font=f_top,
                    gap=12,
                    stroke_width=0,
                    scale=sc,
                    alpha=al,
                )

    elif vtype == "rana":
        t_dob = cue_times.get("doble")
        t_hand = cue_times.get("hand_show")
        t_j5 = cue_times.get("jump_5")
        t_j15 = cue_times.get("jump_15")

        if t_dob is not None and t >= t_dob and (t_hand is None or t < t_hand):
            _, sc, al = pop_anim(t, t_dob)
            draw_glossy_pill(canvas, (65, 42, 435, 158), outline=GREEN, fill=CREAM_BG, outline_width=4, radius=28, scale=sc, alpha=al)
            draw_sticker_text(canvas, (250, 100 + (78 - 100) * sc), "× 2 = DOBLE", font=load_font("baloo", 32, weight=800), fill=GREEN, stroke_width=0, scale=sc, alpha=al)
            draw_sticker_text(canvas, (250, 100 + (126 - 100) * sc), "2 + 2 = 4", font=load_font("baloo", 34, weight=800), fill=BROWN_INK, stroke_width=0, scale=sc, alpha=al)

        if t_j5 is not None and t >= t_j5:
            _, card_sc, card_al = pop_anim(t, t_j5)
            bx_c, by_c = 990.0, 123.0
            draw_glossy_pill(canvas, (735, 42, 1245, 204), outline=GREEN, fill=CREAM_BG, outline_width=4, radius=28, scale=card_sc, alpha=card_al)

            is_15 = t_j15 is not None and t >= t_j15
            hdr_txt = "3 × 5 = 15!" if is_15 else "× 5 · Dedos de la mano"
            hdr_col = CORAL if is_15 else GREEN
            hdr_top = (255, 128, 128) if is_15 else (95, 225, 140)
            draw_glossy_pill(
                canvas,
                (820, 25, 1160, 59),
                outline=hdr_col,
                fill=hdr_col,
                top_fill=hdr_top,
                bot_fill=hdr_col,
                outline_width=3,
                radius=17,
                lip_px=4,
                scale=card_sc,
                alpha=card_al,
            )
            tag_y = by_c + (42.0 - by_c) * card_sc
            draw_sticker_text(canvas, (bx_c, tag_y), hdr_txt, font=load_font("nunito", 19, weight=800), fill=WHITE, stroke_width=0, scale=card_sc, alpha=card_al)

            # Ponto inicial 0 em (778, 156) e arcos suaves em 2x (arcos primeiro, medalhões por cima)
            p0_x = bx_c + (778.0 - bx_c) * card_sc
            p_y = by_c + (156.0 - by_c) * card_sc

            steps = [
                ("jump_5", 778.0, 885.0, "5", BLUE, GOLD, 23, 27),
                ("jump_10", 885.0, 1015.0, "10", BLUE, GOLD, 23, 27),
                ("jump_15", 1015.0, 1155.0, "15", CORAL, PINK, 30, 34),
            ]
            step_states = [(ck, ax0, ax1, lbl, tcol, bcol, mr, mfs, *pop_anim(t, cue_times.get(ck))) for ck, ax0, ax1, lbl, tcol, bcol, mr, mfs in steps]
            for ck, ax0, ax1, lbl, tcol, bcol, mr, mfs, vis, sc, al in step_states:
                if vis:
                    sx0 = bx_c + (ax0 - bx_c) * card_sc
                    sx1 = bx_c + (ax1 - bx_c) * card_sc
                    _draw_smooth_jump_arc(canvas, sx0, sx1, p_y, 50.0, GREEN, scale=sc * card_sc, alpha=al)
            _draw_medallion(canvas, p0_x, p_y, 17, "0", BROWN_INK, border_color=GREEN, scale=card_sc, alpha=card_al, font_size=21)
            for ck, ax0, ax1, lbl, tcol, bcol, mr, mfs, vis, sc, al in step_states:
                if vis:
                    sx1 = bx_c + (ax1 - bx_c) * card_sc
                    _draw_medallion(canvas, sx1, p_y, mr, lbl, tcol, border_color=bcol, scale=sc * card_sc, alpha=al, font_size=mfs)

    elif vtype == "outro":
        t_cel = cue_times.get("celebrate", 0.0)
        vis, sc, al = pop_anim(t, t_cel)
        if vis:
            bob = math.sin(t * 3.0) * 3.0
            draw_sticker_text(
                canvas,
                (640, 66 + bob),
                "¡Bravo, Maitê!",
                font=load_font("baloo", 58, weight=800),
                fill=CORAL,
                stroke_width=10,
                scale=sc,
                angle=-1.5,
                alpha=al,
            )

        # Confetes pastéis suaves
        confetti_cols = [SUNNY, PINK, SKY, GREEN, PURPLE]
        for i in range(20):
            cx = (i * 67 + int(t * (22 + (i % 5) * 7))) % WIDTH
            cy = (i * 89 + int(t * (70 + (i % 4) * 18))) % 560
            col = confetti_cols[i % len(confetti_cols)]
            draw.ellipse([cx - 6, cy - 6, cx + 6, cy + 6], fill=_rgba(col, 0.85))

        # 4 badges 3D glossy compactos com círculo colorido numerado à esquerda
        stickers = [
            (136, 232, "1", "Cestas 3×4", CORAL, 0.35),
            (136, 336, "2", "Tarta = 12", GOLD, 0.65),
            (1144, 232, "3", "Canción 67", PINK, 0.95),
            (1144, 336, "4", "Rana × 5", GREEN, 1.25),
        ]
        for sx, sy, num, lbl, col, delay in stickers:
            v, msc, mal = pop_anim(t, t_cel + delay)
            if v:
                _draw_outro_badge(canvas, (sx, sy), num, lbl, col, scale=msc, alpha=mal)


def _prep_ken_burns_source(img_path: Path) -> Image.Image:
    with Image.open(img_path) as raw:
        im = raw.convert("RGB")
    scale = max(WIDTH / im.width, HEIGHT / im.height)
    nw = max(WIDTH, int(round(im.width * scale)))
    nh = max(HEIGHT, int(round(im.height * scale)))
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    left = (nw - WIDTH) // 2
    top = (nh - HEIGHT) // 2
    return im.crop((left, top, left + WIDTH, top + HEIGHT))


def _sample_ken_burns(src: Image.Image, prog: float, zoom_in: bool = True) -> Image.Image:
    """Respiração centrada suave (1.00 -> 1.02) preservando alinhamento exato com ilustrações."""
    sw, sh = src.size
    e = ease_in_out(prog)
    zoom = (1.0 + 0.02 * e) if zoom_in else (1.02 - 0.02 * e)
    win_w = sw / zoom
    win_h = sh / zoom
    x0 = (sw - win_w) * 0.5
    y0 = (sh - win_h) * 0.5
    return src.transform(
        (WIDTH, HEIGHT),
        Image.Transform.EXTENT,
        (x0, y0, x0 + win_w, y0 + win_h),
        resample=Image.Resampling.BILINEAR,
    )


def create_flow_overlay(scene: dict, subtitle_text: str, out_png: Path) -> Path:
    img = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    draw_kids_subtitle(img, subtitle_text)
    img.save(out_png, "PNG")
    return out_png


def render_flow_scene(
    clip_path: Path,
    scene: dict,
    audio_path: Path,
    scene_dur: float,
    out_mp4: Path,
    subtitle_timeline: list[tuple[float, float, str]] | None = None,
) -> None:
    overlay_png = TMP_DIR / f"{scene['id']}_overlay.png"
    first_sub = (
        subtitle_timeline[0][2]
        if subtitle_timeline
        else (scene.get("segments", [{}])[0].get("subtitle") or scene.get("title", ""))
    )
    create_flow_overlay(scene, first_sub, overlay_png)
    fade_out_st = max(0.0, scene_dur - 0.25)
    vf = (
        f"[0:v]scale={WIDTH}:{HEIGHT}:force_original_aspect_ratio=increase,"
        f"crop={WIDTH}:{HEIGHT},setsar=1,fps={FPS},trim=0:{scene_dur:.3f},setpts=PTS-STARTPTS[base];"
        f"[base][1:v]overlay=0:0:shortest=1,"
        f"fade=t=in:st=0:d=0.25,fade=t=out:st={fade_out_st:.3f}:d=0.25,format=yuv420p[vout];"
        f"[2:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo,"
        f"apad=pad_dur=0.5,atrim=0:{scene_dur:.3f},asetpts=PTS-STARTPTS[aout]"
    )
    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-stream_loop",
            "-1",
            "-i",
            str(clip_path),
            "-loop",
            "1",
            "-framerate",
            str(FPS),
            "-i",
            str(overlay_png),
            "-i",
            str(audio_path),
            "-filter_complex",
            vf,
            "-map",
            "[vout]",
            "-map",
            "[aout]",
            "-t",
            f"{scene_dur:.3f}",
            "-c:v",
            "libx264",
            "-preset",
            "fast",
            "-crf",
            "20",
            "-pix_fmt",
            "yuv420p",
            "-c:a",
            "aac",
            "-b:a",
            "128k",
            str(out_mp4),
        ]
    )


def render_animated_scene(
    scene: dict,
    audio_path: Path,
    scene_dur: float,
    out_mp4: Path,
    scene_index: int = 0,
    cue_times: dict[str, float] | None = None,
    subtitle_timeline: list[tuple[float, float, str]] | None = None,
) -> str:
    if cue_times is None or subtitle_timeline is None:
        syn_cues, syn_subs = synthetic_timelines_for_test(scene, scene_dur)
        cue_times = cue_times or syn_cues
        subtitle_timeline = subtitle_timeline or syn_subs

    clip_path = CLIPS_DIR / f"{scene['id']}.mp4"
    if clip_path.exists():
        render_flow_scene(clip_path, scene, audio_path, scene_dur, out_mp4, subtitle_timeline=subtitle_timeline)
        return "flow"

    img_names = scene.get("images") or []
    if not img_names:
        raise FileNotFoundError(f"Nenhuma imagem configurada para {scene['id']}")
    sources = [_prep_ken_burns_source(ILUST_DIR / name) for name in img_names]

    total_frames = max(1, int(round(scene_dur * FPS)))
    fade_out_st = max(0.0, scene_dur - 0.25)

    vf = (
        f"[0:v]fade=t=in:st=0:d=0.25,fade=t=out:st={fade_out_st:.3f}:d=0.25,format=yuv420p[vout];"
        f"[1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo,"
        f"apad=pad_dur=0.6,atrim=0:{scene_dur:.3f},asetpts=PTS-STARTPTS[aout]"
    )

    cmd = [
        "ffmpeg",
        "-y",
        "-loglevel",
        "error",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "-s",
        f"{WIDTH}x{HEIGHT}",
        "-r",
        str(FPS),
        "-i",
        "pipe:0",
        "-i",
        str(audio_path),
        "-filter_complex",
        vf,
        "-map",
        "[vout]",
        "-map",
        "[aout]",
        "-t",
        f"{scene_dur:.3f}",
        "-c:v",
        "libx264",
        "-preset",
        "fast",
        "-crf",
        "20",
        "-pix_fmt",
        "yuv420p",
        "-c:a",
        "aac",
        "-b:a",
        "128k",
        str(out_mp4),
    ]

    # Crossfade de 0.4s sincronizado com cue da cena (cena3 -> tarta_reveal, cena5 -> hand_show)
    switch_cue = "tarta_reveal" if scene["id"] == "cena3" else ("hand_show" if scene["id"] == "cena5" else None)
    switch_t = cue_times.get(switch_cue, scene_dur * 0.50) if switch_cue else scene_dur * 0.50
    xfade_d = 0.40

    ffmpeg_log = TMP_DIR / f"{scene['id']}_ffmpeg.log"
    with ffmpeg_log.open("wb") as log_f:
        proc = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE,
            stdout=subprocess.DEVNULL,
            stderr=log_f,
        )
        assert proc.stdin is not None

        try:
            for frame_idx in range(total_frames):
                t = frame_idx / FPS
                prog = t / max(0.01, scene_dur)

                if len(sources) == 1:
                    frame_rgb = _sample_ken_burns(sources[0], prog, zoom_in=(scene_index % 2 == 0))
                else:
                    half_start = max(0.0, switch_t)
                    half_end = min(scene_dur, half_start + xfade_d)
                    if t <= half_start:
                        frame_rgb = _sample_ken_burns(sources[0], clamp01(t / max(0.1, half_end)), zoom_in=True)
                    elif t >= half_end:
                        rem = max(0.1, scene_dur - half_start)
                        frame_rgb = _sample_ken_burns(sources[1], clamp01((t - half_start) / rem), zoom_in=False)
                    else:
                        alpha = ease_in_out((t - half_start) / max(0.01, xfade_d))
                        f0 = _sample_ken_burns(sources[0], clamp01(t / max(0.1, half_end)), zoom_in=True)
                        rem = max(0.1, scene_dur - half_start)
                        f1 = _sample_ken_burns(sources[1], clamp01((t - half_start) / rem), zoom_in=False)
                        frame_rgb = Image.blend(f0, f1, alpha)

                canvas = frame_rgb.convert("RGBA")
                draw_scene_graphics(canvas, scene, t, scene_dur, cue_times)
                sub_txt, sub_alpha = active_subtitle(subtitle_timeline, t)
                draw_kids_subtitle(canvas, sub_txt, alpha_scale=sub_alpha, bottom_margin=16)

                proc.stdin.write(canvas.convert("RGB").tobytes())
            proc.stdin.close()
        except BrokenPipeError:
            pass

        proc.wait()

    if proc.returncode != 0:
        err_txt = ffmpeg_log.read_text(encoding="utf-8", errors="replace")[-1200:]
        raise RuntimeError(f"ffmpeg pipe falhou em {scene['id']} ({proc.returncode}):\n{err_txt}")
    return "ilustracao_animada"


def _synth_chord_bed(t: np.ndarray, bpm: float) -> np.ndarray:
    """Progressão suave C - G - Am - F a 104 BPM com timbres quentes."""
    chords = [
        (261.63, 329.63, 392.00, 130.81),
        (196.00, 246.94, 293.66, 98.00),
        (220.00, 261.63, 329.63, 110.00),
        (174.61, 220.00, 261.63, 87.31),
    ]
    beat_dur = 60.0 / bpm
    bar_dur = beat_dur * 4.0
    out = np.zeros_like(t)

    bar_idx = np.floor(t / bar_dur).astype(int) % len(chords)
    bar_local = np.mod(t, bar_dur) / bar_dur
    pad_env = np.sin(np.pi * np.clip(bar_local, 0.0, 1.0)) ** 0.35

    for idx, (f1, f2, f3, fb) in enumerate(chords):
        mask = bar_idx == idx
        if not np.any(mask):
            continue
        tm = t[mask]
        chord_sig = (
            0.22 * np.sin(2 * np.pi * f1 * tm)
            + 0.18 * np.sin(2 * np.pi * f2 * tm)
            + 0.15 * np.sin(2 * np.pi * f3 * tm)
            + 0.20 * np.sin(2 * np.pi * fb * tm)
        )
        out[mask] += chord_sig * pad_env[mask]

    eighth_dur = beat_dur * 0.5
    step_idx = np.floor(t / eighth_dur).astype(int)
    step_local = np.mod(t, eighth_dur)
    pluck_env = np.exp(-step_local * 11.0) * (1.0 - np.exp(-step_local * 220.0))
    arp_pattern = [0, 1, 2, 1, 0, 2, 1, 2]
    for idx, chord in enumerate(chords):
        for pat_pos, note_slot in enumerate(arp_pattern):
            mask = (bar_idx == idx) & ((step_idx % 8) == pat_pos)
            if not np.any(mask):
                continue
            freq = chord[note_slot] * 2.0
            tm = t[mask]
            out[mask] += 0.16 * np.sin(2 * np.pi * freq * tm) * pluck_env[mask]

    return out


def _synth_beat67(t: np.ndarray, bpm: float = 116.0) -> np.ndarray:
    """Batida escolar animada a 116 BPM para a cena da canção do 67."""
    beat_dur = 60.0 / bpm
    bar_dur = beat_dur * 4.0
    beat_idx = np.floor(t / beat_dur).astype(int) % 4
    beat_local = np.mod(t, beat_dur)
    eighth_local = np.mod(t, beat_dur * 0.5)

    out = np.zeros_like(t)

    kick_mask = (beat_idx == 0) | (beat_idx == 2)
    kt = beat_local[kick_mask]
    kick_freq = 55.0 + 95.0 * np.exp(-kt * 28.0)
    out[kick_mask] += 0.45 * np.sin(2 * np.pi * kick_freq * kt) * np.exp(-kt * 14.0)

    rng = np.random.default_rng(67)
    noise = rng.standard_normal(len(t))
    b_bp, a_bp = signal.butter(2, [900.0 / (SAMPLE_RATE * 0.5), 4200.0 / (SAMPLE_RATE * 0.5)], btype="bandpass")
    clap_noise = signal.lfilter(b_bp, a_bp, noise)
    clap_mask = (beat_idx == 1) | (beat_idx == 3)
    ct = beat_local[clap_mask]
    out[clap_mask] += 0.30 * clap_noise[clap_mask] * np.exp(-ct * 22.0)

    b_hp, a_hp = signal.butter(2, 5500.0 / (SAMPLE_RATE * 0.5), btype="highpass")
    hat_noise = signal.lfilter(b_hp, a_hp, noise)
    out += 0.08 * hat_noise * np.exp(-eighth_local * 45.0)

    chords = [
        (130.81, 523.25, 659.25, 783.99),
        (98.00, 392.00, 493.88, 587.33),
        (110.00, 440.00, 523.25, 659.25),
        (87.31, 349.23, 440.00, 523.25),
    ]
    bar_idx = np.floor(t / bar_dur).astype(int) % len(chords)
    step_idx = np.floor(t / (beat_dur * 0.5)).astype(int)
    mel_env = np.exp(-eighth_local * 9.5) * (1.0 - np.exp(-eighth_local * 260.0))

    for idx, (fb, m1, m2, m3) in enumerate(chords):
        mask = bar_idx == idx
        if not np.any(mask):
            continue
        tm = t[mask]
        bl = beat_local[mask]
        out[mask] += 0.22 * np.sin(2 * np.pi * fb * tm) * np.exp(-bl * 4.5)
        mel_notes = [m1, m2, m3, m2, m3, m1, m2, m3]
        for slot, mfreq in enumerate(mel_notes):
            sm = mask & ((step_idx % 8) == slot)
            if np.any(sm):
                out[sm] += 0.20 * np.sin(2 * np.pi * mfreq * t[sm]) * mel_env[sm]

    return out


def build_soundtrack_wav(scene_intervals: list[dict], total_dur: float, out_wav: Path) -> Path:
    """Gera trilha cinematográfica 44.1kHz estéreo com 104 BPM normal e 116 BPM na cena4."""
    n_samples = max(1, int(round(total_dur * SAMPLE_RATE)))
    t = np.arange(n_samples, dtype=np.float64) / SAMPLE_RATE

    bed_normal = _synth_chord_bed(t, bpm=104.0)
    bed_beat67 = _synth_beat67(t, bpm=116.0)

    beat_weight = np.zeros(n_samples, dtype=np.float64)
    sung_mask = np.zeros(n_samples, dtype=np.float64)
    xfade_s = 0.45

    for item in scene_intervals:
        st = item["start"]
        en = item["end"]
        w = np.clip((t - (st - xfade_s * 0.5)) / xfade_s, 0.0, 1.0) * np.clip(
            ((en + xfade_s * 0.5) - t) / xfade_s, 0.0, 1.0
        )
        if item.get("has_sung_track"):
            sung_mask = np.maximum(sung_mask, w)
        elif item.get("music_style") == "beat67":
            beat_weight = np.maximum(beat_weight, w)

    gain_curve = (0.14 * (1.0 - beat_weight) + 0.18 * beat_weight) * (1.0 - sung_mask)

    mono = bed_normal * (1.0 - beat_weight) + bed_beat67 * beat_weight
    b_lp, a_lp = signal.butter(2, 6800.0 / (SAMPLE_RATE * 0.5), btype="lowpass")
    mono = signal.lfilter(b_lp, a_lp, mono)

    peak = float(np.max(np.abs(mono))) or 1.0
    mono = (mono / peak) * 0.85 * gain_curve

    fi = min(n_samples, int(0.8 * SAMPLE_RATE))
    fo = min(n_samples, int(1.4 * SAMPLE_RATE))
    if fi > 0:
        mono[:fi] *= np.linspace(0.0, 1.0, fi)
    if fo > 0:
        mono[-fo:] *= np.linspace(1.0, 0.0, fo)

    delayed = np.roll(mono, int(0.008 * SAMPLE_RATE))
    left = np.clip(mono * 0.96 + delayed * 0.06, -0.98, 0.98)
    right = np.clip(mono * 0.94 - delayed * 0.06, -0.98, 0.98)
    stereo_i16 = np.stack([left, right], axis=1)
    stereo_i16 = np.round(stereo_i16 * 32767.0).astype(np.int16)

    wavfile.write(str(out_wav), SAMPLE_RATE, stereo_i16)
    return out_wav


def find_music_file(scene_intervals: list[dict], total_dur: float) -> tuple[Path, bool]:
    """Prioriza musica/trilha_usuario.*, senão gera musica/trilha_cinematografica.wav."""
    exts = {".mp3", ".wav", ".m4a", ".ogg"}
    user_tracks = sorted(
        p
        for p in MUSICA_DIR.iterdir()
        if p.is_file() and p.stem.lower().startswith("trilha_usuario") and p.suffix.lower() in exts
    )
    if user_tracks:
        return user_tracks[0], True

    synth_wav = MUSICA_DIR / "trilha_cinematografica.wav"
    build_soundtrack_wav(scene_intervals, total_dur, synth_wav)
    return synth_wav, False


def collect_sfx_events(scene_intervals: list[dict]) -> list[tuple[Path, float, float]]:
    """Fallback de SFX para --self-test ou cenas sem eventos por segmento."""
    events: list[tuple[Path, float, float]] = []
    star = SFX_DIR / "star_chime.wav"
    coin = SFX_DIR / "coin_bling.wav"
    for item in scene_intervals:
        if item["id"] == "cena4" and coin.exists():
            events.append((coin, item["start"] + 0.5, 0.24))
        elif item["id"] == "cena1" and star.exists():
            events.append((star, item["start"] + 0.2, 0.22))
    return events


def mix_audio_tracks(
    video_in: Path,
    music_path: Path,
    is_user_music: bool,
    sfx_events: list[tuple[Path, float, float]],
    video_out: Path,
) -> None:
    total_dur = ffprobe_duration(video_in)
    fade_st = max(0.0, total_dur - 1.4)

    cmd = ["ffmpeg", "-y", "-i", str(video_in)]
    if is_user_music:
        cmd.extend(["-stream_loop", "-1", "-i", str(music_path)])
        mus_filter = (
            f"[1:a]aresample={SAMPLE_RATE},aformat=sample_fmts=fltp:channel_layouts=stereo,"
            f"volume=0.14,atrim=0:{total_dur:.3f},afade=t=in:st=0:d=0.6,"
            f"afade=t=out:st={fade_st:.3f}:d=1.4[mus]"
        )
    else:
        cmd.extend(["-i", str(music_path)])
        mus_filter = (
            f"[1:a]aresample={SAMPLE_RATE},aformat=sample_fmts=fltp:channel_layouts=stereo,"
            f"atrim=0:{total_dur:.3f}[mus]"
        )

    filters = [
        f"[0:a]aresample={SAMPLE_RATE},aformat=sample_fmts=fltp:channel_layouts=stereo,volume=1.0[voice]",
        mus_filter,
    ]
    mix_labels = ["[voice]", "[mus]"]

    for idx, (sfx_path, delay_s, vol) in enumerate(sfx_events, start=2):
        cmd.extend(["-i", str(sfx_path)])
        delay_ms = max(0, int(round(delay_s * 1000)))
        lbl = f"[sfx{idx}]"
        filters.append(
            f"[{idx}:a]aresample={SAMPLE_RATE},aformat=sample_fmts=fltp:channel_layouts=stereo,"
            f"volume={vol:.2f},adelay={delay_ms}|{delay_ms}{lbl}"
        )
        mix_labels.append(lbl)

    filters.append(
        f"{''.join(mix_labels)}amix=inputs={len(mix_labels)}:duration=first:dropout_transition=2:normalize=0,loudnorm=I=-15:TP=-1.5:LRA=11,aresample={SAMPLE_RATE},alimiter=limit=0.70:attack=2:release=50:level=disabled[aout]"
    )

    cmd.extend(
        [
            "-filter_complex",
            ";".join(filters),
            "-map",
            "0:v",
            "-map",
            "[aout]",
            "-c:v",
            "copy",
            "-c:a",
            "aac",
            "-b:a",
            "128k",
            str(video_out),
        ]
    )
    run_cmd(cmd)


def run_self_test(roteiro: dict) -> None:
    ensure_dirs()
    ensure_kids_fonts()
    st_dir = TMP_DIR / "selftest"
    if st_dir.exists():
        shutil.rmtree(st_dir)
    st_dir.mkdir(parents=True, exist_ok=True)

    try:
        clip_syn = st_dir / "clip_4s.mp4"
        music_syn = st_dir / "music_syn.wav"
        flow_mp4 = st_dir / "scene_flow.mp4"
        anim_mp4 = st_dir / "scene_anim.mp4"
        mixed_mp4 = st_dir / "mixed.mp4"

        run_cmd(
            [
                "ffmpeg",
                "-y",
                "-f",
                "lavfi",
                "-i",
                "testsrc2=size=1280x720:rate=24:duration=4",
                "-c:v",
                "libx264",
                "-pix_fmt",
                "yuv420p",
                str(clip_syn),
            ]
        )

        audio_test = st_dir / "speech_3s.wav"
        run_cmd(
            [
                "ffmpeg",
                "-y",
                "-f",
                "lavfi",
                "-i",
                "sine=frequency=330:duration=3",
                str(audio_test),
            ]
        )

        cena1 = roteiro["scenes"][0]
        cena4 = next((s for s in roteiro["scenes"] if s["id"] == "cena4"), roteiro["scenes"][0])
        audio_dur = ffprobe_duration(audio_test)
        scene_dur = audio_dur + 0.5

        render_flow_scene(clip_syn, cena1, audio_test, scene_dur, flow_mp4)
        mode_anim = render_animated_scene(cena4, audio_test, scene_dur, anim_mp4, scene_index=3)
        assert mode_anim in ("ilustracao_animada", "flow")

        intervals = [{"id": "cena4", "start": 0.0, "end": scene_dur, "music_style": "beat67"}]
        build_soundtrack_wav(intervals, scene_dur, music_syn)
        sfx_list = collect_sfx_events(intervals)
        mix_audio_tracks(anim_mp4, music_syn, False, sfx_list, mixed_mp4)

        info = ffprobe_json(mixed_mp4)
        streams = info.get("streams", [])
        v_streams = [s for s in streams if s.get("codec_type") == "video"]
        a_streams = [s for s in streams if s.get("codec_type") == "audio"]
        dur = float(info["format"]["duration"])

        if not v_streams or not a_streams:
            raise AssertionError("Self-test falhou: stream de vídeo ou áudio ausente.")
        if v_streams[0].get("width") != WIDTH or v_streams[0].get("height") != HEIGHT:
            raise AssertionError(f"Resolução inesperada no self-test: {v_streams[0]}")
        if dur <= 2.0:
            raise AssertionError(f"Duração inválida no self-test: {dur}")

        print(
            f"[SELF-TEST OK] Design infantil + Flow + Trilha(104/116BPM) + SFX: "
            f"{WIDTH}x{HEIGHT}, dur={dur:.2f}s, streams=video+audio"
        )
    finally:
        shutil.rmtree(st_dir, ignore_errors=True)


def build_pilot(roteiro: dict, regen_audio: bool) -> None:
    ensure_dirs()
    ensure_kids_fonts()
    prepare_ingredients()
    warm_tts()
    hashes = load_tts_hashes()

    scenes_meta: list[dict] = []
    scene_intervals: list[dict] = []
    all_sfx_events: list[tuple[Path, float, float]] = []
    modes_used: set[str] = set()
    concat_lines: list[str] = []
    t_cursor = 0.0

    song_tempo = max(0.75, min(1.0, float(roteiro.get("song_tempo", 0.86))))
    effective_bpm = round(108.0 * song_tempo, 2)
    song_interval: list[float] | None = None
    explain_intervals: list[dict[str, object]] = []

    for idx, scene in enumerate(roteiro["scenes"]):
        sid = scene["id"]
        voice_wav, audio_dur, cue_times, sub_timeline, scene_sfx = build_scene_audio(
            scene, regen=regen_audio, hashes=hashes, song_tempo=song_tempo
        )
        scene_dur = audio_dur
        scene_mp4 = TMP_DIR / f"{sid}.mp4"

        mode = render_animated_scene(
            scene=scene,
            audio_path=voice_wav,
            scene_dur=scene_dur,
            out_mp4=scene_mp4,
            scene_index=idx,
            cue_times=cue_times,
            subtitle_timeline=sub_timeline,
        )

        for sfx_path, rel_t, vol in scene_sfx:
            all_sfx_events.append((sfx_path, t_cursor + rel_t, vol))

        modes_used.add(mode)
        concat_lines.append(f"file '{scene_mp4.name}'")
        real_dur = ffprobe_duration(scene_mp4)
        has_sung_track = (
            scene.get("music_style") == "beat67" and (MUSICA_DIR / "cancao_67.mp3").exists()
        )
        if has_sung_track:
            song_offset = sub_timeline[1][0] if len(sub_timeline) > 1 else 0.0
            song_interval = [round(t_cursor + song_offset, 3), round(t_cursor + real_dur, 3)]
        else:
            kind = "intro" if sid == "cena1" else ("outro" if sid == "cena6" else "explain")
            explain_intervals.append(
                {
                    "id": sid,
                    "kind": kind,
                    "start": round(t_cursor, 3),
                    "end": round(t_cursor + real_dur, 3),
                }
            )
        scene_intervals.append(
            {
                "id": sid,
                "start": t_cursor,
                "end": t_cursor + real_dur,
                "music_style": scene.get("music_style", "normal"),
                "has_sung_track": has_sung_track,
            }
        )
        scenes_meta.append(
            {
                "id": sid,
                "mode": mode,
                "start_s": round(t_cursor, 3),
                "end_s": round(t_cursor + real_dur, 3),
                "audio_duration_s": round(audio_dur, 3),
                "scene_duration_s": round(real_dur, 3),
                "cue_times": cue_times,
            }
        )
        t_cursor += real_dur

    concat_txt = TMP_DIR / "concat.txt"
    concat_txt.write_text("\n".join(concat_lines) + "\n", encoding="utf-8")

    joined_mp4 = TMP_DIR / "joined.mp4"
    run_cmd(
        ["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", concat_txt.name, "-c", "copy", joined_mp4.name],
        cwd=TMP_DIR,
    )

    total_joined = ffprobe_duration(joined_mp4)
    music_file, is_user_music = find_music_file(scene_intervals, total_joined)

    final_src = TMP_DIR / "mixed.mp4"
    mix_audio_tracks(joined_mp4, music_file, is_user_music, all_sfx_events, final_src)

    out_mp4 = OUT_DIR / "mat-mult-piloto.mp4"
    out_ogv = OUT_DIR / "mat-mult-piloto.ogv"

    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(final_src),
            "-c:v",
            "libx264",
            "-crf",
            "22",
            "-pix_fmt",
            "yuv420p",
            "-c:a",
            "aac",
            "-b:a",
            "128k",
            "-movflags",
            "+faststart",
            str(out_mp4),
        ]
    )
    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(final_src),
            "-vf",
            "scale=854:480:force_original_aspect_ratio=decrease,pad=854:480:(ow-iw)/2:(oh-ih)/2,fps=24",
            "-c:v",
            "libtheora",
            "-q:v",
            "5",
            "-c:a",
            "libvorbis",
            "-ac",
            "1",
            "-q:a",
            "4",
            str(out_ogv),
        ]
    )

    overall_mode = next(iter(modes_used)) if len(modes_used) == 1 else "misto"
    total_dur = ffprobe_duration(out_mp4)
    song_source = "real_mp3" if (MUSICA_DIR / "cancao_67.mp3").exists() else "synth"
    manifest = {
        "mode": overall_mode,
        "has_music": True,
        "music_source": music_file.name,
        "song_source": song_source,
        "song_tempo": song_tempo,
        "effective_bpm": effective_bpm,
        "song_interval": song_interval,
        "explain_intervals": explain_intervals,
        "sfx_count": len(all_sfx_events),
        "total_duration_s": round(total_dur, 3),
        "mp4_bytes": out_mp4.stat().st_size,
        "ogv_bytes": out_ogv.stat().st_size,
        "scenes": scenes_meta,
    }
    manifest_path = OUT_DIR / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    pack_out_dir = REPO_ROOT / "tools" / "video-packs" / "mat-mult" / "out"
    pack_out_dir.mkdir(parents=True, exist_ok=True)
    pack_mp4 = pack_out_dir / "mat-mult.mp4"
    pack_ogv = pack_out_dir / "mat-mult.ogv"
    meta_mp4 = pack_mp4 if pack_mp4.exists() else out_mp4
    meta_ogv = pack_ogv if pack_ogv.exists() else out_ogv
    build_meta = {
        "topic_id": "mat-mult",
        "song_source": song_source,
        "song_tempo": song_tempo,
        "effective_bpm": effective_bpm,
        "song_interval": song_interval,
        "explain_intervals": explain_intervals,
        "total_duration_s": round(ffprobe_duration(meta_mp4), 3),
        "sha256_mp4": _sha256_file(meta_mp4),
        "sha256_ogv": _sha256_file(meta_ogv),
    }
    (pack_out_dir / "build_meta.json").write_text(
        json.dumps(build_meta, indent=2, ensure_ascii=False) + "\n",
        encoding="utf-8",
    )

    print(
        f"[OK] Piloto gerado ({overall_mode}, has_music=True, sfx={len(all_sfx_events)}): "
        f"{total_dur:.2f}s | mp4={manifest['mp4_bytes']}B | ogv={manifest['ogv_bytes']}B"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Montador cinematográfico infantil do piloto de Matemática")
    parser.add_argument("--regen-audio", action="store_true", help="Regerar áudios TTS")
    parser.add_argument("--self-test", action="store_true", help="Testar animação + Flow + música + SFX")
    args = parser.parse_args()

    roteiro = json.loads((BASE_DIR / "roteiro.json").read_text(encoding="utf-8"))
    if args.self_test:
        run_self_test(roteiro)
    else:
        build_pilot(roteiro, regen_audio=args.regen_audio)


if __name__ == "__main__":
    main()
