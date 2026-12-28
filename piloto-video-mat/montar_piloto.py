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
from PIL import Image, ImageDraw, ImageFont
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

_FONT_CACHE: dict[tuple[str, int, int], ImageFont.FreeTypeFont] = {}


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
    return font_obj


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


def _decode_mp3_stereo_i16(audio_path: Path) -> np.ndarray:
    proc = subprocess.run(
        [
            "ffmpeg",
            "-v",
            "error",
            "-i",
            str(audio_path),
            "-f",
            "s16le",
            "-ac",
            "2",
            "-ar",
            str(SAMPLE_RATE),
            "pipe:1",
        ],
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
    scene: dict, regen: bool, hashes: dict[str, str]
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
    """Desenha texto/número estilo adesivo com contorno branco grosso, sombra quente, escala e inclinação."""
    if scale <= 0.02 or alpha <= 0.02 or not text:
        return
    dummy = ImageDraw.Draw(canvas)
    bb = dummy.textbbox((0, 0), text, font=font, stroke_width=stroke_width)
    tw = bb[2] - bb[0]
    th = bb[3] - bb[1]
    pad = stroke_width + 18
    pw = max(8, tw + 2 * pad)
    ph = max(8, th + 2 * pad)

    patch = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    pd = ImageDraw.Draw(patch, "RGBA")
    ox = pad - bb[0]
    oy = pad - bb[1]

    # Sombra quente suave apenas para texto adesivo solto (stroke_width > 0)
    if stroke_width > 0:
        sh_a = int(105 * alpha)
        pd.text(
            (ox, oy + 5),
            text,
            font=font,
            fill=(WARM_SHADOW[0], WARM_SHADOW[1], WARM_SHADOW[2], sh_a),
            stroke_width=stroke_width,
            stroke_fill=(WARM_SHADOW[0], WARM_SHADOW[1], WARM_SHADOW[2], sh_a),
        )
    # Texto com contorno branco grosso
    pd.text(
        (ox, oy),
        text,
        font=font,
        fill=_rgba(fill, alpha),
        stroke_width=stroke_width,
        stroke_fill=_rgba(stroke_fill, alpha),
    )

    if abs(scale - 1.0) > 0.01:
        nw = max(2, int(round(pw * scale)))
        nh = max(2, int(round(ph * scale)))
        patch = patch.resize((nw, nh), Image.Resampling.BICUBIC)
    if abs(angle) > 0.15:
        patch = patch.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)

    px = int(round(pos[0] - patch.width * 0.5))
    py = int(round(pos[1] - patch.height * 0.5))
    canvas.alpha_composite(patch, dest=(px, py))


def draw_pastel_card(
    canvas: Image.Image,
    box: tuple[int, int, int, int],
    outline: tuple[int, int, int] = GOLD,
    fill: tuple[int, int, int] = CREAM_BG,
    outline_width: int = 5,
    radius: int = 30,
    scale: float = 1.0,
    alpha: float = 1.0,
) -> None:
    """Adesivo creme #FFFDF5 arredondado com borda quente e sombra suave."""
    if scale <= 0.02 or alpha <= 0.02:
        return
    x0, y0, x1, y1 = box
    w = max(10, x1 - x0)
    h = max(10, y1 - y0)
    pad = 14
    patch = Image.new("RGBA", (w + 2 * pad, h + 2 * pad), (0, 0, 0, 0))
    pd = ImageDraw.Draw(patch, "RGBA")

    pd.rounded_rectangle(
        [pad, pad + 6, pad + w, pad + h + 6],
        radius=radius,
        fill=(WARM_SHADOW[0], WARM_SHADOW[1], WARM_SHADOW[2], int(85 * alpha)),
    )
    pd.rounded_rectangle(
        [pad, pad, pad + w, pad + h],
        radius=radius,
        fill=(fill[0], fill[1], fill[2], int(246 * alpha)),
        outline=(outline[0], outline[1], outline[2], int(255 * alpha)),
        width=outline_width,
    )

    if abs(scale - 1.0) > 0.01:
        nw = max(4, int(round(patch.width * scale)))
        nh = max(4, int(round(patch.height * scale)))
        patch = patch.resize((nw, nh), Image.Resampling.BICUBIC)

    cx = (x0 + x1) * 0.5
    cy = (y0 + y1) * 0.5
    canvas.alpha_composite(patch, dest=(int(round(cx - patch.width * 0.5)), int(round(cy - patch.height * 0.5))))


