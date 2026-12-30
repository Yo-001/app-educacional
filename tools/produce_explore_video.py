"""Fábrica reutilizável de vídeos do Explorar (packs, slides/clipes, perfil mobile e upload GCS)."""

from __future__ import annotations

import argparse
import hashlib
import json
import shutil
import subprocess
import sys
import time
from pathlib import Path
from urllib.parse import quote

import numpy as np
import requests
from PIL import Image, ImageDraw, ImageFilter, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
TEMAS_PATH = REPO_ROOT / "content" / "proximos-temas.json"
PACKS_DIR = Path(__file__).resolve().parent / "video-packs"
PILOTO_ROTEIRO_PATH = REPO_ROOT / "piloto-video-mat" / "roteiro.json"
PILOTO_FONTS_DIR = REPO_ROOT / "piloto-video-mat" / "fonts"
BALOO_FONT_PATH = PILOTO_FONTS_DIR / "Baloo2.ttf"
NUNITO_FONT_PATH = PILOTO_FONTS_DIR / "Nunito.ttf"
MIA_SPRITE_PATH = REPO_ROOT / "godot-app" / "assets" / "mia" / "mia.webp"
GATUNO_SPRITE_PATH = REPO_ROOT / "godot-app" / "assets" / "cat" / "gatuno.png"

GCS_VIDEOS_PREFIX = "gs://estudo-tts-cache-514315/videos/"
TTS_BASE = "https://estudo-exames-gpk7iv2l7a-ew.a.run.app/tts"
OGV_MAX_BYTES = 20_000_000

FONT_BOLD_CANDIDATES = (
    BALOO_FONT_PATH,
    NUNITO_FONT_PATH,
    Path(r"C:\Windows\Fonts\segoeuib.ttf"),
    Path(r"C:\Windows\Fonts\arialbd.ttf"),
)
FONT_REG_CANDIDATES = (
    NUNITO_FONT_PATH,
    BALOO_FONT_PATH,
    Path(r"C:\Windows\Fonts\segoeui.ttf"),
    Path(r"C:\Windows\Fonts\arial.ttf"),
)

BROWN_INK = (62, 39, 35)
WHITE = (255, 255, 255)
SLIDE_SS = 2

# (bg_top, bg_bot, accent, card_top, card_bot)
THEME_COLORS: dict[
    str,
    tuple[tuple[int, int, int], tuple[int, int, int], tuple[int, int, int], tuple[int, int, int], tuple[int, int, int]],
] = {
    "earth": ((218, 243, 255), (255, 250, 232), (14, 165, 233), (255, 255, 255), (236, 248, 255)),
    "words": ((249, 238, 255), (255, 242, 248), (236, 72, 153), (255, 255, 255), (253, 242, 255)),
    "stars": ((235, 240, 255), (255, 250, 228), (245, 158, 11), (255, 255, 255), (255, 250, 235)),
    "math": ((255, 247, 226), (255, 236, 214), (249, 115, 22), (255, 255, 255), (255, 246, 230)),
    "animals": ((226, 251, 236), (254, 252, 232), (34, 197, 94), (255, 255, 255), (238, 253, 243)),
}

_CHAR_SPRITES_CACHE: tuple[Image.Image | None, Image.Image | None] | None = None

SUBJECT_SCENE_SETTING: dict[str, str] = {
    "soc": "bright cozy room looking out a sunny window at a colorful landscape model with tiny trees, houses and weather clouds",
    "gal": "warm playful library desk with colorful wooden letter blocks, storybook pages and glowing musical notes",
    "cast": "magical sunlit study table with storybook cards, tiny toy props and floating punctuation sparkles",
    "ingles": "cheerful modern kids study desk with a friendly glowing tablet, colorful headphones and green/red glowing stars",
    "mat": "warm cozy magical study room with wooden counting baskets, colorful math props and soft golden sparkles",
    "nat": "sunny green nature park with clear pond, soft grass, friendly forest animals and gentle sunlight",
}

SUBJECT_MUSIC_PROMPT: dict[str, str] = {
    "soc": "Cheerful, calm children's educational background music, warm acoustic guitar, soft marimba, gentle flute, relaxed curious tempo around 100 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds",
    "gal": "Playful, warm children's educational background music, soft pizzicato strings, acoustic piano, light woodblock rhythm, cheerful tempo around 104 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds",
    "cast": "Light, magical children's educational background music, bright acoustic piano, soft celesta, gentle strings, friendly curious tempo around 104 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds",
    "ingles": "Upbeat, friendly children's educational background music, warm synth bells, soft acoustic guitar, light cheerful beat around 108 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds",
    "mat": "Cheerful, gentle, magical children's educational background music, soft acoustic piano, warm marimba, light pizzicato strings, calm playful tempo around 104 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds",
    "nat": "Warm, soothing children's nature background music, acoustic guitar, soft flute, gentle marimba and light percussion, peaceful curious tempo around 100 BPM, pure instrumental, no vocals, loop-friendly, 90 seconds",
}


def load_temas() -> list[dict]:
    return json.loads(TEMAS_PATH.read_text(encoding="utf-8"))


