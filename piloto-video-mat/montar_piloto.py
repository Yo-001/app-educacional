"""Montador cinematográfico do piloto de Matemática (Ilustrações + Animação + Trilha + SFX)."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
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
FONT_BOLD = Path(r"C:\Windows\Fonts\segoeuib.ttf")
FONT_REG = Path(r"C:\Windows\Fonts\segoeui.ttf")

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent

AUDIO_DIR = BASE_DIR / "audio"
CLIPS_DIR = BASE_DIR / "clips"
ILUST_DIR = BASE_DIR / "ilustracoes"
MUSICA_DIR = BASE_DIR / "musica"
TMP_DIR = BASE_DIR / "tmp"
OUT_DIR = BASE_DIR / "out"
ING_DIR = BASE_DIR / "ingredientes"
TTS_HASHES_PATH = AUDIO_DIR / "tts_hashes.json"

MIA_SRC = REPO_ROOT / "godot-app" / "assets" / "mia" / "mia.webp"
GATUNO_SRC = REPO_ROOT / "godot-app" / "assets" / "cat" / "gatuno.png"
SFX_DIR = REPO_ROOT / "godot-app" / "assets" / "audio" / "sfx"

_FONT_CACHE: dict[tuple[bool, int], ImageFont.FreeTypeFont] = {}


def ensure_dirs() -> None:
    for d in (AUDIO_DIR, CLIPS_DIR, ILUST_DIR, MUSICA_DIR, TMP_DIR, OUT_DIR, ING_DIR):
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


def load_font(bold: bool, size: int) -> ImageFont.FreeTypeFont:
    key = (bold, size)
    if key not in _FONT_CACHE:
        path = FONT_BOLD if bold else FONT_REG
        _FONT_CACHE[key] = ImageFont.truetype(str(path), size)
    return _FONT_CACHE[key]


def clamp01(x: float) -> float:
    return 0.0 if x < 0.0 else (1.0 if x > 1.0 else x)


def ease_out_cubic(x: float) -> float:
    x = clamp01(x)
    return 1.0 - (1.0 - x) ** 3


def ease_in_out(x: float) -> float:
    x = clamp01(x)
    return x * x * (3.0 - 2.0 * x)


def wrap_text(
    draw: ImageDraw.ImageDraw, text: str, font: ImageFont.FreeTypeFont, max_width: int
) -> list[str]:
    words = text.split()
    lines: list[str] = []
    cur = ""
    for word in words:
        trial = f"{cur} {word}".strip()
        bbox = draw.textbbox((0, 0), trial, font=font)
        if bbox[2] - bbox[0] <= max_width or not cur:
            cur = trial
        else:
            lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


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


def fetch_tts_audio(scene: dict, regen: bool, hashes: dict[str, str]) -> tuple[Path, float]:
    scene_id = scene["id"]
    narration = scene["narration"]
    narration_hash = hashlib.sha256(narration.encode("utf-8")).hexdigest()
    audio_path = AUDIO_DIR / f"{scene_id}.mp3"

    need_download = regen or not audio_path.exists() or hashes.get(scene_id) != narration_hash
    if not need_download:
        try:
            if audio_path.stat().st_size <= 5000 or ffprobe_duration(audio_path) <= 2.0:
                need_download = True
        except Exception:
            need_download = True

    if need_download:
        url = f"{TTS_BASE}?text={quote(narration)}"
        last_err: Exception | None = None
        for attempt in range(1, 4):
            try:
                resp = requests.get(url, timeout=180)
                resp.raise_for_status()
                if len(resp.content) <= 5000:
                    raise ValueError(f"Áudio muito pequeno ({len(resp.content)} bytes)")
                tmp_mp3 = TMP_DIR / f"{scene_id}_dl.mp3"
                tmp_mp3.write_bytes(resp.content)
                dur = ffprobe_duration(tmp_mp3)
                if dur <= 2.0:
                    raise ValueError(f"Duração TTS inválida: {dur:.2f}s")
                shutil.move(str(tmp_mp3), str(audio_path))
                last_err = None
                break
            except Exception as exc:
                last_err = exc
                if attempt < 3:
                    time.sleep(6)
        if last_err is not None:
            raise RuntimeError(f"Falha ao obter TTS para {scene_id}: {last_err}")
        hashes[scene_id] = narration_hash
        save_tts_hashes(hashes)

    dur = ffprobe_duration(audio_path)
    if audio_path.stat().st_size <= 5000 or dur <= 2.0:
        raise RuntimeError(
            f"Áudio inválido para {scene_id}: size={audio_path.stat().st_size}, dur={dur:.2f}s"
        )
    return audio_path, dur


def split_subtitle_phrases(narration: str, audio_dur: float) -> list[tuple[float, float, str]]:
    """Divide a narração em frases naturais proporcionais ao tempo de áudio."""
    raw_parts = re.split(r"(?<=[.!?])\s+", narration.strip())
    phrases: list[str] = []
    for part in raw_parts:
        part = part.strip()
        if not part:
            continue
        if len(part) > 88 and "," in part:
            subparts = [s.strip() for s in part.split(",")]
            cur = ""
            for i, sp in enumerate(subparts):
                piece = sp + ("," if i < len(subparts) - 1 else "")
                if len(cur) + len(piece) + 1 <= 74 or not cur:
                    cur = f"{cur} {piece}".strip()
                else:
                    phrases.append(cur)
                    cur = piece
            if cur:
                phrases.append(cur)
        else:
            phrases.append(part)

    if not phrases:
        return [(0.0, audio_dur, narration)]

    weights = [max(8, len(p)) for p in phrases]
    total_w = sum(weights)
    timeline: list[tuple[float, float, str]] = []
    t_cur = 0.0
    for i, (phrase, w) in enumerate(zip(phrases, weights)):
        dur = (audio_dur * w / total_w) if i < len(phrases) - 1 else max(0.2, audio_dur - t_cur)
        timeline.append((t_cur, t_cur + dur, phrase))
        t_cur += dur
    return timeline


def active_subtitle(timeline: list[tuple[float, float, str]], t: float) -> tuple[str, float]:
    for st, en, txt in timeline:
        if t <= en or txt == timeline[-1][2]:
            local_p = clamp01((t - st) / 0.18)
            return txt, local_p
    return timeline[-1][2], 1.0


def draw_subtitle_box(
    canvas: Image.Image, text: str, alpha_scale: float = 1.0, bottom_margin: int = 20
) -> None:
    draw = ImageDraw.Draw(canvas, "RGBA")
    font = load_font(bold=True, size=24)
    max_box_w = 1120
    pad_x = 26
    pad_y = 12
    lines = wrap_text(draw, text, font, max_box_w - 2 * pad_x)
    line_h = 31
    max_lw = 0
    for line in lines:
        bb = draw.textbbox((0, 0), line, font=font)
        max_lw = max(max_lw, bb[2] - bb[0])
    box_w = min(max_box_w, max(440, max_lw + 2 * pad_x))
    box_h = len(lines) * line_h + 2 * pad_y
    x0 = (WIDTH - box_w) // 2
    y0 = HEIGHT - bottom_margin - box_h

    bg_a = int(208 * alpha_scale)
    bd_a = int(125 * alpha_scale)
    tx_a = int(255 * alpha_scale)
    draw.rounded_rectangle(
        [x0, y0, x0 + box_w, y0 + box_h],
        radius=16,
        fill=(10, 16, 30, bg_a),
        outline=(148, 163, 184, bd_a),
        width=2,
    )
    y = y0 + pad_y
    for line in lines:
        bb = draw.textbbox((0, 0), line, font=font)
        tw = bb[2] - bb[0]
        tx = (WIDTH - tw) // 2
        draw.text((tx + 1, y + 2), line, font=font, fill=(0, 0, 0, int(180 * alpha_scale)))
        draw.text((tx, y), line, font=font, fill=(248, 250, 252, tx_a))
        y += line_h


def draw_header_hud(canvas: Image.Image, scene: dict, t: float) -> None:
    draw = ImageDraw.Draw(canvas, "RGBA")
    f_badge = load_font(bold=True, size=20)
    f_formula = load_font(bold=True, size=24)

    pop = ease_out_cubic(t / 0.45)
    y_off = int((1.0 - pop) * -18)

    badge_txt = scene["badge"]
    bb = draw.textbbox((0, 0), badge_txt, font=f_badge)
    bw = (bb[2] - bb[0]) + 34
    bh = (bb[3] - bb[1]) + 18
    draw.rounded_rectangle(
        [28, 20 + y_off, 28 + bw, 20 + y_off + bh],
        radius=15,
        fill=(15, 23, 42, int(210 * pop)),
        outline=(56, 189, 248, int(230 * pop)),
        width=2,
    )
    draw.text((45, 26 + y_off), badge_txt, font=f_badge, fill=(125, 211, 252, int(255 * pop)))

    formula_txt = scene["formula"]
    fb = draw.textbbox((0, 0), formula_txt, font=f_formula)
    fw = (fb[2] - fb[0]) + 38
    fh = (fb[3] - fb[1]) + 20
    fx0 = WIDTH - 28 - fw
    is_beat = scene.get("music_style") == "beat67"
    border_col = (244, 114, 182, int(235 * pop)) if is_beat else (251, 191, 36, int(230 * pop))
    text_col = (254, 240, 138, int(255 * pop))
    draw.rounded_rectangle(
        [fx0, 18 + y_off, fx0 + fw, 18 + y_off + fh],
        radius=15,
        fill=(15, 23, 42, int(215 * pop)),
        outline=border_col,
        width=2,
    )
    draw.text((fx0 + 19, 25 + y_off), formula_txt, font=f_formula, fill=text_col)


def draw_apple(draw: ImageDraw.ImageDraw, cx: int, cy: int, r: int, alpha: int = 255) -> None:
    draw.ellipse([cx - r, cy - r + 2, cx + r, cy + r + 2], fill=(220, 38, 38, alpha))
    draw.ellipse(
        [cx - r // 2, cy - r // 2, cx, cy],
        fill=(252, 165, 165, int(alpha * 0.6)),
    )
    draw.rectangle([cx - 1, cy - r - 4, cx + 2, cy - r + 3], fill=(120, 53, 15, alpha))
    draw.ellipse([cx + 1, cy - r - 5, cx + 8, cy - r], fill=(34, 197, 94, alpha))


def draw_scene_graphics(canvas: Image.Image, scene: dict, t: float, dur: float) -> None:
    vtype = scene.get("visual_type", "intro")
    draw = ImageDraw.Draw(canvas, "RGBA")
    p = clamp01(t / max(0.1, dur))

    if vtype == "intro":
        f_title = load_font(bold=True, size=22)
        items = [
            ("Cestas", (239, 68, 68)),
            ("Tarta", (245, 158, 11)),
            ("Canción 67", (236, 72, 153)),
            ("Saltos rana", (34, 197, 94)),
        ]
        card_w = 185
        gap = 16
        total_w = len(items) * card_w + (len(items) - 1) * gap
        x_start = (WIDTH - total_w) // 2
        y_base = 530
        for idx, (label, col) in enumerate(items):
            enter = ease_out_cubic((t - (0.6 + idx * 0.55)) / 0.45)
            if enter <= 0.01:
                continue
            bob = int(math.sin(t * 2.8 + idx) * 4 * enter)
            x0 = x_start + idx * (card_w + gap)
            y0 = y_base + int((1.0 - enter) * 24) + bob
            draw.rounded_rectangle(
                [x0, y0, x0 + card_w, y0 + 50],
                radius=14,
                fill=(15, 23, 42, int(215 * enter)),
                outline=(col[0], col[1], col[2], int(235 * enter)),
                width=2,
            )
            bb = draw.textbbox((0, 0), label, font=f_title)
            tw = bb[2] - bb[0]
            draw.text(
                (x0 + (card_w - tw) // 2, y0 + 11),
                label,
                font=f_title,
                fill=(248, 250, 252, int(255 * enter)),
            )

    elif vtype == "cestas":
        f_num = load_font(bold=True, size=32)
        f_sub = load_font(bold=True, size=24)
        # 3 cestas vetoriais no canto inferior acima da legenda
        y_panel = 445
        panel_w = 880
        px0 = (WIDTH - panel_w) // 2
        panel_a = int(195 * ease_out_cubic(t / 0.5))
        draw.rounded_rectangle(
            [px0, y_panel, px0 + panel_w, y_panel + 148],
            radius=20,
            fill=(15, 23, 42, panel_a),
            outline=(251, 191, 36, min(220, panel_a + 20)),
            width=2,
        )
        for i in range(3):
            ent = ease_out_cubic((t - (0.5 + i * 0.8)) / 0.45)
            if ent <= 0.01:
                continue
            cx = px0 + 145 + i * 210
            cy = y_panel + 58
            a = int(255 * ent)
            # Cesta estilizada
            draw.rounded_rectangle(
                [cx - 64, cy - 10, cx + 64, cy + 36],
                radius=12,
                fill=(180, 110, 48, a),
                outline=(245, 198, 120, a),
                width=2,
            )
            for m in range(4):
                ax = cx - 42 + m * 28
                draw_apple(draw, ax, cy - 16, 11, alpha=a)
            lbl = "4"
            bb = draw.textbbox((0, 0), lbl, font=f_sub)
            draw.text((cx - (bb[2] - bb[0]) // 2, cy + 42), lbl, font=f_sub, fill=(253, 224, 71, a))
            if i < 2 and p > 0.25:
                draw.text((cx + 95, cy + 2), "+", font=f_num, fill=(148, 163, 184, a))

        # Transição 4+4+4=12 -> 3×4=12 à direita do painel
        eq_x = px0 + 695
        if p < 0.58:
            ent_sum = ease_out_cubic((t - 3.0) / 0.5)
            if ent_sum > 0.02:
                draw.text((eq_x, y_panel + 30), "= 12", font=f_num, fill=(134, 239, 172, int(255 * ent_sum)))
                draw.text((eq_x - 24, y_panel + 76), "4 + 4 + 4", font=f_sub, fill=(226, 232, 240, int(255 * ent_sum)))
        else:
            ent_mul = ease_out_cubic((p - 0.58) / 0.12)
            pulse = 1.0 + 0.06 * math.sin(t * 6.0)
            draw.rounded_rectangle(
                [eq_x - 36, y_panel + 22, px0 + panel_w - 18, y_panel + 126],
                radius=14,
                fill=(30, 58, 138, int(215 * ent_mul)),
                outline=(56, 189, 248, int(245 * ent_mul)),
                width=2,
            )
            draw.text(
                (eq_x - 16, y_panel + 34),
                "Atajo:",
                font=load_font(bold=False, size=19),
                fill=(186, 230, 253, int(255 * ent_mul)),
            )
            draw.text(
                (eq_x - 18, y_panel + 62 + int((pulse - 1.0) * -20)),
                "3 x 4 = 12",
                font=f_num,
                fill=(253, 224, 71, int(255 * ent_mul)),
            )

    elif vtype == "tarta":
        f_lbl = load_font(bold=True, size=24)
        f_big = load_font(bold=True, size=30)
        y_box = 468
        w_box = 860
        x0 = (WIDTH - w_box) // 2
        draw.rounded_rectangle(
            [x0, y_box, x0 + w_box, y_box + 122],
            radius=20,
            fill=(15, 23, 42, 205),
            outline=(251, 191, 36, 210),
            width=2,
        )
        ent_f = ease_out_cubic((t - 0.8) / 0.6)
        if ent_f > 0.01:
            a = int(255 * ent_f)
            draw.rounded_rectangle(
                [x0 + 24, y_box + 18, x0 + 340, y_box + 104],
                radius=14,
                fill=(30, 41, 59, a),
                outline=(56, 189, 248, a),
                width=2,
            )
            draw.text((x0 + 46, y_box + 26), "Factores", font=f_lbl, fill=(125, 211, 252, a))
            draw.text((x0 + 46, y_box + 58), "3  y  4", font=f_big, fill=(248, 250, 252, a))

        # Seta animada no centro
        ent_arr = ease_out_cubic((p - 0.35) / 0.15)
        if ent_arr > 0.01:
            a = int(255 * ent_arr)
            ax0 = x0 + 362
            ax1 = x0 + 455
            ay = y_box + 61
            draw.line([ax0, ay, ax1, ay], fill=(251, 191, 36, a), width=6)
            draw.polygon([(ax1 + 14, ay), (ax1 - 6, ay - 12), (ax1 - 6, ay + 12)], fill=(251, 191, 36, a))

        ent_p = ease_out_cubic((p - 0.48) / 0.18)
        if ent_p > 0.01:
            a = int(255 * ent_p)
            draw.rounded_rectangle(
                [x0 + 485, y_box + 18, x0 + w_box - 24, y_box + 104],
                radius=14,
                fill=(69, 26, 3, a),
                outline=(251, 191, 36, a),
                width=2,
            )
            draw.text((x0 + 510, y_box + 26), "Producto", font=f_lbl, fill=(253, 224, 71, a))
            draw.text((x0 + 510, y_box + 58), "12  (tarta lista)", font=f_big, fill=(254, 249, 195, a))

    elif vtype == "sixseven":
        # Blocos 20 + 20 + 20 + 7 = 67! pulando na batida 116 BPM
        beat_hz = 116.0 / 60.0
        f_blk = load_font(bold=True, size=34)
        f_sym = load_font(bold=True, size=30)
        f_sub = load_font(bold=True, size=24)

        y_panel = 450
        panel_w = 960
        px0 = (WIDTH - panel_w) // 2
        draw.rounded_rectangle(
            [px0, y_panel, px0 + panel_w, y_panel + 142],
            radius=22,
            fill=(15, 23, 42, 215),
            outline=(244, 114, 182, 230),
            width=3,
        )

        if p < 0.56:
            tokens = [
                ("20", (56, 189, 248)),
                ("20", (56, 189, 248)),
                ("20", (56, 189, 248)),
                ("7", (251, 191, 36)),
                ("67!", (244, 114, 182)),
            ]
            bx = px0 + 36
            for idx, (val, col) in enumerate(tokens):
                ent = ease_out_cubic((t - idx * 0.45) / 0.35)
                if ent <= 0.01:
                    continue
                beat_bounce = int(abs(math.sin(math.pi * t * beat_hz + idx * 0.55)) * -12 * ent)
                bw = 110 if val != "67!" else 135
                by = y_panel + 36 + beat_bounce
                a = int(255 * ent)
                draw.rounded_rectangle(
                    [bx, by, bx + bw, by + 68],
                    radius=16,
                    fill=(30, 41, 59, a),
                    outline=(col[0], col[1], col[2], a),
                    width=3,
                )
                bb = draw.textbbox((0, 0), val, font=f_blk)
                draw.text(
                    (bx + (bw - (bb[2] - bb[0])) // 2, by + 11),
                    val,
                    font=f_blk,
                    fill=(248, 250, 252, a),
                )
                if idx < 3:
                    draw.text((bx + bw + 14, y_panel + 52), "+", font=f_sym, fill=(226, 232, 240, a))
                elif idx == 3:
                    draw.text((bx + bw + 14, y_panel + 52), "=", font=f_sym, fill=(253, 224, 71, a))
                bx += bw + 56
        elif p < 0.78:
            ent = ease_out_cubic((p - 0.56) / 0.1)
            a = int(255 * ent)
            bounce = int(abs(math.sin(math.pi * t * beat_hz)) * -8)
            draw.rounded_rectangle(
                [px0 + 90, y_panel + 28 + bounce, px0 + 490, y_panel + 112 + bounce],
                radius=16,
                fill=(30, 58, 138, a),
                outline=(56, 189, 248, a),
                width=3,
            )
            draw.text((px0 + 142, y_panel + 46 + bounce), "3 x 20 = 60", font=f_blk, fill=(248, 250, 252, a))
            draw.text((px0 + 535, y_panel + 52), "y luego + 7...", font=f_sub, fill=(253, 224, 71, a))
        else:
            ent = ease_out_cubic((p - 0.78) / 0.1)
            a = int(255 * ent)
            bounce = int(abs(math.sin(math.pi * t * beat_hz)) * -10)
            draw.rounded_rectangle(
                [px0 + 160, y_panel + 24 + bounce, px0 + panel_w - 160, y_panel + 116 + bounce],
                radius=18,
                fill=(80, 7, 36, a),
                outline=(244, 114, 182, a),
                width=3,
            )
            msg = "3 x 20 + 7 = 67!"
            bb = draw.textbbox((0, 0), msg, font=f_blk)
            draw.text(
                (px0 + (panel_w - (bb[2] - bb[0])) // 2, y_panel + 46 + bounce),
                msg,
                font=f_blk,
                fill=(254, 240, 138, a),
            )

    elif vtype == "rana":
        f_lbl = load_font(bold=True, size=24)
        f_big = load_font(bold=True, size=30)
        y_box = 456
        w_box = 900
        x0 = (WIDTH - w_box) // 2
        draw.rounded_rectangle(
            [x0, y_box, x0 + w_box, y_box + 136],
            radius=20,
            fill=(15, 23, 42, 210),
            outline=(74, 222, 128, 220),
            width=2,
        )
        if p < 0.45:
            ent = ease_out_cubic((t - 0.6) / 0.5)
            a = int(255 * ent)
            draw.text((x0 + 48, y_box + 22), "x 2 = DOBLE", font=f_big, fill=(134, 239, 172, a))
            draw.text((x0 + 48, y_box + 68), "Ejemplo:  2 + 2 = 4", font=f_lbl, fill=(226, 232, 240, a))
            # Arcos simples de salto doble
            arc_p = clamp01((t - 1.4) / 2.2)
            base_y = y_box + 96
            for idx, (ax0, ax1) in enumerate([(x0 + 460, x0 + 620), (x0 + 620, x0 + 780)]):
                if arc_p > idx * 0.45:
                    draw.arc([ax0, base_y - 68, ax1, base_y + 18], start=180, end=360, fill=(74, 222, 128, a), width=4)
                    draw.ellipse([ax1 - 8, base_y - 24, ax1 + 8, base_y - 8], fill=(253, 224, 71, a))
        else:
            ent = ease_out_cubic((p - 0.45) / 0.12)
            a = int(255 * ent)
            draw.text((x0 + 42, y_box + 18), "x 5 = Dedos de la mano", font=f_lbl, fill=(134, 239, 172, a))
            pts = [(x0 + 130, "0"), (x0 + 340, "5"), (x0 + 550, "10"), (x0 + 760, "15")]
            line_y = y_box + 100
            draw.line([pts[0][0], line_y, pts[-1][0], line_y], fill=(100, 116, 139, a), width=4)
            step_p = clamp01((p - 0.50) / 0.35)
            for idx in range(3):
                if step_p > idx * 0.30:
                    sx0, _ = pts[idx]
                    sx1, _ = pts[idx + 1]
                    draw.arc([sx0, line_y - 62, sx1, line_y + 12], start=180, end=360, fill=(74, 222, 128, a), width=4)
            for idx, (px, lbl) in enumerate(pts):
                active = idx == 0 or step_p >= (idx - 1) * 0.30
                col = (253, 224, 71, a) if active else (148, 163, 184, int(a * 0.5))
                draw.ellipse([px - 10, line_y - 10, px + 10, line_y + 10], fill=col)
                bb = draw.textbbox((0, 0), lbl, font=f_lbl)
                draw.text((px - (bb[2] - bb[0]) // 2, line_y - 44), lbl, font=f_lbl, fill=col)

    elif vtype == "outro":
        # Confetes suaves animados + 4 cartões resumo
        colors = [(56, 189, 248), (251, 191, 36), (244, 114, 182), (74, 222, 128)]
        for i in range(22):
            cx = (i * 61 + int(t * (26 + (i % 5) * 8))) % WIDTH
            cy = (i * 97 + int(t * (85 + (i % 4) * 22))) % 520
            c = colors[i % len(colors)]
            draw.ellipse([cx - 5, cy - 5, cx + 5, cy + 5], fill=(c[0], c[1], c[2], 190))

        f_card = load_font(bold=True, size=20)
        cards = [
            ("1. Cestas 3 x 4", (239, 68, 68)),
            ("2. Tarta: Producto", (251, 191, 36)),
            ("3. Canción del 67", (244, 114, 182)),
            ("4. Saltos de rana", (74, 222, 128)),
        ]
        cw = 228
        gap = 16
        x_start = (WIDTH - (len(cards) * cw + (len(cards) - 1) * gap)) // 2
        for idx, (label, col) in enumerate(cards):
            ent = ease_out_cubic((t - (0.4 + idx * 0.45)) / 0.4)
            if ent <= 0.01:
                continue
            x0 = x_start + idx * (cw + gap)
            y0 = 515 + int((1.0 - ent) * 22)
            a = int(255 * ent)
            draw.rounded_rectangle(
                [x0, y0, x0 + cw, y0 + 52],
                radius=14,
                fill=(15, 23, 42, int(220 * ent)),
                outline=(col[0], col[1], col[2], a),
                width=2,
            )
            bb = draw.textbbox((0, 0), label, font=f_card)
            draw.text((x0 + (cw - (bb[2] - bb[0])) // 2, y0 + 13), label, font=f_card, fill=(248, 250, 252, a))


def _prep_ken_burns_source(img_path: Path) -> Image.Image:
    with Image.open(img_path) as raw:
        im = raw.convert("RGB")
    target_w = int(WIDTH * 1.12)
    target_h = int(HEIGHT * 1.12)
    scale = max(target_w / im.width, target_h / im.height)
    nw = max(target_w, int(round(im.width * scale)))
    nh = max(target_h, int(round(im.height * scale)))
    im = im.resize((nw, nh), Image.Resampling.LANCZOS)
    left = (nw - target_w) // 2
    top = (nh - target_h) // 2
    return im.crop((left, top, left + target_w, top + target_h))


def _sample_ken_burns(src: Image.Image, prog: float, zoom_in: bool = True, pan_dir: int = 1) -> Image.Image:
    sw, sh = src.size
    e = ease_in_out(prog)
    zoom = (1.0 + 0.08 * e) if zoom_in else (1.08 - 0.08 * e)
    win_w = sw / zoom
    win_h = sh / zoom
    # Mantém 16:9 exato
    if win_w / win_h > WIDTH / HEIGHT:
        win_w = win_h * (WIDTH / HEIGHT)
    else:
        win_h = win_w * (HEIGHT / WIDTH)

    slack_x = max(0.0, sw - win_w)
    slack_y = max(0.0, sh - win_h)
    cx = sw * 0.5 + pan_dir * (e - 0.5) * slack_x * 0.65
    cy = sh * 0.5 - (e - 0.5) * slack_y * 0.45
    x0 = max(0.0, min(sw - win_w, cx - win_w * 0.5))
    y0 = max(0.0, min(sh - win_h, cy - win_h * 0.5))
    return src.transform(
        (WIDTH, HEIGHT),
        Image.Transform.EXTENT,
        (x0, y0, x0 + win_w, y0 + win_h),
        resample=Image.Resampling.BILINEAR,
    )


def create_flow_overlay(scene: dict, out_png: Path) -> Path:
    img = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    draw_header_hud(img, scene, t=1.0)
    draw_subtitle_box(img, scene["narration"])
    img.save(out_png, "PNG")
    return out_png


def render_flow_scene(
    clip_path: Path, scene: dict, audio_path: Path, scene_dur: float, out_mp4: Path
) -> None:
    overlay_png = TMP_DIR / f"{scene['id']}_overlay.png"
    create_flow_overlay(scene, overlay_png)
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
    audio_dur: float,
    scene_dur: float,
    out_mp4: Path,
    scene_index: int = 0,
) -> str:
    clip_path = CLIPS_DIR / f"{scene['id']}.mp4"
    if clip_path.exists():
        render_flow_scene(clip_path, scene, audio_path, scene_dur, out_mp4)
        return "flow"

    img_names = scene.get("images") or []
    if not img_names:
        raise FileNotFoundError(f"Nenhuma imagem configurada para {scene['id']}")
    sources = [_prep_ken_burns_source(ILUST_DIR / name) for name in img_names]

    sub_timeline = split_subtitle_phrases(scene["narration"], audio_dur)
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

    ffmpeg_log = TMP_DIR / f"{scene['id']}_ffmpeg.log"
    with ffmpeg_log.open("wb") as log_f:
        proc = subprocess.Popen(
            cmd,
            stdin=subprocess.PIPE,
            stdout=subprocess.DEVNULL,
            stderr=log_f,
        )
        assert proc.stdin is not None

        pan_dir = 1 if scene_index % 2 == 0 else -1
        switch_t = scene_dur * 0.50
        xfade_d = 0.45

        try:
            for frame_idx in range(total_frames):
                t = frame_idx / FPS
                prog = t / max(0.01, scene_dur)

                if len(sources) == 1:
                    frame_rgb = _sample_ken_burns(sources[0], prog, zoom_in=(scene_index % 2 == 0), pan_dir=pan_dir)
                else:
                    half_start = max(0.0, switch_t - xfade_d * 0.5)
                    half_end = min(scene_dur, switch_t + xfade_d * 0.5)
                    if t <= half_start:
                        frame_rgb = _sample_ken_burns(sources[0], clamp01(t / max(0.1, half_end)), zoom_in=True, pan_dir=pan_dir)
                    elif t >= half_end:
                        rem = max(0.1, scene_dur - half_start)
                        frame_rgb = _sample_ken_burns(sources[1], clamp01((t - half_start) / rem), zoom_in=False, pan_dir=-pan_dir)
                    else:
                        alpha = ease_in_out((t - half_start) / max(0.01, xfade_d))
                        f0 = _sample_ken_burns(sources[0], clamp01(t / max(0.1, half_end)), zoom_in=True, pan_dir=pan_dir)
                        rem = max(0.1, scene_dur - half_start)
                        f1 = _sample_ken_burns(sources[1], clamp01((t - half_start) / rem), zoom_in=False, pan_dir=-pan_dir)
                        frame_rgb = Image.blend(f0, f1, alpha)

                canvas = frame_rgb.convert("RGBA")
                draw_header_hud(canvas, scene, t)
                draw_scene_graphics(canvas, scene, t, scene_dur)
                sub_txt, sub_alpha = active_subtitle(sub_timeline, t)
                draw_subtitle_box(canvas, sub_txt, alpha_scale=sub_alpha)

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
        (261.63, 329.63, 392.00, 130.81),  # C
        (196.00, 246.94, 293.66, 98.00),   # G
        (220.00, 261.63, 329.63, 110.00),  # Am
        (174.61, 220.00, 261.63, 87.31),   # F
    ]
    beat_dur = 60.0 / bpm
    bar_dur = beat_dur * 4.0
    out = np.zeros_like(t)

    # Pad suave por compasso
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

    # Marimba leve em colcheias (2 notas por batida)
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

    # Bumbo nos tempos 1 e 3
    kick_mask = (beat_idx == 0) | (beat_idx == 2)
    kt = beat_local[kick_mask]
    kick_freq = 55.0 + 95.0 * np.exp(-kt * 28.0)
    out[kick_mask] += 0.45 * np.sin(2 * np.pi * kick_freq * kt) * np.exp(-kt * 14.0)

    # Palma / caixa nos tempos 2 e 4 (ruído filtrado com scipy.signal)
    rng = np.random.default_rng(67)
    noise = rng.standard_normal(len(t))
    b_bp, a_bp = signal.butter(2, [900.0 / (SAMPLE_RATE * 0.5), 4200.0 / (SAMPLE_RATE * 0.5)], btype="bandpass")
    clap_noise = signal.lfilter(b_bp, a_bp, noise)
    clap_mask = (beat_idx == 1) | (beat_idx == 3)
    ct = beat_local[clap_mask]
    out[clap_mask] += 0.30 * clap_noise[clap_mask] * np.exp(-ct * 22.0)

    # Chimbal suave em colcheias
    b_hp, a_hp = signal.butter(2, 5500.0 / (SAMPLE_RATE * 0.5), btype="highpass")
    hat_noise = signal.lfilter(b_hp, a_hp, noise)
    out += 0.08 * hat_noise * np.exp(-eighth_local * 45.0)

    # Baixo animado C-G-Am-F + melodia brilhante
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

    # Máscara de crossfade (0.5s) para o intervalo de music_style == "beat67" e ganho por trecho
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
    # Filtro passa-baixa suave para evitar aspereza e manter voz na frente
    b_lp, a_lp = signal.butter(2, 6800.0 / (SAMPLE_RATE * 0.5), btype="lowpass")
    mono = signal.lfilter(b_lp, a_lp, mono)

    # Normaliza para pico ~0.85 antes de aplicar a curva de volume (0.14 / 0.18)
    peak = float(np.max(np.abs(mono))) or 1.0
    mono = (mono / peak) * 0.85 * gain_curve

    # Fade-in 0.8s e fade-out 1.4s
    fi = min(n_samples, int(0.8 * SAMPLE_RATE))
    fo = min(n_samples, int(1.4 * SAMPLE_RATE))
    if fi > 0:
        mono[:fi] *= np.linspace(0.0, 1.0, fi)
    if fo > 0:
        mono[-fo:] *= np.linspace(1.0, 0.0, fo)

    # Estéreo com leve abertura de fase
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
    """Mapeia SFX existentes do repositório para instantes-chave das cenas."""
    events: list[tuple[Path, float, float]] = []
    star = SFX_DIR / "star_chime.wav"
    coin = SFX_DIR / "coin_bling.wav"
    pop = SFX_DIR / "btn_pop.wav"
    clap = SFX_DIR / "clap_highfive.wav"

    for item in scene_intervals:
        sid = item["id"]
        st = item["start"]
        dur = item["end"] - st
        if sid == "cena1" and star.exists():
            events.append((star, st + 0.25, 0.22))
        elif sid == "cena2" and coin.exists():
            events.append((coin, st + dur * 0.62, 0.22))
        elif sid == "cena3" and star.exists():
            events.append((star, st + dur * 0.52, 0.20))
        elif sid == "cena4" and coin.exists():
            events.append((coin, st + dur * 0.42, 0.24))
        elif sid == "cena5" and pop.exists():
            events.append((pop, st + dur * 0.62, 0.24))
        elif sid == "cena6" and clap.exists():
            events.append((clap, st + 0.30, 0.26))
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
        mode_anim = render_animated_scene(cena4, audio_test, audio_dur, scene_dur, anim_mp4, scene_index=3)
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
            f"[SELF-TEST OK] Ilustração animada + Flow + Trilha(104/116BPM) + SFX: "
            f"{WIDTH}x{HEIGHT}, dur={dur:.2f}s, streams=video+audio"
        )
    finally:
        shutil.rmtree(st_dir, ignore_errors=True)


def build_pilot(roteiro: dict, regen_audio: bool) -> None:
    ensure_dirs()
    prepare_ingredients()
    warm_tts()
    hashes = load_tts_hashes()

    scenes_meta: list[dict] = []
    scene_intervals: list[dict] = []
    modes_used: set[str] = set()
    concat_lines: list[str] = []
    t_cursor = 0.0

    for idx, scene in enumerate(roteiro["scenes"]):
        sid = scene["id"]
        audio_path, audio_dur = fetch_tts_audio(scene, regen=regen_audio, hashes=hashes)
        scene_dur = audio_dur + 0.6
        scene_mp4 = TMP_DIR / f"{sid}.mp4"

        mode = render_animated_scene(
            scene=scene,
            audio_path=audio_path,
            audio_dur=audio_dur,
            scene_dur=scene_dur,
            out_mp4=scene_mp4,
            scene_index=idx,
        )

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
        t_cursor += real_dur
        scenes_meta.append(
            {
                "id": sid,
                "mode": mode,
                "audio_duration_s": round(audio_dur, 3),
                "scene_duration_s": round(real_dur, 3),
            }
        )

    concat_txt = TMP_DIR / "concat.txt"
    concat_txt.write_text("\n".join(concat_lines) + "\n", encoding="utf-8")

    joined_mp4 = TMP_DIR / "joined.mp4"
    run_cmd(
        ["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", concat_txt.name, "-c", "copy", joined_mp4.name],
        cwd=TMP_DIR,
    )

    total_joined = ffprobe_duration(joined_mp4)
    music_file, is_user_music = find_music_file(scene_intervals, total_joined)
    sfx_events = collect_sfx_events(scene_intervals)

    final_src = TMP_DIR / "mixed.mp4"
    mix_audio_tracks(joined_mp4, music_file, is_user_music, sfx_events, final_src)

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
            "-c:v",
            "libtheora",
            "-q:v",
            "7",
            "-c:a",
            "libvorbis",
            "-q:a",
            "5",
            str(out_ogv),
        ]
    )

    overall_mode = next(iter(modes_used)) if len(modes_used) == 1 else "misto"
    total_dur = ffprobe_duration(out_mp4)
    manifest = {
        "mode": overall_mode,
        "has_music": True,
        "music_source": music_file.name,
        "sfx_count": len(sfx_events),
        "total_duration_s": round(total_dur, 3),
        "mp4_bytes": out_mp4.stat().st_size,
        "ogv_bytes": out_ogv.stat().st_size,
        "scenes": scenes_meta,
    }
    manifest_path = OUT_DIR / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(
        f"[OK] Piloto gerado ({overall_mode}, has_music=True, sfx={len(sfx_events)}): "
        f"{total_dur:.2f}s | mp4={manifest['mp4_bytes']}B | ogv={manifest['ogv_bytes']}B"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Montador cinematográfico do piloto de Matemática")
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