def draw_kids_subtitle(
    canvas: Image.Image, text: str, alpha_scale: float = 1.0, bottom_margin: int = 16
) -> None:
    """Pílula creme #FFFDF5 na borda inferior com borda dourada 3px e Nunito ExtraBold 25pt."""
    if not text or alpha_scale <= 0.02:
        return
    draw = ImageDraw.Draw(canvas, "RGBA")
    font = load_font("nunito", 25, weight=800)
    bb = draw.textbbox((0, 0), text, font=font)
    tw = bb[2] - bb[0]
    th = bb[3] - bb[1]
    pad_x = 28
    pad_y = 11
    box_w = min(1160, max(320, tw + 2 * pad_x))
    box_h = th + 2 * pad_y
    x0 = (WIDTH - box_w) // 2
    y0 = HEIGHT - bottom_margin - box_h

    draw.rounded_rectangle(
        [x0, y0 + 4, x0 + box_w, y0 + box_h + 4],
        radius=box_h // 2,
        fill=(WARM_SHADOW[0], WARM_SHADOW[1], WARM_SHADOW[2], int(65 * alpha_scale)),
    )
    draw.rounded_rectangle(
        [x0, y0, x0 + box_w, y0 + box_h],
        radius=box_h // 2,
        fill=(CREAM_BG[0], CREAM_BG[1], CREAM_BG[2], int(238 * alpha_scale)),
        outline=(GOLD[0], GOLD[1], GOLD[2], int(255 * alpha_scale)),
        width=3,
    )
    tx = (WIDTH - tw) // 2 - bb[0]
    ty = y0 + (box_h - th) // 2 - bb[1]
    draw.text((tx, ty), text, font=font, fill=(BROWN_INK[0], BROWN_INK[1], BROWN_INK[2], int(255 * alpha_scale)))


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
    if scale <= 0.02 or alpha <= 0.02:
        return
    pad = 12
    size = (r + pad) * 2
    patch = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    pd = ImageDraw.Draw(patch, "RGBA")
    c = size // 2
    pd.ellipse(
        [c - r, c - r + 5, c + r, c + r + 5],
        fill=(WARM_SHADOW[0], WARM_SHADOW[1], WARM_SHADOW[2], int(95 * alpha)),
    )
    pd.ellipse(
        [c - r, c - r, c + r, c + r],
        fill=(CREAM_BG[0], CREAM_BG[1], CREAM_BG[2], int(250 * alpha)),
        outline=(border_color[0], border_color[1], border_color[2], int(255 * alpha)),
        width=5,
    )
    f = load_font("baloo", font_size, weight=800)
    bb = pd.textbbox((0, 0), label, font=f)
    tx = c - (bb[2] - bb[0]) * 0.5 - bb[0]
    ty = c - (bb[3] - bb[1]) * 0.5 - bb[1]
    pd.text((tx, ty), label, font=f, fill=_rgba(text_color, alpha))

    if abs(scale - 1.0) > 0.01:
        ns = max(4, int(round(size * scale)))
        patch = patch.resize((ns, ns), Image.Resampling.BICUBIC)

    canvas.alpha_composite(patch, dest=(int(round(cx - patch.width * 0.5)), int(round(cy - patch.height * 0.5))))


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
    x_cur = center[0] - total_w * 0.5
    for (txt, col, ang), w in zip(tokens, widths):
        draw_sticker_text(
            canvas,
            (x_cur + w * 0.5, center[1]),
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
            ("basket1", 318, None),
            ("basket2", 635, 476),
            ("basket3", 938, 786),
        ]
        for cue_k, bx, plus_x in baskets:
            vis, sc, al = pop_anim(t, cue_times.get(cue_k))
            if vis:
                if plus_x is not None:
                    draw_sticker_text(canvas, (plus_x, 428), "+", font=f_plus, fill=SUNNY, stroke_width=8, scale=sc, alpha=al)
                _draw_medallion(canvas, bx, 428, 34, "4", BLUE, border_color=GOLD, scale=sc, alpha=al, font_size=38)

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
            _draw_numberblocks_eq(canvas, (960, 105 + bob), scale=sc, alpha=al)

    elif vtype == "tarta":
        t_fac = cue_times.get("factores")
        t_tar = cue_times.get("tarta_reveal")
        t_p12 = cue_times.get("prod_12")

        f_lbl = load_font("nunito", 23, weight=800)
        f_val = load_font("baloo", 44, weight=800)

        if t_fac is not None and t >= t_fac and (t_tar is None or t < t_tar):
            _, sc, al = pop_anim(t, t_fac)
            draw_pastel_card(canvas, (845, 54, 1175, 176), outline=SKY, radius=30, scale=sc, alpha=al)
            draw_sticker_text(canvas, (1010, 88), "FACTORES:", font=f_lbl, fill=BLUE, stroke_width=0, scale=sc, alpha=al)
            draw_sticker_text(canvas, (1010, 136), "3 y 4", font=f_val, fill=BROWN_INK, stroke_width=0, scale=sc, alpha=al)

        if t_tar is not None and t >= t_tar:
            ref_t = t_p12 if (t_p12 is not None and t >= t_p12) else t_tar
            _, sc, al = pop_anim(t, ref_t)
            draw_pastel_card(canvas, (845, 54, 1175, 176), outline=GOLD, radius=30, scale=sc, alpha=al)
            draw_sticker_text(canvas, (1010, 88), "PRODUCTO:", font=f_lbl, fill=GOLD, stroke_width=0, scale=sc, alpha=al)
            draw_sticker_text(canvas, (1010, 136), "12", font=load_font("baloo", 54, weight=800), fill=CORAL, stroke_width=0, scale=sc, alpha=al)

    elif vtype == "sixseven":
        beat_hz = 116.0 / 60.0
        beat_pulse = 1.0 + 0.045 * abs(math.sin(math.pi * t * beat_hz))
        f_cube = load_font("baloo", 52, weight=800)
        f_q = load_font("baloo", 74, weight=800)
        f_eq = load_font("baloo", 62, weight=800)
        f_top = load_font("baloo", 40, weight=800)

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
                draw_pastel_card(canvas, (430, 32, 850, 116), outline=PINK, radius=30, scale=sc, alpha=al)
                draw_sticker_text(canvas, (640, 74), "3 × 20 + 7 = 67!", font=f_top, fill=PINK, stroke_width=0, scale=sc, alpha=al)
            else:
                _, sc, al = pop_anim(t, t_grp)
                draw_pastel_card(canvas, (455, 32, 825, 116), outline=BLUE, radius=30, scale=sc, alpha=al)
                draw_sticker_text(canvas, (640, 74), "3 × 20 = 60", font=f_top, fill=BLUE, stroke_width=0, scale=sc, alpha=al)

    elif vtype == "rana":
        t_dob = cue_times.get("doble")
        t_hand = cue_times.get("hand_show")
        t_j5 = cue_times.get("jump_5")
        t_j10 = cue_times.get("jump_10")
        t_j15 = cue_times.get("jump_15")

        if t_dob is not None and t >= t_dob and (t_hand is None or t < t_hand):
            _, sc, al = pop_anim(t, t_dob)
            draw_pastel_card(canvas, (65, 42, 465, 168), outline=GREEN, radius=30, scale=sc, alpha=al)
            draw_sticker_text(canvas, (265, 82), "× 2 = DOBLE", font=load_font("baloo", 34, weight=800), fill=GREEN, stroke_width=0, scale=sc, alpha=al)
            draw_sticker_text(canvas, (265, 130), "2 + 2 = 4", font=load_font("baloo", 36, weight=800), fill=BROWN_INK, stroke_width=0, scale=sc, alpha=al)

        if t_j5 is not None and t >= t_j5:
            _, card_sc, card_al = pop_anim(t, t_j5)
            draw_pastel_card(canvas, (760, 38, 1240, 215), outline=GREEN, radius=30, scale=card_sc, alpha=card_al)
            f_hdr = load_font("baloo", 25, weight=800)
            hdr_txt = "3 × 5 = 15!" if (t_j15 is not None and t >= t_j15) else "× 5 · Dedos de la mano"
            hdr_col = CORAL if (t_j15 is not None and t >= t_j15) else GREEN
            draw_sticker_text(canvas, (1000, 64), hdr_txt, font=f_hdr, fill=hdr_col, stroke_width=0, scale=card_sc, alpha=card_al)

            # Arcos em y=95..140 e medalhões em y=152 (x = 845, 1000, 1155)
            steps = [
                ("jump_5", 790, 845, "5", BLUE, GOLD),
                ("jump_10", 845, 1000, "10", BLUE, GOLD),
                ("jump_15", 1000, 1155, "15", CORAL, PINK),
            ]
            for ck, ax0, ax1, lbl, tcol, bcol in steps:
                vis, sc, al = pop_anim(t, cue_times.get(ck))
                if vis:
                    draw.arc([ax0, 95, ax1, 165], start=180, end=360, fill=_rgba(GREEN, al), width=5)
                    _draw_medallion(canvas, ax1, 152, 24, lbl, tcol, border_color=bcol, scale=sc, alpha=al, font_size=28)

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

        # 4 mini-adesivos nas laterais (140, 230/340) e (1140, 230/340)
        stickers = [
            (140, 230, "1. Cestas 3×4", CORAL, 0.35),
            (140, 340, "2. Tarta = 12", GOLD, 0.65),
            (1140, 230, "3. Canción 67", PINK, 0.95),
            (1140, 340, "4. Rana × 5", GREEN, 1.25),
        ]
        f_mini = load_font("baloo", 23, weight=800)
        for sx, sy, lbl, col, delay in stickers:
            v, msc, mal = pop_anim(t, t_cel + delay)
            if v:
                draw_pastel_card(canvas, (sx - 108, sy - 34, sx + 108, sy + 34), outline=col, radius=24, scale=msc, alpha=mal)
                draw_sticker_text(canvas, (sx, sy), lbl, font=f_mini, fill=col, stroke_width=0, scale=msc, alpha=mal)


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
    gain_curve = np.full(n_samples, 0.14, dtype=np.float64)
    xfade_s = 0.45

    for item in scene_intervals:
        if item.get("music_style") == "beat67":
            st = item["start"]
            en = item["end"]
            w = np.clip((t - (st - xfade_s * 0.5)) / xfade_s, 0.0, 1.0) * np.clip(
                ((en + xfade_s * 0.5) - t) / xfade_s, 0.0, 1.0
            )
            beat_weight = np.maximum(beat_weight, w)
            gain_curve = 0.14 * (1.0 - beat_weight) + 0.18 * beat_weight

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
        f"{''.join(mix_labels)}amix=inputs={len(mix_labels)}:duration=first:dropout_transition=2:normalize=0[aout]"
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

    for idx, scene in enumerate(roteiro["scenes"]):
        sid = scene["id"]
        voice_wav, audio_dur, cue_times, sub_timeline, scene_sfx = build_scene_audio(
            scene, regen=regen_audio, hashes=hashes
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
        scene_intervals.append(
            {
                "id": sid,
                "start": t_cursor,
                "end": t_cursor + real_dur,
                "music_style": scene.get("music_style", "normal"),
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
    manifest = {
        "mode": overall_mode,
        "has_music": True,
        "music_source": music_file.name,
        "sfx_count": len(all_sfx_events),
        "total_duration_s": round(total_dur, 3),
        "mp4_bytes": out_mp4.stat().st_size,
        "ogv_bytes": out_ogv.stat().st_size,
        "scenes": scenes_meta,
    }
    manifest_path = OUT_DIR / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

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