def find_tema(temas: list[dict], topic_id: str) -> dict:
    for tema in temas:
        if tema.get("id") == topic_id:
            return tema
    valid = ", ".join(t["id"] for t in temas)
    raise SystemExit(f"Tema '{topic_id}' não encontrado em {TEMAS_PATH.name}. Válidos: {valid}")


def run_cmd(cmd: list[str]) -> str:
    proc = subprocess.run(
        cmd,
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0:
        raise RuntimeError(f"Comando falhou ({proc.returncode}): {' '.join(cmd)}\n{proc.stderr[-1200:]}")
    return proc.stdout


def ffprobe_duration(media_path: Path) -> float:
    out = run_cmd(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration",
            "-of",
            "default=noprint_wrappers=1:nokey=1",
            str(media_path),
        ]
    )
    return float(out.strip())


def build_flow_prompt(tema: dict, scene: dict, idx: int, total: int) -> str:
    setting = SUBJECT_SCENE_SETTING.get(tema.get("subject", ""), "warm cozy magical children's study room")
    title = scene.get("title", "")
    visual = scene.get("visual") or {}
    highlight = visual.get("highlight", "")
    camera = "gentle camera push-in" if idx == 1 else ("smooth slow zoom out" if idx == total else "smooth medium tracking shot")
    action = (
        "@Mia waves cheerfully and introduces the topic with playful sparkles of curiosity while @Gatuno sits beside her tilting his head"
        if idx == 1
        else (
            "@Mia gives an encouraging smile and high-fives @Gatuno happily in a warm celebratory mood"
            if idx == total
            else f"@Mia explores '{title}' ({highlight}) with expressive friendly gestures while @Gatuno watches curiously and reacts playfully"
        )
    )
    return (
        f"16:9 720p, 3D Pixar animated style, {setting}, {action}, "
        f"vibrant child-friendly colors, soft warm lighting, {camera}, "
        "no text, no letters, no numbers, no speech, soft ambient sound only"
    )


def build_roteiro_from_tema(tema: dict) -> dict:
    topic_id = tema["id"]
    if topic_id == "mat-mult" and PILOTO_ROTEIRO_PATH.exists():
        piloto = json.loads(PILOTO_ROTEIRO_PATH.read_text(encoding="utf-8"))
        if isinstance(piloto, dict) and piloto.get("scenes"):
            return piloto

    lesson = tema.get("lesson") or {}
    raw_scenes = lesson.get("scenes") or []
    total = len(raw_scenes)
    scenes = []
    for idx, sc in enumerate(raw_scenes, start=1):
        visual = sc.get("visual") or {}
        beats = visual.get("beats") or []
        bullets = [b.get("label", "").strip() for b in beats if b.get("label")]
        scenes.append(
            {
                "id": f"cena{idx}",
                "kind": sc.get("kind", "explain"),
                "visual_type": visual.get("type", "hero"),
                "theme": visual.get("theme", "math"),
                "badge": sc.get("badge", f"Cena {idx}"),
                "title": sc.get("title", ""),
                "formula": visual.get("formula") or visual.get("highlight", ""),
                "bullets": bullets,
                "narration": sc.get("narration", ""),
                "flow_prompt": build_flow_prompt(tema, sc, idx, total),
            }
        )

    idioma = "es" if tema.get("subject") in {"cast", "ingles"} else "gl"
    return {
        "id": topic_id,
        "subject": tema.get("subject", ""),
        "materia": tema.get("materia", ""),
        "unidad": tema.get("unidad", ""),
        "titulo": lesson.get("title", tema.get("unidad", topic_id)),
        "idioma": idioma,
        "musica_prompt": SUBJECT_MUSIC_PROMPT.get(tema.get("subject", ""), SUBJECT_MUSIC_PROMPT["mat"]),
        "scenes": scenes,
    }


def render_prompts_markdown(tema: dict, roteiro: dict) -> str:
    topic_id = tema["id"]
    lines = [
        f"# Prompts Google Flow & Lyria · {tema.get('materia', '')} (`{topic_id}`)",
        "",
        f"Tema: **{roteiro.get('titulo', '')}** ({tema.get('unidad', '')})",
        "",
        "## 1. Referências de personagem (anexar no Google Flow)",
        "",
        "- `godot-app/assets/mia/mia.webp` → `@Mia`",
        "- `godot-app/assets/cat/gatuno.png` → `@Gatuno`",
        "",
        "## 2. Clipes Veo 3.1 Lite / Fast (`16:9`, `720p`)",
        "",
        f"Salve cada clipe gerado em `tools/video-packs/{topic_id}/clips/`:",
        "",
    ]
    for idx, sc in enumerate(roteiro.get("scenes", []), start=1):
        lines.append(f"{idx}. **`clips/{sc['id']}.mp4`** — *{sc.get('title', '')}*")
        lines.append(f"   > `{sc.get('flow_prompt', '')}`")
        lines.append("")

    lines.extend(
        [
            "## 3. Música de fundo (Google Music / Lyria)",
            "",
            f"Opcionalmente salve em `tools/video-packs/{topic_id}/musica/trilha_usuario.mp3` (ou `.wav`):",
            "",
            f"> `{roteiro.get('musica_prompt', '')}`",
            "",
            "## 4. Gerar e publicar no perfil mobile",
            "",
            "```powershell",
            f"python tools/produce_explore_video.py --build {topic_id}",
            f"python tools/produce_explore_video.py --publish {topic_id} --out-dir tools/video-packs/{topic_id}/out",
            "```",
            "",
        ]
    )
    return "\n".join(lines)


def cmd_list(temas: list[dict]) -> None:
    print(f"Temas em {TEMAS_PATH.relative_to(REPO_ROOT)} ({len(temas)}):")
    for t in temas:
        tid = t["id"]
        pack_dir = PACKS_DIR / tid
        exists = pack_dir.exists()
        roteiro_ok = (pack_dir / "roteiro.json").exists()
        prompts_ok = (pack_dir / "PROMPTS-GOOGLE-FLOW.md").exists()
        ogv_ok = (pack_dir / "out" / f"{tid}.ogv").exists()
        mp4_ok = (pack_dir / "out" / f"{tid}.mp4").exists()
        status = "EXISTE" if exists else "não criado"
        extras = []
        if roteiro_ok:
            extras.append("roteiro.json")
        if prompts_ok:
            extras.append("PROMPTS-GOOGLE-FLOW.md")
        if ogv_ok and mp4_ok:
            extras.append("out(.ogv+.mp4)")
        extra_str = f" [{', '.join(extras)}]" if extras else ""
        print(f"  - {tid:<10} | {t.get('materia', ''):<21} | pack: {status}{extra_str}")


def init_pack(tema: dict, force: bool = False) -> None:
    tid = tema["id"]
    pack_dir = PACKS_DIR / tid
    pack_dir.mkdir(parents=True, exist_ok=True)
    roteiro_path = pack_dir / "roteiro.json"
    prompts_path = pack_dir / "PROMPTS-GOOGLE-FLOW.md"

    if roteiro_path.exists() and not force:
        roteiro = json.loads(roteiro_path.read_text(encoding="utf-8"))
        print(f"[SKIP] {tid}/roteiro.json já existe (use --force para sobrescrever)")
    else:
        roteiro = build_roteiro_from_tema(tema)
        roteiro_path.write_text(json.dumps(roteiro, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"[OK] Criado {roteiro_path.relative_to(REPO_ROOT)}")

    if prompts_path.exists() and not force:
        print(f"[SKIP] {tid}/PROMPTS-GOOGLE-FLOW.md já existe (use --force para sobrescrever)")
    else:
        prompts_path.write_text(render_prompts_markdown(tema, roteiro), encoding="utf-8")
        print(f"[OK] Criado {prompts_path.relative_to(REPO_ROOT)}")


def validate_ogv(ogv_path: Path) -> int:
    if not ogv_path.exists():
        raise RuntimeError(f"Arquivo .ogv não encontrado: {ogv_path}")
    with ogv_path.open("rb") as fh:
        magic = fh.read(4)
    if magic != b"OggS":
        raise RuntimeError(f"Cabeçalho inválido em {ogv_path}: esperado b'OggS', obtido {magic!r}")
    size = ogv_path.stat().st_size
    if size >= OGV_MAX_BYTES:
        raise RuntimeError(f"{ogv_path.name} excede 20 MB ({size} bytes >= {OGV_MAX_BYTES})")
    return size


def encode_mobile(src_mp4: Path, topic_id: str, out_dir: Path) -> tuple[Path, Path]:
    if not src_mp4.exists():
        raise SystemExit(f"Arquivo fonte não encontrado: {src_mp4}")
    out_dir.mkdir(parents=True, exist_ok=True)
    out_ogv = out_dir / f"{topic_id}.ogv"
    out_mp4 = out_dir / f"{topic_id}.mp4"

    for qv in (6, 5, 4, 3, 2):
        run_cmd(
            [
                "ffmpeg",
                "-y",
                "-i",
                str(src_mp4),
                "-vf",
                "scale=854:480:force_original_aspect_ratio=decrease,pad=854:480:(ow-iw)/2:(oh-ih)/2,fps=24",
                "-c:v",
                "libtheora",
                "-q:v",
                str(qv),
                "-c:a",
                "libvorbis",
                "-ac",
                "1",
                "-q:a",
                "4",
                str(out_ogv),
            ]
        )
        if out_ogv.stat().st_size < OGV_MAX_BYTES:
            break
    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(src_mp4),
            "-vf",
            "scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2",
            "-c:v",
            "libx264",
            "-crf",
            "24",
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

    ogv_size = validate_ogv(out_ogv)
    mp4_size = out_mp4.stat().st_size
    print(f"[OK] Mobile encode '{topic_id}': {out_ogv.name}={ogv_size}B (OggS OK) | {out_mp4.name}={mp4_size}B")
    return out_ogv, out_mp4


def publish_gcs(topic_id: str, out_dir: Path) -> None:
    out_ogv = out_dir / f"{topic_id}.ogv"
    out_mp4 = out_dir / f"{topic_id}.mp4"
    validate_ogv(out_ogv)
    if not out_mp4.exists():
        raise SystemExit(f"Arquivo .mp4 não encontrado para publicar: {out_mp4}")

    gcloud_bin = shutil.which("gcloud")
    gsutil_bin = shutil.which("gsutil")
    errors: list[str] = []

    if gcloud_bin:
        try:
            run_cmd([gcloud_bin, "storage", "cp", str(out_ogv), str(out_mp4), GCS_VIDEOS_PREFIX])
            print(f"[OK] Publicado via gcloud storage em {GCS_VIDEOS_PREFIX} ({out_ogv.name}, {out_mp4.name})")
            return
        except Exception as exc:
            errors.append(f"gcloud: {exc}")

    if gsutil_bin:
        run_cmd([gsutil_bin, "cp", str(out_ogv), str(out_mp4), GCS_VIDEOS_PREFIX])
        print(f"[OK] Publicado via gsutil em {GCS_VIDEOS_PREFIX} ({out_ogv.name}, {out_mp4.name})")
        return

    raise RuntimeError("Nem gcloud nem gsutil funcionaram:\n" + "\n".join(errors))


def _mix_rgb(c1: tuple[int, int, int], c2: tuple[int, int, int], t: float) -> tuple[int, int, int]:
    t = max(0.0, min(1.0, t))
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


def _load_font(bold: bool, size: int, family: str = "nunito") -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    if family == "baloo":
        candidates = (BALOO_FONT_PATH, NUNITO_FONT_PATH) + FONT_BOLD_CANDIDATES
    else:
        candidates = (NUNITO_FONT_PATH, BALOO_FONT_PATH) + (FONT_BOLD_CANDIDATES if bold else FONT_REG_CANDIDATES)
    weight = 800 if bold else 700
    for path in candidates:
        if not path.exists():
            continue
        try:
            font_obj = ImageFont.truetype(str(path), size)
            if path in (BALOO_FONT_PATH, NUNITO_FONT_PATH):
                try:
                    font_obj.set_variation_by_axes([weight])
                except Exception:
                    pass
            return font_obj
        except Exception:
            continue
    return ImageFont.load_default()


def _wrap_text(draw: ImageDraw.ImageDraw, text: str, font: ImageFont.ImageFont, max_w: int) -> list[str]:
    words = text.split()
    lines: list[str] = []
    cur = ""
    for w in words:
        cand = f"{cur} {w}".strip()
        bbox = draw.textbbox((0, 0), cand, font=font)
        if bbox[2] - bbox[0] <= max_w or not cur:
            cur = cand
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def _draw_glossy_card(
    canvas: Image.Image,
    box: tuple[int, int, int, int],
    outline: tuple[int, int, int],
    top_fill: tuple[int, int, int],
    bot_fill: tuple[int, int, int],
    outline_width: int = 4,
    radius: int = 26,
    lip_px: int = 6,
) -> None:
    """Desenha cartão 3D glossy em 2x supersampling com sombra quente, borda 3D inferior e brilho."""
    x0, y0, x1, y1 = box
    w = max(12, int(round(x1 - x0)))
    h = max(12, int(round(y1 - y0)))
    w2 = w * SLIDE_SS
    h2 = h * SLIDE_SS
    r2 = min(radius * SLIDE_SS, min(w2, h2) // 2)
    ow2 = max(2, outline_width * SLIDE_SS)
    lip2 = max(0, lip_px) * SLIDE_SS
    pad = 24 + lip2
    pw = w2 + 2 * pad
    ph = h2 + 2 * pad

    sh = Image.new("RGBA", (pw, ph), (0, 0, 0, 0))
    ImageDraw.Draw(sh, "RGBA").rounded_rectangle(
        [pad, pad + 6 * SLIDE_SS, pad + w2, pad + h2 + lip2 + 6 * SLIDE_SS],
        radius=r2,
        fill=(75, 40, 15, 68),
    )
    patch = sh.filter(ImageFilter.GaussianBlur(radius=6))
    pd = ImageDraw.Draw(patch, "RGBA")

    if lip2 > 0:
        lip_col = _darken_rgb(outline, 0.70)
        pd.rounded_rectangle(
            [pad, pad + lip2, pad + w2, pad + h2 + lip2],
            radius=r2,
            fill=(lip_col[0], lip_col[1], lip_col[2], 255),
        )

    tf = np.array(top_fill, dtype=np.float32)
    bf = np.array(bot_fill, dtype=np.float32)
    mask = Image.new("L", (pw, ph), 0)
    ImageDraw.Draw(mask).rounded_rectangle([pad, pad, pad + w2, pad + h2], radius=r2, fill=248)
    t_row = np.clip((np.arange(ph, dtype=np.float32) - pad) / max(1, h2), 0.0, 1.0)[:, None]
    rgb_1d = np.clip(tf * (1.0 - t_row) + bf * t_row, 0, 255).astype(np.uint8)
    fill_arr = np.empty((ph, pw, 4), dtype=np.uint8)
    fill_arr[:, :, :3] = np.broadcast_to(rgb_1d[:, None, :], (ph, pw, 3))
    fill_arr[:, :, 3] = np.array(mask, dtype=np.uint8)
    patch.alpha_composite(Image.fromarray(fill_arr, "RGBA"))

    inset = max(2, ow2 // 2)
    gloss_mask = Image.new("L", (pw, ph), 0)
    ImageDraw.Draw(gloss_mask).rounded_rectangle(
        [pad + inset, pad + inset, pad + w2 - inset, pad + h2 - inset],
        radius=max(4, r2 - inset),
        fill=255,
    )
    band_top = pad + inset
    band_bot = min(ph, band_top + max(4, int(round(h2 * 0.30))))
    gm_arr = np.array(gloss_mask, dtype=np.float32)
    ga = np.zeros((ph, pw), dtype=np.uint8)
    if band_bot > band_top:
        gt = np.linspace(0.54, 0.05, band_bot - band_top, dtype=np.float32)[:, None]
        ga[band_top:band_bot, :] = np.clip(gm_arr[band_top:band_bot, :] * gt, 0, 255).astype(np.uint8)
    gloss_arr = np.empty((ph, pw, 4), dtype=np.uint8)
    gloss_arr[:, :, :3] = 255
    gloss_arr[:, :, 3] = ga
    patch.alpha_composite(Image.fromarray(gloss_arr, "RGBA"))

    pd = ImageDraw.Draw(patch, "RGBA")
    pd.rounded_rectangle(
        [pad, pad, pad + w2, pad + h2],
        radius=r2,
        outline=(outline[0], outline[1], outline[2], 255),
        width=ow2,
    )

    patch_1x = patch.resize((max(4, pw // SLIDE_SS), max(4, ph // SLIDE_SS)), Image.Resampling.LANCZOS)
    pad_1x = pad // SLIDE_SS
    canvas.alpha_composite(patch_1x, dest=(x0 - pad_1x, y0 - pad_1x))


def _load_character_sprites() -> tuple[Image.Image | None, Image.Image | None]:
    global _CHAR_SPRITES_CACHE
    if _CHAR_SPRITES_CACHE is not None:
        return _CHAR_SPRITES_CACHE

    def _scaled(path: Path, target_h: int) -> Image.Image | None:
        if not path.exists():
            return None
        with Image.open(path) as raw:
            im = raw.convert("RGBA")
            w, h = im.size
            new_w = max(1, int(round(w * (target_h / max(1, h)))))
            return im.resize((new_w, target_h), Image.Resampling.LANCZOS)

    mia = _scaled(MIA_SPRITE_PATH, 315)
    gatuno = _scaled(GATUNO_SPRITE_PATH, 195)
    _CHAR_SPRITES_CACHE = (mia, gatuno)
    return _CHAR_SPRITES_CACHE


def _render_pil_slide(scene: dict, out_png: Path) -> None:
    theme_name = scene.get("theme", "math")
    bg_top, bg_bot, accent, card_top, card_bot = THEME_COLORS.get(theme_name, THEME_COLORS["math"])

    t_y = np.linspace(0.0, 1.0, 720, dtype=np.float32)[:, None]
    top_arr = np.array(bg_top, dtype=np.float32)
    bot_arr = np.array(bg_bot, dtype=np.float32)
    bg_1d = np.clip(top_arr * (1.0 - t_y) + bot_arr * t_y, 0, 255).astype(np.uint8)
    bg_arr = np.empty((720, 1280, 4), dtype=np.uint8)
    bg_arr[:, :, :3] = np.broadcast_to(bg_1d[:, None, :], (720, 1280, 3))
    bg_arr[:, :, 3] = 255
    img = Image.fromarray(bg_arr, "RGBA")

    # Bolhas pastel suaves decorativas no fundo
    deco = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    dd = ImageDraw.Draw(deco, "RGBA")
    soft_acc = _mix_rgb(accent, WHITE, 0.55)
    for cx, cy, rad, col, alpha in (
        (1140, 110, 145, WHITE, 115),
        (160, 620, 155, soft_acc, 75),
        (1040, 560, 180, soft_acc, 85),
        (560, 80, 95, WHITE, 95),
    ):
        dd.ellipse([cx - rad, cy - rad, cx + rad, cy + rad], fill=(col[0], col[1], col[2], alpha))
    img.alpha_composite(deco)

    probe = ImageDraw.Draw(img, "RGBA")
    font_badge = _load_font(True, 24, family="baloo")
    font_title = _load_font(True, 40, family="baloo")
    font_formula = _load_font(True, 30, family="baloo")
    font_bullet = _load_font(True, 24, family="nunito")

    # 1. Pílula badge 3D glossy no topo esquerdo
    y_cur = 34
    badge = (scene.get("badge") or "").strip()
    if badge:
        bb = probe.textbbox((0, 0), badge, font=font_badge)
        bw = max(140, (bb[2] - bb[0]) + 48)
        _draw_glossy_card(
            img,
            (56, y_cur, 56 + bw, y_cur + 48),
            outline=_darken_rgb(accent, 0.78),
            top_fill=_mix_rgb(accent, WHITE, 0.25),
            bot_fill=accent,
            outline_width=3,
            radius=24,
            lip_px=4,
        )
        d = ImageDraw.Draw(img, "RGBA")
        tx = 56 + (bw - (bb[2] - bb[0])) // 2 - bb[0]
        ty = y_cur + (48 - (bb[3] - bb[1])) // 2 - bb[1] - 1
        d.text((tx, ty), badge, font=font_badge, fill=WHITE)
        y_cur += 62

    # 2. Cartão de título 3D glossy (largura total segura acima dos personagens)
    title = (scene.get("title") or "").strip()
    if title:
        title_lines = _wrap_text(probe, title, font_title, 1080)
        title_h = max(80, len(title_lines) * 48 + 28)
        _draw_glossy_card(
            img,
            (56, y_cur, 1224, y_cur + title_h),
            outline=accent,
            top_fill=card_top,
            bot_fill=card_bot,
            outline_width=4,
            radius=28,
            lip_px=6,
        )
        d = ImageDraw.Draw(img, "RGBA")
        ty = y_cur + 14
        for line in title_lines:
            d.text((90, ty), line, font=font_title, fill=BROWN_INK)
            ty += 48
        y_cur += title_h + 18

    # Zona esquerda (x=56..895) garante zero sobreposição com Mía + Gatuno no canto inferior direito
    card_x0, card_x1 = 56, 895

    # 3. Cartão da fórmula / destaque 3D glossy
    formula = (scene.get("formula") or "").strip()
    if formula:
        f_lines = _wrap_text(probe, formula, font_formula, 770)
        if len(f_lines) > 1:
            font_formula = _load_font(True, 26, family="baloo")
            f_lines = _wrap_text(probe, formula, font_formula, 770)
        f_h = max(62, len(f_lines) * 36 + 24)
        _draw_glossy_card(
            img,
            (card_x0, y_cur, card_x1, y_cur + f_h),
            outline=accent,
            top_fill=_mix_rgb(accent, WHITE, 0.86),
            bot_fill=_mix_rgb(accent, WHITE, 0.72),
            outline_width=3,
            radius=22,
            lip_px=5,
        )
        d = ImageDraw.Draw(img, "RGBA")
        fy = y_cur + 12
        f_color = _darken_rgb(accent, 0.56)
        for line in f_lines:
            d.text((card_x0 + 28, fy), line, font=font_formula, fill=f_color)
            fy += 36
        y_cur += f_h + 16

    # 4. Cartões 3D glossy para bullets
    bullets = scene.get("bullets") or []
    avail_h = max(120, 692 - y_cur)
    max_bullets = min(4, len(bullets))
    compact = max_bullets >= 4 or avail_h < 250
    if compact:
        font_bullet = _load_font(True, 22, family="nunito")
    line_step = 28 if compact else 32
    pad_v = 10 if compact else 14
    gap_y = 10 if compact else 14

    for bullet in bullets[:4]:
        b_lines = _wrap_text(probe, str(bullet), font_bullet, 725)
        b_h = max(50 if compact else 56, len(b_lines) * line_step + pad_v * 2)
        if y_cur + b_h > 698:
            break
        _draw_glossy_card(
            img,
            (card_x0, y_cur, card_x1, y_cur + b_h),
            outline=_mix_rgb(accent, WHITE, 0.35),
            top_fill=WHITE,
            bot_fill=card_bot,
            outline_width=3,
            radius=20,
            lip_px=4,
        )
        d = ImageDraw.Draw(img, "RGBA")
        dot_cy = y_cur + b_h // 2
        d.ellipse([card_x0 + 22, dot_cy - 9, card_x0 + 40, dot_cy + 9], fill=accent, outline=WHITE, width=2)
        by = y_cur + pad_v - 1
        for line in b_lines:
            d.text((card_x0 + 54, by), line, font=font_bullet, fill=BROWN_INK)
            by += line_step
        y_cur += b_h + gap_y

    # 5. Compor Mía + Gatuno no canto inferior direito sem cobrir texto
    mia_sp, gatuno_sp = _load_character_sprites()
    shadow_layer = Image.new("RGBA", (1280, 720), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow_layer, "RGBA")
    if mia_sp is not None:
        mx, my = 1055, 706 - mia_sp.height
        sd.ellipse([mx + 25, 686, mx + mia_sp.width - 20, 712], fill=(75, 40, 15, 55))
    if gatuno_sp is not None:
        gx, gy = 928, 706 - gatuno_sp.height
        sd.ellipse([gx + 15, 688, gx + gatuno_sp.width - 15, 712], fill=(75, 40, 15, 55))
    img.alpha_composite(shadow_layer.filter(ImageFilter.GaussianBlur(radius=6)))

    if mia_sp is not None:
        img.alpha_composite(mia_sp, dest=(1055, 706 - mia_sp.height))
    if gatuno_sp is not None:
        img.alpha_composite(gatuno_sp, dest=(928, 706 - gatuno_sp.height))

    img.convert("RGB").save(out_png)


def _fetch_tts(narration: str, audio_path: Path, hash_file: Path) -> float:
    text_hash = hashlib.sha256(narration.encode("utf-8")).hexdigest()
    cached_hash = hash_file.read_text(encoding="utf-8").strip() if hash_file.exists() else ""
    if not audio_path.exists() or cached_hash != text_hash or audio_path.stat().st_size <= 2000:
        url = f"{TTS_BASE}?text={quote(narration)}"
        last_err: Exception | None = None
        for attempt in range(1, 4):
            try:
                resp = requests.get(url, timeout=180)
                resp.raise_for_status()
                if len(resp.content) <= 2000:
                    raise ValueError(f"Áudio TTS muito pequeno ({len(resp.content)} bytes)")
                audio_path.write_bytes(resp.content)
                hash_file.write_text(text_hash, encoding="utf-8")
                last_err = None
                break
            except Exception as exc:
                last_err = exc
                if attempt < 3:
                    time.sleep(3)
        if last_err is not None:
            raise RuntimeError(f"Falha ao baixar TTS: {last_err}")
    return ffprobe_duration(audio_path)


def build_pack(tema: dict, out_dir: Path | None = None) -> tuple[Path, Path]:
    tid = tema["id"]
    pack_dir = PACKS_DIR / tid
    roteiro_path = pack_dir / "roteiro.json"
    if not roteiro_path.exists():
        init_pack(tema, force=False)
    roteiro = json.loads(roteiro_path.read_text(encoding="utf-8"))

    audio_dir = pack_dir / "audio"
    clips_dir = pack_dir / "clips"
    tmp_dir = pack_dir / "tmp"
    musica_dir = pack_dir / "musica"
    final_out_dir = out_dir or (pack_dir / "out")
    for d in (audio_dir, clips_dir, tmp_dir, musica_dir, final_out_dir):
        d.mkdir(parents=True, exist_ok=True)

    scenes = list(roteiro.get("scenes", []))
    cancao_file = next(
        (p for p in (musica_dir / "cancao_cena.mp3", musica_dir / "cancao_cena.wav") if p.exists()),
        None,
    )
    if cancao_file is not None:
        raw_lyrics = roteiro.get("song_lyrics")
        if isinstance(raw_lyrics, list):
            lyric_lines = [str(line).strip() for line in raw_lyrics if str(line).strip()]
        elif isinstance(raw_lyrics, str):
            lyric_lines = [line.strip() for line in raw_lyrics.splitlines() if line.strip()]
        else:
            lyric_lines = []
        song_scene = {
            "id": "cancao",
            "kind": "song",
            "theme": (scenes[0].get("theme") if scenes else None) or "math",
            "badge": "🎤 Karaoké",
            "title": "🎵 ¡Hora de cantar!",
            "formula": roteiro.get("titulo") or "¡Canta con Mía y Gatuno!",
            "bullets": lyric_lines[:4] if lyric_lines else ["🎵 ¡Sube el volumen y canta!"],
            "_is_song": True,
        }
        insert_idx = next(
            (i for i, s in enumerate(scenes) if s.get("kind") == "outro"),
            max(0, len(scenes) - 1),
        )
        scenes.insert(insert_idx, song_scene)

    segments: list[Path] = []
    song_interval: tuple[float, float] | None = None
    t_cursor = 0.0

    for sc in scenes:
        sc_id = sc["id"]
        is_song = bool(sc.get("_is_song")) and cancao_file is not None
        if is_song:
            assert cancao_file is not None
            audio_src = cancao_file
            dur = ffprobe_duration(audio_src)
            fade_out_st = max(0.0, dur - 1.0)
            audio_filter = (
                f"loudnorm=I=-15:TP=-1.5:LRA=11,"
                f"afade=t=in:st=0:d=0.35,afade=t=out:st={fade_out_st:.3f}:d=1.0,"
                f"aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo"
            )
            seg_dur_arg = f"{dur:.3f}"
        else:
            audio_src = audio_dir / f"{sc_id}.mp3"
            hash_file = audio_dir / f"{sc_id}.sha256"
            dur = _fetch_tts(sc.get("narration", ""), audio_src, hash_file)
            audio_filter = "aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo"
            seg_dur_arg = f"{dur + 0.35:.3f}"

        seg_mp4 = tmp_dir / f"{sc_id}_seg.mp4"
        clip_src = clips_dir / f"{sc_id}.mp4"
        if clip_src.exists():
            run_cmd(
                [
                    "ffmpeg",
                    "-y",
                    "-stream_loop",
                    "-1",
                    "-i",
                    str(clip_src),
                    "-i",
                    str(audio_src),
                    "-t",
                    seg_dur_arg,
                    "-filter_complex",
                    f"[0:v]scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2,fps=24[vout];[1:a]{audio_filter}[aout]",
                    "-map",
                    "[vout]",
                    "-map",
                    "[aout]",
                    "-c:v",
                    "libx264",
                    "-crf",
                    "20",
                    "-pix_fmt",
                    "yuv420p",
                    "-c:a",
                    "aac",
                    "-b:a",
                    "128k",
                    "-shortest",
                    str(seg_mp4),
                ]
            )
        else:
            slide_png = tmp_dir / f"{sc_id}.png"
            _render_pil_slide(sc, slide_png)
            run_cmd(
                [
                    "ffmpeg",
                    "-y",
                    "-loop",
                    "1",
                    "-framerate",
                    "24",
                    "-i",
                    str(slide_png),
                    "-i",
                    str(audio_src),
                    "-t",
                    seg_dur_arg,
                    "-filter_complex",
                    f"[1:a]{audio_filter}[aout]",
                    "-map",
                    "0:v:0",
                    "-map",
                    "[aout]",
                    "-c:v",
                    "libx264",
                    "-crf",
                    "20",
                    "-pix_fmt",
                    "yuv420p",
                    "-c:a",
                    "aac",
                    "-b:a",
                    "128k",
                    "-shortest",
                    str(seg_mp4),
                ]
            )
        real_seg_dur = ffprobe_duration(seg_mp4)
        if is_song:
            song_interval = (t_cursor, t_cursor + real_seg_dur)
        t_cursor += real_seg_dur
        segments.append(seg_mp4)

    concat_txt = tmp_dir / "concat.txt"
    concat_txt.write_text(
        "\n".join(f"file '{seg.resolve().as_posix()}'" for seg in segments) + "\n",
        encoding="utf-8",
    )
    master_mp4 = tmp_dir / f"{tid}_master.mp4"
    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-f",
            "concat",
            "-safe",
            "0",
            "-i",
            str(concat_txt),
            "-c",
            "copy",
            str(master_mp4),
        ]
    )

    user_music = next((p for p in (musica_dir / "trilha_usuario.mp3", musica_dir / "trilha_usuario.wav") if p.exists()), None)
    if user_music:
        mixed_mp4 = tmp_dir / f"{tid}_mixed.mp4"
        if song_interval is not None:
            s_st, s_en = song_interval
            bg_filter = f"[1:a]volume='if(between(t,{s_st:.3f},{s_en:.3f}),0,0.14)':eval=frame[bg]"
        else:
            bg_filter = "[1:a]volume=0.14[bg]"
        run_cmd(
            [
                "ffmpeg",
                "-y",
                "-i",
                str(master_mp4),
                "-stream_loop",
                "-1",
                "-i",
                str(user_music),
                "-filter_complex",
                f"{bg_filter};[0:a][bg]amix=inputs=2:duration=first:dropout_transition=2[aout]",
                "-map",
                "0:v:0",
                "-map",
                "[aout]",
                "-c:v",
                "copy",
                "-c:a",
                "aac",
                "-b:a",
                "128k",
                "-shortest",
                str(mixed_mp4),
            ]
        )
        master_mp4 = mixed_mp4

    return encode_mobile(master_mp4, tid, final_out_dir)


def main() -> None:
    parser = argparse.ArgumentParser(description="Fábrica de vídeos do Explorar")
    parser.add_argument("--list", action="store_true", help="Lista os 6 temas e status dos packs")
    parser.add_argument("--init-all", action="store_true", help="Inicializa packs dos 6 temas")
    parser.add_argument("--init", metavar="TOPIC_ID", help="Inicializa pack de um tema")
    parser.add_argument("--force", action="store_true", help="Permite sobrescrever roteiro.json/PROMPTS-GOOGLE-FLOW.md")
    parser.add_argument("--encode-mobile", metavar="SRC_MP4", help="Codifica MP4 fonte no perfil mobile (.ogv + .mp4)")
    parser.add_argument("--publish", metavar="TOPIC_ID", help="Publica .ogv e .mp4 no GCS")
    parser.add_argument("--build", metavar="TOPIC_ID", help="Monta vídeo a partir de tools/video-packs/<id>/")
    parser.add_argument("--id", dest="topic_id", help="ID do tema (usado com --encode-mobile)")
    parser.add_argument("--out-dir", help="Diretório de saída dos arquivos .ogv e .mp4")
    args = parser.parse_args()

    temas = load_temas()

    if args.list:
        cmd_list(temas)
        return

    if args.init_all:
        for tema in temas:
            init_pack(tema, force=args.force)
        return

    if args.init:
        init_pack(find_tema(temas, args.init), force=args.force)
        return

    if args.encode_mobile:
        if not args.topic_id:
            raise SystemExit("--encode-mobile requer --id <topic_id>")
        out_dir = Path(args.out_dir) if args.out_dir else (PACKS_DIR / args.topic_id / "out")
        encode_mobile(Path(args.encode_mobile), args.topic_id, out_dir)
        return

    if args.publish:
        find_tema(temas, args.publish)
        out_dir = Path(args.out_dir) if args.out_dir else (PACKS_DIR / args.publish / "out")
        publish_gcs(args.publish, out_dir)
        return

    if args.build:
        tema = find_tema(temas, args.build)
        out_dir = Path(args.out_dir) if args.out_dir else (PACKS_DIR / args.build / "out")
        build_pack(tema, out_dir=out_dir)
        return

    parser.print_help()
    sys.exit(1)


if __name__ == "__main__":
    main()
