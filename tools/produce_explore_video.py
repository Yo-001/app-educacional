"""Fábrica reutilizável de vídeos do Explorar (packs, slides/clipes, perfil mobile e upload GCS)."""

from __future__ import annotations

import argparse
import hashlib
import json
import math
import re
import shutil
import subprocess
import sys
import time
import wave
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
VIDEO_FPS = 24
VIDEO_W = 1280
VIDEO_H = 720
DOWNLOAD_TOPIC_KEYS: dict[str, str] = {
    "castu34": "cast-u34",
    "engu3": "eng-u3",
    "galu34": "gal-u34",
    "natvert": "nat-vert",
    "socs3": "soc-s3",
    "matmult": "mat-mult",
}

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
            "-af",
            "alimiter=limit=0.70:attack=2:release=50:level=disabled",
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

    if topic_id == "mat-mult":
        manifest_path = REPO_ROOT / "piloto-video-mat" / "out" / "manifest.json"
        manifest = json.loads(manifest_path.read_text(encoding="utf-8")) if manifest_path.exists() else {}
        piloto_roteiro = json.loads(PILOTO_ROTEIRO_PATH.read_text(encoding="utf-8")) if PILOTO_ROTEIRO_PATH.exists() else {}
        song_tempo = max(0.75, min(1.0, float(manifest.get("song_tempo") or piloto_roteiro.get("song_tempo", 0.86))))
        base_bpm = float(piloto_roteiro.get("song_bpm") or 108)
        effective_bpm = round(base_bpm * song_tempo, 2)
        song_interval = manifest.get("song_interval")
        explain_intervals = manifest.get("explain_intervals")
        if (song_interval is None or explain_intervals is None) and isinstance(manifest.get("scenes"), list):
            explain_intervals = []
            for sc in manifest["scenes"]:
                sid = sc.get("id")
                if sid == "cena4":
                    song_interval = [sc.get("start_s"), sc.get("end_s")]
                else:
                    kind = "intro" if sid == "cena1" else ("outro" if sid == "cena6" else "explain")
                    explain_intervals.append({"id": sid, "kind": kind, "start": sc.get("start_s"), "end": sc.get("end_s")})
        has_real_mp3 = (
            (REPO_ROOT / "piloto-video-mat" / "musica" / "cancao_67.mp3").exists()
            or (PACKS_DIR / "mat-mult" / "musica" / "cancao_cena.mp3").exists()
        )
        song_source = manifest.get("song_source") or ("real_mp3" if has_real_mp3 else "none")
        meta = {
            "topic_id": topic_id,
            "song_source": song_source,
            "song_tempo": song_tempo,
            "effective_bpm": effective_bpm,
            "song_interval": song_interval,
            "explain_intervals": explain_intervals or [],
            "total_duration_s": round(ffprobe_duration(out_mp4), 3),
            "sha256_mp4": _sha256_file(out_mp4),
            "sha256_ogv": _sha256_file(out_ogv),
        }
        (out_dir / "build_meta.json").write_text(json.dumps(meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    return out_ogv, out_mp4


def _sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1_048_576), b""):
            h.update(chunk)
    return h.hexdigest()


def cmd_import_downloads() -> None:
    downloads_dir = Path.home() / "Downloads"
    if not downloads_dir.exists():
        raise SystemExit(f"Pasta Downloads não encontrada: {downloads_dir}")

    candidates: dict[str, list[Path]] = {tid: [] for tid in DOWNLOAD_TOPIC_KEYS.values()}
    for entry in downloads_dir.iterdir():
        if not entry.is_file() or entry.suffix.lower() not in {".mp3", ".wav"}:
            continue
        norm = re.sub(r"[\s\-_]+", "", entry.stem.lower())
        for key, tid in DOWNLOAD_TOPIC_KEYS.items():
            if key in norm:
                candidates[tid].append(entry)

    imported: list[str] = []
    missing: list[str] = []
    for tid in DOWNLOAD_TOPIC_KEYS.values():
        files = candidates[tid]
        if not files:
            missing.append(tid)
            continue
        files.sort(key=lambda p: (0 if p.suffix.lower() == ".mp3" else 1, -p.stat().st_mtime))
        src = files[0]
        musica_dir = PACKS_DIR / tid / "musica"
        musica_dir.mkdir(parents=True, exist_ok=True)
        ext = src.suffix.lower()
        dst = musica_dir / f"cancao_cena{ext}"
        alt = musica_dir / ("cancao_cena.wav" if ext == ".mp3" else "cancao_cena.mp3")
        if alt.exists():
            alt.unlink()
        shutil.copy2(src, dst)
        imported.append(f"  - {tid}: {src.name} -> {dst.relative_to(REPO_ROOT)}")

    print("Importação de Downloads concluída:")
    if imported:
        print("Importados:")
        for line in imported:
            print(line)
    else:
        print("Nenhum arquivo correspondente encontrado em Downloads.")
    if missing:
        print("Sem arquivo correspondente:", ", ".join(missing))


def _check_publish_gate(topic_id: str, out_dir: Path) -> None:
    meta_path = out_dir / "build_meta.json"
    if not meta_path.exists():
        raise SystemExit(
            f"Publicação bloqueada para '{topic_id}': {meta_path} não encontrado (rode --build antes ou use --skip-qa)."
        )
    meta = json.loads(meta_path.read_text(encoding="utf-8"))
    if meta.get("song_source") != "real_mp3":
        raise SystemExit(
            f"Publicação bloqueada para '{topic_id}': song_source='{meta.get('song_source')}' (exigido 'real_mp3')."
        )
    review_script = Path(__file__).resolve().parent / "review_explore_video.py"
    if not review_script.exists():
        raise SystemExit(
            f"Publicação bloqueada para '{topic_id}': {review_script.name} não encontrado (use --skip-qa para ignorar)."
        )
    proc = subprocess.run(
        [sys.executable, str(review_script), "--check-gate", topic_id],
        stdout=subprocess.PIPE,
        stderr=subprocess.PIPE,
        text=True,
        encoding="utf-8",
        errors="replace",
    )
    if proc.returncode != 0 or "APPROVED" not in proc.stdout:
        detail = (proc.stdout.strip() or proc.stderr.strip() or f"exit={proc.returncode}")
        raise SystemExit(f"Publicação bloqueada pelo gate QA para '{topic_id}': {detail}")


def publish_gcs(topic_id: str, out_dir: Path, skip_qa: bool = False) -> None:
    if not skip_qa:
        _check_publish_gate(topic_id, out_dir)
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


def _strip_emoji(text: str) -> str:
    cleaned = re.sub(r"[\U0001F000-\U0001FAFF\u2600-\u27BF]+", "", text)
    return re.sub(r"\s{2,}", " ", cleaned).strip()


def _write_wav(path: Path, samples: np.ndarray, sr: int = 44100) -> None:
    arr = np.clip(samples, -1.0, 1.0)
    if arr.ndim == 1:
        arr = np.stack([arr, arr], axis=1)
    pcm = (arr * 32767.0).astype("<i2")
    with wave.open(str(path), "wb") as wf:
        wf.setnchannels(2)
        wf.setsampwidth(2)
        wf.setframerate(sr)
        wf.writeframes(pcm.tobytes())


def _synth_preview_song_wav(out_wav: Path, duration_s: float = 22.0, bpm: int = 104) -> None:
    sr = 44100
    n = int(round(duration_s * sr))
    t = np.arange(n, dtype=np.float32) / sr
    beat_dur = 60.0 / max(60, bpm)
    half_beat = beat_dur * 0.5

    # C - G - Am - F cheerful kids pop progression
    chords = [
        (261.63, 329.63, 392.00, 130.81),
        (196.00, 246.94, 293.66, 98.00),
        (220.00, 261.63, 329.63, 110.00),
        (174.61, 220.00, 261.63, 87.31),
    ]
    melody_notes = [
        523.25, 587.33, 659.25, 523.25,
        783.99, 659.25, 587.33, 523.25,
        659.25, 698.46, 783.99, 659.25,
        587.33, 523.25, 659.25, 523.25,
    ]

    step_idx = (t / half_beat).astype(np.int32)
    local_t = t - step_idx * half_beat
    bar_idx = (step_idx // 8) % len(chords)

    chord_sig = np.zeros(n, dtype=np.float32)
    bass_sig = np.zeros(n, dtype=np.float32)
    mel_sig = np.zeros(n, dtype=np.float32)

    beat_idx = (t / beat_dur).astype(np.int32)
    beat_local = t - beat_idx * beat_dur
    kick_env = np.exp(-beat_local * 26.0)
    kick = np.sin(2.0 * np.pi * (55.0 + 95.0 * np.exp(-beat_local * 40.0)) * beat_local) * kick_env * 0.28

    for ci, (f1, f2, f3, fb) in enumerate(chords):
        m = bar_idx == ci
        if not np.any(m):
            continue
        tm = t[m]
        chord_env = 0.55 + 0.45 * np.exp(-(tm % beat_dur) * 4.0)
        chord_sig[m] = (
            np.sin(2.0 * np.pi * f1 * tm)
            + np.sin(2.0 * np.pi * f2 * tm)
            + np.sin(2.0 * np.pi * f3 * tm)
        ) * 0.09 * chord_env
        bass_sig[m] = np.sin(2.0 * np.pi * fb * tm) * np.exp(-(tm % beat_dur) * 3.5) * 0.22

    mel_freqs = np.array([melody_notes[i % len(melody_notes)] for i in range(int(step_idx.max()) + 1)], dtype=np.float32)
    mf = mel_freqs[step_idx]
    mel_env = np.exp(-local_t * 7.0) * np.minimum(1.0, local_t / 0.008)
    mel_sig = (np.sin(2.0 * np.pi * mf * t) + 0.25 * np.sin(4.0 * np.pi * mf * t)) * mel_env * 0.22

    mix_l = chord_sig + bass_sig + kick + mel_sig * 0.92
    mix_r = chord_sig * 0.95 + bass_sig + kick + mel_sig * 1.05
    stereo = np.stack([mix_l, mix_r], axis=1)

    fade_n = int(0.15 * sr)
    if fade_n > 0 and n > 2 * fade_n:
        ramp = np.linspace(0.0, 1.0, fade_n, dtype=np.float32)[:, None]
        stereo[:fade_n] *= ramp
        stereo[-fade_n:] *= ramp[::-1]

    rms = float(np.sqrt(np.mean(stereo ** 2))) + 1e-8
    stereo = stereo * (0.17 / rms)
    _write_wav(out_wav, stereo, sr=sr)


def _synth_soft_bg_wav(out_wav: Path, duration_s: float = 40.0, bpm: int = 100) -> None:
    sr = 44100
    n = int(round(duration_s * sr))
    t = np.arange(n, dtype=np.float32) / sr
    beat_dur = 60.0 / max(60, bpm)
    half_beat = beat_dur * 0.5

    chords = [
        (261.63, 329.63, 392.00),
        (220.00, 261.63, 329.63),
        (174.61, 220.00, 261.63),
        (196.00, 246.94, 293.66),
    ]
    arp = [523.25, 659.25, 783.99, 659.25, 523.25, 659.25, 587.33, 493.88]

    step_idx = (t / half_beat).astype(np.int32)
    local_t = t - step_idx * half_beat
    bar_idx = (step_idx // 8) % len(chords)

    pad = np.zeros(n, dtype=np.float32)
    for ci, (f1, f2, f3) in enumerate(chords):
        m = bar_idx == ci
        if not np.any(m):
            continue
        tm = t[m]
        pad[m] = (
            np.sin(2.0 * np.pi * f1 * tm)
            + 0.8 * np.sin(2.0 * np.pi * f2 * tm)
            + 0.7 * np.sin(2.0 * np.pi * f3 * tm)
        ) * 0.08

    arp_freqs = np.array([arp[i % len(arp)] for i in range(int(step_idx.max()) + 1)], dtype=np.float32)
    af = arp_freqs[step_idx]
    arp_env = np.exp(-local_t * 5.5) * np.minimum(1.0, local_t / 0.012)
    kalimba = (np.sin(2.0 * np.pi * af * t) + 0.15 * np.sin(4.0 * np.pi * af * t)) * arp_env * 0.11

    mono = pad + kalimba
    stereo = np.stack([mono * 0.98, mono * 1.02], axis=1)
    fade_n = int(0.4 * sr)
    if fade_n > 0 and n > 2 * fade_n:
        ramp = np.linspace(0.0, 1.0, fade_n, dtype=np.float32)[:, None]
        stereo[:fade_n] *= ramp
        stereo[-fade_n:] *= ramp[::-1]

    rms = float(np.sqrt(np.mean(stereo ** 2))) + 1e-8
    stereo = stereo * (0.12 / rms)
    _write_wav(out_wav, stereo, sr=sr)


def _patch_to_arrays(im: Image.Image) -> tuple[np.ndarray, np.ndarray]:
    arr = np.array(im.convert("RGBA"), dtype=np.float32)
    return arr[:, :, :3], arr[:, :, 3:4] / 255.0


def _composite_patch(
    canvas_f32: np.ndarray,
    patch_rgb: np.ndarray,
    patch_a: np.ndarray,
    x: int,
    y: int,
    opacity: float = 1.0,
) -> None:
    if opacity <= 0.005:
        return
    ph, pw = patch_rgb.shape[:2]
    ch, cw = canvas_f32.shape[:2]
    x0 = max(0, x)
    y0 = max(0, y)
    x1 = min(cw, x + pw)
    y1 = min(ch, y + ph)
    if x1 <= x0 or y1 <= y0:
        return
    px0 = x0 - x
    py0 = y0 - y
    px1 = px0 + (x1 - x0)
    py1 = py0 + (y1 - y0)
    a = patch_a[py0:py1, px0:px1] * opacity
    canvas_f32[y0:y1, x0:x1] = canvas_f32[y0:y1, x0:x1] * (1.0 - a) + patch_rgb[py0:py1, px0:px1] * a


def _draw_bg_canvas(theme_name: str) -> Image.Image:
    bg_top, bg_bot, accent, _, _ = THEME_COLORS.get(theme_name, THEME_COLORS["math"])
    t_y = np.linspace(0.0, 1.0, VIDEO_H, dtype=np.float32)[:, None]
    top_arr = np.array(bg_top, dtype=np.float32)
    bot_arr = np.array(bg_bot, dtype=np.float32)
    bg_1d = np.clip(top_arr * (1.0 - t_y) + bot_arr * t_y, 0, 255).astype(np.uint8)
    bg_arr = np.empty((VIDEO_H, VIDEO_W, 4), dtype=np.uint8)
    bg_arr[:, :, :3] = np.broadcast_to(bg_1d[:, None, :], (VIDEO_H, VIDEO_W, 3))
    bg_arr[:, :, 3] = 255
    img = Image.fromarray(bg_arr, "RGBA")

    deco = Image.new("RGBA", (VIDEO_W, VIDEO_H), (0, 0, 0, 0))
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
    return img


def _make_star_sprite(size: int, color: tuple[int, int, int]) -> tuple[np.ndarray, np.ndarray]:
    ss = 2
    s2 = size * ss
    im = Image.new("RGBA", (s2, s2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    cx = cy = s2 / 2.0
    r_out = s2 * 0.44
    r_in = s2 * 0.20
    pts: list[tuple[float, float]] = []
    for k in range(10):
        ang = -math.pi / 2.0 + k * (math.pi / 5.0)
        r = r_out if k % 2 == 0 else r_in
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    d.polygon(pts, fill=(color[0], color[1], color[2], 230), outline=(255, 255, 255, 240), width=3)
    d.ellipse([cx - r_in * 0.45, cy - r_in * 0.45, cx + r_in * 0.45, cy + r_in * 0.45], fill=(255, 255, 255, 160))
    return _patch_to_arrays(im.resize((size, size), Image.Resampling.LANCZOS))


def _make_bubble_sprite(size: int, color: tuple[int, int, int]) -> tuple[np.ndarray, np.ndarray]:
    ss = 2
    s2 = size * ss
    im = Image.new("RGBA", (s2, s2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    m = 4
    d.ellipse([m, m, s2 - m, s2 - m], fill=(color[0], color[1], color[2], 125), outline=(255, 255, 255, 210), width=4)
    d.ellipse([s2 * 0.24, s2 * 0.22, s2 * 0.46, s2 * 0.44], fill=(255, 255, 255, 215))
    return _patch_to_arrays(im.resize((size, size), Image.Resampling.LANCZOS))


def _make_note_sprite(size: int, color: tuple[int, int, int], double: bool = False) -> tuple[np.ndarray, np.ndarray]:
    ss = 2
    s2 = size * ss
    im = Image.new("RGBA", (s2, s2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    fill = (color[0], color[1], color[2], 235)
    rim = (255, 255, 255, 230)
    if double:
        d.ellipse([s2 * 0.14, s2 * 0.62, s2 * 0.42, s2 * 0.84], fill=fill, outline=rim, width=2)
        d.ellipse([s2 * 0.56, s2 * 0.54, s2 * 0.84, s2 * 0.76], fill=fill, outline=rim, width=2)
        d.rectangle([s2 * 0.36, s2 * 0.20, s2 * 0.44, s2 * 0.72], fill=fill)
        d.rectangle([s2 * 0.78, s2 * 0.12, s2 * 0.86, s2 * 0.64], fill=fill)
        d.polygon([(s2 * 0.36, s2 * 0.20), (s2 * 0.86, s2 * 0.12), (s2 * 0.86, s2 * 0.25), (s2 * 0.36, s2 * 0.33)], fill=fill)
    else:
        d.ellipse([s2 * 0.22, s2 * 0.60, s2 * 0.54, s2 * 0.84], fill=fill, outline=rim, width=2)
        d.rectangle([s2 * 0.46, s2 * 0.16, s2 * 0.56, s2 * 0.72], fill=fill)
        d.polygon([(s2 * 0.46, s2 * 0.16), (s2 * 0.82, s2 * 0.30), (s2 * 0.78, s2 * 0.44), (s2 * 0.46, s2 * 0.30)], fill=fill)
    return _patch_to_arrays(im.resize((size, size), Image.Resampling.LANCZOS))


def _make_mic_sprite(size: int, color: tuple[int, int, int]) -> tuple[np.ndarray, np.ndarray]:
    ss = 2
    s2 = size * ss
    im = Image.new("RGBA", (s2, s2), (0, 0, 0, 0))
    d = ImageDraw.Draw(im, "RGBA")
    fill = (color[0], color[1], color[2], 255)
    # Mic head
    d.rounded_rectangle([s2 * 0.34, s2 * 0.12, s2 * 0.66, s2 * 0.56], radius=s2 * 0.16, fill=fill, outline=WHITE, width=3)
    # Grille lines
    for ly in (0.25, 0.34, 0.43):
        d.line([(s2 * 0.40, s2 * ly), (s2 * 0.60, s2 * ly)], fill=(255, 255, 255, 210), width=2)
    # Cradle arc & stand
    d.arc([s2 * 0.24, s2 * 0.26, s2 * 0.76, s2 * 0.68], start=0, end=180, fill=fill, width=5)
    d.line([(s2 * 0.50, s2 * 0.68), (s2 * 0.50, s2 * 0.86)], fill=fill, width=5)
    d.rounded_rectangle([s2 * 0.34, s2 * 0.84, s2 * 0.66, s2 * 0.92], radius=3, fill=fill)
    return _patch_to_arrays(im.resize((size, size), Image.Resampling.LANCZOS))


def _render_card_patch(
    box: tuple[int, int, int, int],
    outline: tuple[int, int, int],
    top_fill: tuple[int, int, int],
    bot_fill: tuple[int, int, int],
    outline_width: int = 3,
    radius: int = 20,
    lip_px: int = 4,
    draw_fn=None,
) -> tuple[int, int, np.ndarray, np.ndarray]:
    x0, y0, x1, y1 = box
    margin = 20
    w = (x1 - x0) + 2 * margin
    h = (y1 - y0) + 2 * margin
    patch = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    _draw_glossy_card(
        patch,
        (margin, margin, margin + (x1 - x0), margin + (y1 - y0)),
        outline=outline,
        top_fill=top_fill,
        bot_fill=bot_fill,
        outline_width=outline_width,
        radius=radius,
        lip_px=lip_px,
    )
    if draw_fn is not None:
        draw_fn(patch, margin, margin, x1 - x0, y1 - y0)
    rgb, alpha = _patch_to_arrays(patch)
    return x0 - margin, y0 - margin, rgb, alpha


def _draw_progress_bar(frame_f32: np.ndarray, progress: float, accent: tuple[int, int, int]) -> None:
    y0, y1 = 708, 716
    x0, x1 = 56, 1224
    frame_f32[y0:y1, x0:x1] = frame_f32[y0:y1, x0:x1] * 0.72 + np.array([255, 255, 255], dtype=np.float32) * 0.28
    fill_w = max(0, min(x1 - x0, int(round((x1 - x0) * max(0.0, min(1.0, progress))))))
    if fill_w > 0:
        frame_f32[y0:y1, x0 : x0 + fill_w] = np.array(accent, dtype=np.float32)


def _rotated_sprite_cache(sprite: Image.Image | None, angles: tuple[float, ...]) -> list[tuple[np.ndarray, np.ndarray]]:
    if sprite is None:
        return []
    out: list[tuple[np.ndarray, np.ndarray]] = []
    for ang in angles:
        if abs(ang) < 0.05:
            out.append(_patch_to_arrays(sprite))
        else:
            rot = sprite.rotate(ang, resample=Image.Resampling.BICUBIC, expand=True)
            out.append(_patch_to_arrays(rot))
    return out


def _render_explain_video_pipe(scene: dict, audio_src: Path, dur: float, out_mp4: Path) -> None:
    theme_name = scene.get("theme", "math")
    _, _, accent, card_top, card_bot = THEME_COLORS.get(theme_name, THEME_COLORS["math"])
    bg_img = _draw_bg_canvas(theme_name)
    probe = ImageDraw.Draw(bg_img, "RGBA")

    font_badge = _load_font(True, 24, family="baloo")
    font_title = _load_font(True, 40, family="baloo")
    font_formula = _load_font(True, 30, family="baloo")
    font_bullet = _load_font(True, 24, family="nunito")

    # Pré-renderizar badge e título no fundo estático
    y_cur = 34
    badge = _strip_emoji((scene.get("badge") or "").strip())
    if badge:
        bb = probe.textbbox((0, 0), badge, font=font_badge)
        bw = max(140, (bb[2] - bb[0]) + 48)
        _draw_glossy_card(
            bg_img,
            (56, y_cur, 56 + bw, y_cur + 48),
            outline=_darken_rgb(accent, 0.78),
            top_fill=_mix_rgb(accent, WHITE, 0.25),
            bot_fill=accent,
            outline_width=3,
            radius=24,
            lip_px=4,
        )
        d = ImageDraw.Draw(bg_img, "RGBA")
        tx = 56 + (bw - (bb[2] - bb[0])) // 2 - bb[0]
        ty = y_cur + (48 - (bb[3] - bb[1])) // 2 - bb[1] - 1
        d.text((tx, ty), badge, font=font_badge, fill=WHITE)
        y_cur += 62

    title = _strip_emoji((scene.get("title") or "").strip())
    if title:
        title_lines = _wrap_text(probe, title, font_title, 1080)
        title_h = max(80, len(title_lines) * 48 + 28)
        _draw_glossy_card(
            bg_img,
            (56, y_cur, 1224, y_cur + title_h),
            outline=accent,
            top_fill=card_top,
            bot_fill=card_bot,
            outline_width=4,
            radius=28,
            lip_px=6,
        )
        d = ImageDraw.Draw(bg_img, "RGBA")
        ty = y_cur + 14
        for line in title_lines:
            d.text((90, ty), line, font=font_title, fill=BROWN_INK)
            ty += 48
        y_cur += title_h + 18

    # Sombras no chão de Mía e Gatuno no fundo estático
    mia_sp, gatuno_sp = _load_character_sprites()
    shadow_layer = Image.new("RGBA", (VIDEO_W, VIDEO_H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow_layer, "RGBA")
    if mia_sp is not None:
        mx = 1055
        sd.ellipse([mx + 25, 684, mx + mia_sp.width - 20, 706], fill=(75, 40, 15, 55))
    if gatuno_sp is not None:
        gx = 928
        sd.ellipse([gx + 15, 686, gx + gatuno_sp.width - 15, 706], fill=(75, 40, 15, 55))
    bg_img.alpha_composite(shadow_layer.filter(ImageFilter.GaussianBlur(radius=6)))
    base_rgb = np.array(bg_img.convert("RGB"), dtype=np.float32)

    # Pré-renderizar patches animados de fórmula e bullets
    card_x0, card_x1 = 56, 895
    anim_cards: list[tuple[int, int, float, np.ndarray, np.ndarray]] = []
    formula = _strip_emoji((scene.get("formula") or "").strip())
    if formula:
        f_lines = _wrap_text(probe, formula, font_formula, 770)
        if len(f_lines) > 1:
            font_formula = _load_font(True, 26, family="baloo")
            f_lines = _wrap_text(probe, formula, font_formula, 770)
        f_h = max(62, len(f_lines) * 36 + 24)
        f_color = _darken_rgb(accent, 0.56)

        def _draw_f(patch: Image.Image, mx0: int, my0: int, _w: int, _h: int, lines=f_lines, fnt=font_formula, col=f_color) -> None:
            dr = ImageDraw.Draw(patch, "RGBA")
            fy = my0 + 12
            for ln in lines:
                dr.text((mx0 + 28, fy), ln, font=fnt, fill=col)
                fy += 36

        px, py, prgb, pa = _render_card_patch(
            (card_x0, y_cur, card_x1, y_cur + f_h),
            outline=accent,
            top_fill=_mix_rgb(accent, WHITE, 0.86),
            bot_fill=_mix_rgb(accent, WHITE, 0.72),
            outline_width=3,
            radius=22,
            lip_px=5,
            draw_fn=_draw_f,
        )
        anim_cards.append((px, py, 0.15, prgb, pa))
        y_cur += f_h + 16

    bullets = scene.get("bullets") or []
    avail_h = max(120, 692 - y_cur)
    max_bullets = min(4, len(bullets))
    compact = max_bullets >= 4 or avail_h < 250
    if compact:
        font_bullet = _load_font(True, 22, family="nunito")
    line_step = 28 if compact else 32
    pad_v = 10 if compact else 14
    gap_y = 10 if compact else 14
    bullet_step_t = min(0.42, max(0.18, (dur - 1.2) / max(1, max_bullets + 1)))

    for idx, bullet in enumerate(bullets[:4]):
        b_text = _strip_emoji(str(bullet))
        b_lines = _wrap_text(probe, b_text, font_bullet, 725)
        b_h = max(50 if compact else 56, len(b_lines) * line_step + pad_v * 2)
        if y_cur + b_h > 698:
            break

        def _draw_b(patch: Image.Image, mx0: int, my0: int, _w: int, bh: int, lines=b_lines, fnt=font_bullet) -> None:
            dr = ImageDraw.Draw(patch, "RGBA")
            dot_cy = my0 + bh // 2
            dr.ellipse([mx0 + 22, dot_cy - 9, mx0 + 40, dot_cy + 9], fill=accent, outline=WHITE, width=2)
            by = my0 + pad_v - 1
            for ln in lines:
                dr.text((mx0 + 54, by), ln, font=fnt, fill=BROWN_INK)
                by += line_step

        px, py, prgb, pa = _render_card_patch(
            (card_x0, y_cur, card_x1, y_cur + b_h),
            outline=_mix_rgb(accent, WHITE, 0.35),
            top_fill=WHITE,
            bot_fill=card_bot,
            outline_width=3,
            radius=20,
            lip_px=4,
            draw_fn=_draw_b,
        )
        anim_cards.append((px, py, 0.35 + idx * bullet_step_t, prgb, pa))
        y_cur += b_h + gap_y

    # 6 estrelinhas / bolhas flutuantes
    star_gold = _make_star_sprite(34, (250, 204, 21))
    star_acc = _make_star_sprite(28, _mix_rgb(accent, WHITE, 0.25))
    bub_1 = _make_bubble_sprite(38, _mix_rgb(accent, WHITE, 0.45))
    bub_2 = _make_bubble_sprite(30, (255, 255, 255))
    floaters = [
        (1170, 260, 10.0, 14.0, 1.3, 0.0, star_gold),
        (930, 315, 8.0, 12.0, 1.6, 1.1, bub_1),
        (1205, 360, 7.0, 11.0, 1.9, 2.2, star_acc),
        (24, 230, 6.0, 12.0, 1.4, 0.7, bub_2),
        (18, 520, 7.0, 10.0, 1.7, 2.9, star_gold),
        (900, 460, 6.0, 10.0, 1.5, 4.0, bub_1),
    ]

    mia_arr = _patch_to_arrays(mia_sp) if mia_sp is not None else None
    gat_arr = _patch_to_arrays(gatuno_sp) if gatuno_sp is not None else None

    cmd = [
        "ffmpeg",
        "-y",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "-s",
        f"{VIDEO_W}x{VIDEO_H}",
        "-r",
        str(VIDEO_FPS),
        "-i",
        "pipe:0",
        "-i",
        str(audio_src),
        "-t",
        f"{dur:.3f}",
        "-filter_complex",
        "[1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[aout]",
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
        str(out_mp4),
    ]
    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    assert proc.stdin is not None
    total_frames = max(1, int(math.ceil(dur * VIDEO_FPS)))
    try:
        for fi in range(total_frames):
            t = fi / VIDEO_FPS
            frame = base_rgb.copy()

            # 6 estrelinhas/bolhas flutuando
            for bx, by, ax, ay, spd, ph, (srgb, sa) in floaters:
                fx = int(round(bx + ax * math.sin(spd * t + ph)))
                fy = int(round(by + ay * math.cos(spd * 0.85 * t + ph)))
                twinkle = 0.65 + 0.35 * math.sin(spd * 1.7 * t + ph)
                _composite_patch(frame, srgb, sa, fx, fy, opacity=twinkle)

            # Entrada animada de fórmula e bullets
            for cx, cy, ent_t, crgb, ca in anim_cards:
                if t < ent_t:
                    continue
                p = min(1.0, (t - ent_t) / 0.36)
                ease = 1.0 - (1.0 - p) ** 3
                dy = int(round(20.0 * (1.0 - ease)))
                _composite_patch(frame, crgb, ca, cx, cy + dy, opacity=ease)

            # Balanço vivo de Mía e Gatuno
            if gat_arr is not None and gatuno_sp is not None:
                gx = 928 + int(round(2.5 * math.cos(1.3 * t)))
                gy = (702 - gatuno_sp.height) + int(round(4.0 * math.sin(2.6 * t + 1.1)))
                _composite_patch(frame, gat_arr[0], gat_arr[1], gx, gy, 1.0)
            if mia_arr is not None and mia_sp is not None:
                mx = 1055 + int(round(3.0 * math.sin(1.1 * t)))
                my = (702 - mia_sp.height) + int(round(5.0 * math.sin(2.2 * t)))
                _composite_patch(frame, mia_arr[0], mia_arr[1], mx, my, 1.0)

            _draw_progress_bar(frame, t / max(0.1, dur), accent)

            fade_mul = min(1.0, t / 0.25, max(0.0, (dur - t) / 0.25))
            if fade_mul < 0.999:
                frame *= fade_mul

            try:
                proc.stdin.write(np.clip(frame, 0, 255).astype(np.uint8).tobytes())
            except (BrokenPipeError, OSError) as exc:
                if isinstance(exc, BrokenPipeError) or getattr(exc, "errno", None) in (22, 32):
                    break
                raise
    finally:
        try:
            proc.stdin.close()
        except Exception:
            pass
    stderr_out = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
    rc = proc.wait()
    if rc != 0:
        raise RuntimeError(f"ffmpeg pipe falhou ({rc}):\n{stderr_out[-1200:]}")


def _render_song_video_pipe(
    scene: dict,
    intro_audio: Path | None,
    intro_tts_dur: float,
    song_audio: Path,
    song_dur: float,
    bpm: float,
    intro_call: str,
    out_mp4: Path,
    song_tempo: float = 0.86,
) -> None:
    theme_name = scene.get("theme", "math")
    _, _, accent, card_top, card_bot = THEME_COLORS.get(theme_name, THEME_COLORS["math"])
    pause_s = 0.35 if intro_audio is not None else 0.0
    intro_phase_dur = intro_tts_dur + pause_s
    total_dur = intro_phase_dur + song_dur

    bg_img = _draw_bg_canvas(theme_name)
    probe = ImageDraw.Draw(bg_img, "RGBA")
    font_badge = _load_font(True, 23, family="baloo")
    font_call = _load_font(True, 22, family="nunito")
    font_title = _load_font(True, 34, family="baloo")
    font_lyric = _load_font(True, 24, family="nunito")

    # Badge Karaoké (com nota musical vetorial, sem tofu)
    badge_txt = "Karaoké"
    bb = probe.textbbox((0, 0), badge_txt, font=font_badge)
    bw = max(165, (bb[2] - bb[0]) + 74)
    _draw_glossy_card(
        bg_img,
        (56, 26, 56 + bw, 72),
        outline=_darken_rgb(accent, 0.78),
        top_fill=_mix_rgb(accent, WHITE, 0.22),
        bot_fill=accent,
        outline_width=3,
        radius=23,
        lip_px=4,
    )
    note_badge_rgb, note_badge_a = _make_note_sprite(26, WHITE, double=True)
    note_badge_im = Image.fromarray(
        np.dstack([note_badge_rgb, np.clip(note_badge_a[:, :, 0] * 255.0, 0, 255)]).astype(np.uint8),
        "RGBA",
    )
    bg_img.alpha_composite(note_badge_im, dest=(72, 36))
    d = ImageDraw.Draw(bg_img, "RGBA")
    d.text((104, 33), badge_txt, font=font_badge, fill=WHITE)

    # Pílula de chamada introdutória ao lado do badge
    clean_call = _strip_emoji(intro_call)
    if clean_call:
        cb = probe.textbbox((0, 0), clean_call, font=font_call)
        cw = min(1224 - (56 + bw + 16), (cb[2] - cb[0]) + 44)
        cx0 = 56 + bw + 16
        _draw_glossy_card(
            bg_img,
            (cx0, 26, cx0 + cw, 72),
            outline=accent,
            top_fill=_mix_rgb(accent, WHITE, 0.88),
            bot_fill=_mix_rgb(accent, WHITE, 0.74),
            outline_width=3,
            radius=23,
            lip_px=4,
        )
        d = ImageDraw.Draw(bg_img, "RGBA")
        d.text((cx0 + 22, 35), clean_call, font=font_call, fill=_darken_rgb(accent, 0.55))

    # Cartão de título musical
    title_txt = _strip_emoji((scene.get("formula") or scene.get("title") or "¡Hora de cantar!").strip())
    _draw_glossy_card(
        bg_img,
        (56, 84, 1224, 152),
        outline=accent,
        top_fill=card_top,
        bot_fill=card_bot,
        outline_width=4,
        radius=26,
        lip_px=5,
    )
    d = ImageDraw.Draw(bg_img, "RGBA")
    d.text((88, 97), title_txt, font=font_title, fill=BROWN_INK)

    # Sombras no chão à direita
    mia_sp, gatuno_sp = _load_character_sprites()
    shadow_layer = Image.new("RGBA", (VIDEO_W, VIDEO_H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shadow_layer, "RGBA")
    if mia_sp is not None:
        sd.ellipse([1080, 684, 1080 + mia_sp.width - 40, 706], fill=(75, 40, 15, 55))
    if gatuno_sp is not None:
        sd.ellipse([940, 686, 940 + gatuno_sp.width - 30, 706], fill=(75, 40, 15, 55))
    bg_img.alpha_composite(shadow_layer.filter(ImageFilter.GaussianBlur(radius=6)))
    base_rgb = np.array(bg_img.convert("RGB"), dtype=np.float32)

    # 4 versos legíveis em 854x480 (zona esquerda x=56..888)
    verses = [_strip_emoji(str(v)) for v in (scene.get("bullets") or []) if _strip_emoji(str(v))][:4]
    if not verses:
        verses = ["¡Sube el volumen y canta con Mía y Gatuno!"]

    vibrant_border = (245, 158, 11) if theme_name != "stars" else (236, 72, 153)
    mic_rgb, mic_a = _make_mic_sprite(34, WHITE)
    mic_im = Image.fromarray(
        np.dstack([mic_rgb, np.clip(mic_a[:, :, 0] * 255.0, 0, 255)]).astype(np.uint8),
        "RGBA",
    )

    verse_patches: list[dict] = []
    vy = 168
    vh = 102
    vgap = 12
    vx0, vx1 = 56, 888
    for idx, verse in enumerate(verses):
        v_lines = _wrap_text(probe, verse, font_lyric, 718)
        if len(v_lines) > 2:
            v_font = _load_font(True, 21, family="nunito")
            v_lines = _wrap_text(probe, verse, v_font, 718)
            v_step = 26
        else:
            v_font = font_lyric
            v_step = 30

        def _draw_idle(patch: Image.Image, mx0: int, my0: int, _w: int, ch: int, lines=v_lines, fnt=v_font, step=v_step, num=idx + 1) -> None:
            dr = ImageDraw.Draw(patch, "RGBA")
            cy = my0 + ch // 2
            dr.ellipse([mx0 + 20, cy - 15, mx0 + 50, cy + 15], fill=_mix_rgb(accent, WHITE, 0.72), outline=accent, width=2)
            dr.text((mx0 + 30, cy - 13), str(num), font=_load_font(True, 18, family="baloo"), fill=_darken_rgb(accent, 0.55))
            block_h = len(lines) * step
            ty = my0 + max(12, (ch - block_h) // 2 - 2)
            for ln in lines:
                dr.text((mx0 + 66, ty), ln, font=fnt, fill=BROWN_INK)
                ty += step

        def _draw_active(patch: Image.Image, mx0: int, my0: int, _w: int, ch: int, lines=v_lines, fnt=v_font, step=v_step) -> None:
            dr = ImageDraw.Draw(patch, "RGBA")
            cy = my0 + ch // 2
            dr.ellipse([mx0 + 16, cy - 22, mx0 + 60, cy + 22], fill=vibrant_border, outline=WHITE, width=3)
            patch.alpha_composite(mic_im, dest=(mx0 + 21, cy - 17))
            block_h = len(lines) * step
            ty = my0 + max(10, (ch - block_h) // 2 - 4)
            for ln in lines:
                dr.text((mx0 + 72, ty), ln, font=fnt, fill=BROWN_INK)
                ty += step

        ix, iy, irgb, ia = _render_card_patch(
            (vx0, vy, vx1, vy + vh),
            outline=_mix_rgb(accent, WHITE, 0.42),
            top_fill=WHITE,
            bot_fill=card_bot,
            outline_width=3,
            radius=20,
            lip_px=4,
            draw_fn=_draw_idle,
        )
        ax, ay, argb, aa = _render_card_patch(
            (vx0, vy, vx1, vy + vh),
            outline=vibrant_border,
            top_fill=(255, 253, 232),
            bot_fill=(254, 240, 185),
            outline_width=5,
            radius=22,
            lip_px=6,
            draw_fn=_draw_active,
        )
        verse_patches.append(
            {
                "y0": vy,
                "vh": vh,
                "idle": (ix, iy, irgb, ia),
                "active": (ax, ay, argb, aa),
            }
        )
        vy += vh + vgap

    # Notas musicais e estrelinhas nas bordas
    note_1 = _make_note_sprite(34, vibrant_border, double=False)
    note_2 = _make_note_sprite(36, accent, double=True)
    star_g = _make_star_sprite(30, (250, 204, 21))
    star_p = _make_star_sprite(26, (236, 72, 153))
    border_floaters = [
        (14, 175, 5.0, 12.0, 1.8, 0.0, note_1),
        (12, 415, 5.0, 12.0, 2.0, 1.7, star_g),
        (1195, 195, 8.0, 14.0, 1.7, 0.5, note_2),
        (925, 225, 9.0, 12.0, 2.1, 2.3, star_p),
        (1215, 330, 7.0, 11.0, 1.9, 3.1, star_g),
        (905, 395, 7.0, 10.0, 2.2, 1.2, note_1),
    ]

    # Cache de sprites inclinados para dança de Mía e Gatuno sem custo por frame
    dance_angles = (-4.5, -3.0, -1.5, 0.0, 1.5, 3.0, 4.5)
    mia_dance = _rotated_sprite_cache(mia_sp, dance_angles)
    gat_dance = _rotated_sprite_cache(gatuno_sp, dance_angles)

    eq_colors = [
        np.array([239, 68, 68], dtype=np.float32),
        np.array([249, 115, 22], dtype=np.float32),
        np.array([245, 158, 11], dtype=np.float32),
        np.array([34, 197, 94], dtype=np.float32),
        np.array([14, 165, 233], dtype=np.float32),
        np.array([99, 102, 241], dtype=np.float32),
        np.array([168, 85, 247], dtype=np.float32),
        np.array([236, 72, 153], dtype=np.float32),
    ]

    fade_out_st = max(0.0, song_dur - 1.0)
    tempo_prefix = f"{_tempo_filter(song_tempo)}," if song_tempo < 0.999 else ""
    song_filter_part = (
        f"{tempo_prefix}"
        f"loudnorm=I=-15:TP=-1.5:LRA=11,"
        f"afade=t=in:st=0:d=0.35,afade=t=out:st={fade_out_st:.3f}:d=1.0,"
        f"aresample=44100,alimiter=limit=0.70:attack=2:release=50:level=disabled,aformat=sample_fmts=fltp:channel_layouts=stereo"
    )

    cmd = [
        "ffmpeg",
        "-y",
        "-f",
        "rawvideo",
        "-pix_fmt",
        "rgb24",
        "-s",
        f"{VIDEO_W}x{VIDEO_H}",
        "-r",
        str(VIDEO_FPS),
        "-i",
        "pipe:0",
    ]
    if intro_audio is not None:
        cmd.extend(["-i", str(intro_audio), "-i", str(song_audio)])
        filter_complex = (
            f"[1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[a_intro];"
            f"anullsrc=r=44100:cl=stereo:d={pause_s:.3f}[a_sil];"
            f"[2:a]{song_filter_part}[a_song];"
            f"[a_intro][a_sil][a_song]concat=n=3:v=0:a=1[aout]"
        )
    else:
        cmd.extend(["-i", str(song_audio)])
        filter_complex = f"[1:a]{song_filter_part}[aout]"

    cmd.extend(
        [
            "-t",
            f"{total_dur:.3f}",
            "-filter_complex",
            filter_complex,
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
            str(out_mp4),
        ]
    )

    proc = subprocess.Popen(cmd, stdin=subprocess.PIPE, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    assert proc.stdin is not None
    total_frames = max(1, int(math.ceil(total_dur * VIDEO_FPS)))
    beat_hz = max(60.0, float(bpm)) / 60.0

    try:
        for fi in range(total_frames):
            t = fi / VIDEO_FPS
            frame = base_rgb.copy()
            in_song = t >= intro_phase_dur
            song_t = max(0.0, t - intro_phase_dur)
            beat_rad = song_t * beat_hz * math.pi if in_song else t * 2.0

            # Notas musicais e estrelinhas nas bordas
            for bx, by, ax, ay, spd, ph, (srgb, sa) in border_floaters:
                fx = int(round(bx + ax * math.sin(spd * t + ph)))
                fy = int(round(by + ay * math.cos(spd * 0.9 * t + ph)))
                twinkle = 0.72 + 0.28 * math.sin(spd * 1.8 * t + ph)
                _composite_patch(frame, srgb, sa, fx, fy, opacity=twinkle)

            # Cartões de karaokê (4 versos)
            if in_song:
                song_prog = min(0.9999, song_t / max(0.1, song_dur))
                active_idx = min(len(verse_patches) - 1, int(song_prog * len(verse_patches)))
                verse_prog = (song_prog * len(verse_patches)) - active_idx
            else:
                active_idx = -1
                verse_prog = 0.0

            for idx, vp in enumerate(verse_patches):
                is_act = idx == active_idx
                px, py, prgb, pa = vp["active"] if is_act else vp["idle"]
                dy = int(round(-3.0 * abs(math.sin(beat_rad)))) if is_act else 0
                _composite_patch(frame, prgb, pa, px, py + dy, opacity=1.0)
                if is_act:
                    bar_y0 = vp["y0"] + vp["vh"] - 8 + dy
                    bar_y1 = vp["y0"] + vp["vh"] - 2 + dy
                    bar_x0, bar_x1 = vx0 + 22, vx1 - 22
                    frame[bar_y0:bar_y1, bar_x0:bar_x1] = (
                        frame[bar_y0:bar_y1, bar_x0:bar_x1] * 0.75 + np.array([255, 255, 255], dtype=np.float32) * 0.25
                    )
                    bw_fill = max(4, int(round((bar_x1 - bar_x0) * verse_prog)))
                    frame[bar_y0:bar_y1, bar_x0 : bar_x0 + bw_fill] = np.array(vibrant_border, dtype=np.float32)

            # Equalizador infantil (8 barrinhas no canto inferior esquerdo)
            eq_base_y = 694
            eq_max_h = 54
            for bi in range(8):
                bx0 = 58 + bi * 32
                bx1 = bx0 + 22
                if in_song:
                    energy = 0.30 + 0.70 * abs(math.sin(beat_rad * (1.0 + 0.15 * (bi % 3)) + bi * 0.75))
                else:
                    energy = 0.16 + 0.10 * math.sin(t * 3.0 + bi * 0.6)
                bh = max(8, int(round(eq_max_h * energy)))
                frame[eq_base_y - bh : eq_base_y, bx0:bx1] = eq_colors[bi]
                frame[eq_base_y - bh : eq_base_y - bh + 4, bx0:bx1] = np.minimum(255.0, eq_colors[bi] + 65.0)

            # Mía + Gatuno dançando no canto direito sem cobrir texto
            tilt_val = math.sin(beat_rad * 0.5)
            ang_idx = max(0, min(len(dance_angles) - 1, int(round((tilt_val + 1.0) * 0.5 * (len(dance_angles) - 1)))))
            if gat_dance and gatuno_sp is not None:
                grgb, ga = gat_dance[ang_idx]
                hop_g = int(round(14.0 * abs(math.sin(beat_rad + 0.4)))) if in_song else int(round(4.0 * math.sin(2.5 * t)))
                sway_g = int(round(7.0 * math.sin(beat_rad * 0.5))) if in_song else 0
                gx = 934 + sway_g - (grgb.shape[1] - gatuno_sp.width) // 2
                gy = (702 - gatuno_sp.height) - hop_g - (grgb.shape[0] - gatuno_sp.height) // 2
                _composite_patch(frame, grgb, ga, gx, gy, 1.0)

            if mia_dance and mia_sp is not None:
                m_ang_idx = len(dance_angles) - 1 - ang_idx
                mrgb, ma = mia_dance[m_ang_idx]
                hop_m = int(round(18.0 * abs(math.sin(beat_rad)))) if in_song else int(round(5.0 * math.sin(2.1 * t)))
                sway_m = int(round(9.0 * math.sin(beat_rad * 0.5))) if in_song else 0
                mx = 1058 + sway_m - (mrgb.shape[1] - mia_sp.width) // 2
                my = (702 - mia_sp.height) - hop_m - (mrgb.shape[0] - mia_sp.height) // 2
                _composite_patch(frame, mrgb, ma, mx, my, 1.0)

            _draw_progress_bar(frame, t / max(0.1, total_dur), accent)

            fade_mul = min(1.0, t / 0.25, max(0.0, (total_dur - t) / 0.25))
            if fade_mul < 0.999:
                frame *= fade_mul

            try:
                proc.stdin.write(np.clip(frame, 0, 255).astype(np.uint8).tobytes())
            except (BrokenPipeError, OSError) as exc:
                if isinstance(exc, BrokenPipeError) or getattr(exc, "errno", None) in (22, 32):
                    break
                raise
    finally:
        try:
            proc.stdin.close()
        except Exception:
            pass
    stderr_out = proc.stderr.read().decode("utf-8", errors="replace") if proc.stderr else ""
    rc = proc.wait()
    if rc != 0:
        raise RuntimeError(f"ffmpeg song pipe falhou ({rc}):\n{stderr_out[-1200:]}")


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


def build_pack(tema: dict, out_dir: Path | None = None, preview_song: bool = False) -> tuple[Path, Path]:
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
    cancao_mp3 = musica_dir / "cancao_cena.mp3"
    cancao_wav = musica_dir / "cancao_cena.wav"
    song_bpm = int(roteiro.get("song_bpm") or 104)
    song_tempo = max(0.75, min(1.0, float(roteiro.get("song_tempo", 0.86))))
    effective_bpm = round(song_bpm * song_tempo, 2)
    song_intro_call = str(roteiro.get("song_intro_call") or "").strip()

    if cancao_mp3.exists():
        cancao_file: Path | None = cancao_mp3
        song_source = "real_mp3"
    elif cancao_wav.exists():
        cancao_file = cancao_wav
        song_source = "real_wav"
    elif preview_song:
        cancao_file = tmp_dir / "preview_song.wav"
        _synth_preview_song_wav(cancao_file, duration_s=22.0, bpm=song_bpm)
        song_source = "preview_synth"
    else:
        cancao_file = None
        song_source = "none"

    raw_lyrics = roteiro.get("song_lyrics")
    if isinstance(raw_lyrics, list):
        lyric_lines = [str(line).strip() for line in raw_lyrics if str(line).strip()]
    elif isinstance(raw_lyrics, str):
        lyric_lines = [line.strip() for line in raw_lyrics.splitlines() if line.strip()]
    else:
        lyric_lines = []

    if cancao_file is not None:
        song_scene = {
            "id": "cancao",
            "kind": "song",
            "theme": (scenes[0].get("theme") if scenes else None) or "math",
            "badge": "Karaoké",
            "title": "¡Hora de cantar!",
            "formula": roteiro.get("titulo") or "¡Canta con Mía y Gatuno!",
            "bullets": lyric_lines[:4] if lyric_lines else ["¡Sube el volumen y canta!"],
            "_is_song": True,
        }
        insert_idx = next(
            (i for i, s in enumerate(scenes) if s.get("kind") == "outro"),
            max(0, len(scenes) - 1),
        )
        scenes.insert(insert_idx, song_scene)

    segments: list[Path] = []
    song_interval: list[float] | None = None
    explain_intervals: list[dict[str, object]] = []
    t_cursor = 0.0

    for sc in scenes:
        sc_id = sc["id"]
        is_song = bool(sc.get("_is_song")) and cancao_file is not None
        seg_mp4 = tmp_dir / f"{sc_id}_seg.mp4"
        clip_src = clips_dir / f"{sc_id}.mp4"

        if is_song:
            assert cancao_file is not None
            orig_dur = ffprobe_duration(cancao_file)
            song_dur = orig_dur / song_tempo
            intro_audio: Path | None = None
            intro_tts_dur = 0.0
            if song_intro_call:
                intro_audio = audio_dir / "cancao_intro.mp3"
                intro_hash = audio_dir / "cancao_intro.sha256"
                intro_tts_dur = _fetch_tts(song_intro_call, intro_audio, intro_hash)

            if clip_src.exists():
                pause_s = 0.35 if intro_audio is not None else 0.0
                total_song_dur = intro_tts_dur + pause_s + song_dur
                fade_out_st = max(0.0, song_dur - 1.0)
                tempo_prefix = f"{_tempo_filter(song_tempo)}," if song_tempo < 0.999 else ""
                song_filter = (
                    f"{tempo_prefix}"
                    f"loudnorm=I=-15:TP=-1.5:LRA=11,"
                    f"afade=t=in:st=0:d=0.35,afade=t=out:st={fade_out_st:.3f}:d=1.0,"
                    f"aresample=44100,alimiter=limit=0.70:attack=2:release=50:level=disabled,aformat=sample_fmts=fltp:channel_layouts=stereo"
                )
                if intro_audio is not None:
                    cmd = [
                        "ffmpeg",
                        "-y",
                        "-stream_loop",
                        "-1",
                        "-i",
                        str(clip_src),
                        "-i",
                        str(intro_audio),
                        "-i",
                        str(cancao_file),
                        "-t",
                        f"{total_song_dur:.3f}",
                        "-filter_complex",
                        (
                            f"[0:v]scale=1280:720:force_original_aspect_ratio=decrease,"
                            f"pad=1280:720:(ow-iw)/2:(oh-ih)/2,fps=24[vout];"
                            f"[1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[a_intro];"
                            f"anullsrc=r=44100:cl=stereo:d=0.35[a_sil];"
                            f"[2:a]{song_filter}[a_song];"
                            f"[a_intro][a_sil][a_song]concat=n=3:v=0:a=1[aout]"
                        ),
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
                else:
                    cmd = [
                        "ffmpeg",
                        "-y",
                        "-stream_loop",
                        "-1",
                        "-i",
                        str(clip_src),
                        "-i",
                        str(cancao_file),
                        "-t",
                        f"{total_song_dur:.3f}",
                        "-filter_complex",
                        (
                            f"[0:v]scale=1280:720:force_original_aspect_ratio=decrease,"
                            f"pad=1280:720:(ow-iw)/2:(oh-ih)/2,fps=24[vout];"
                            f"[1:a]{song_filter}[aout]"
                        ),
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
                run_cmd(cmd)
            else:
                _render_song_video_pipe(
                    sc,
                    intro_audio=intro_audio,
                    intro_tts_dur=intro_tts_dur,
                    song_audio=cancao_file,
                    song_dur=song_dur,
                    bpm=effective_bpm,
                    intro_call=song_intro_call,
                    out_mp4=seg_mp4,
                    song_tempo=song_tempo,
                )
        else:
            audio_src = audio_dir / f"{sc_id}.mp3"
            hash_file = audio_dir / f"{sc_id}.sha256"
            dur = _fetch_tts(sc.get("narration", ""), audio_src, hash_file)
            seg_dur = dur + 0.35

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
                        f"{seg_dur:.3f}",
                        "-filter_complex",
                        (
                            "[0:v]scale=1280:720:force_original_aspect_ratio=decrease,"
                            "pad=1280:720:(ow-iw)/2:(oh-ih)/2,fps=24[vout];"
                            "[1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo[aout]"
                        ),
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
                _render_explain_video_pipe(sc, audio_src=audio_src, dur=seg_dur, out_mp4=seg_mp4)

        real_seg_dur = ffprobe_duration(seg_mp4)
        seg_start = round(t_cursor, 3)
        seg_end = round(t_cursor + real_seg_dur, 3)
        if is_song:
            song_interval = [seg_start, seg_end]
        else:
            explain_intervals.append(
                {
                    "id": sc_id,
                    "kind": sc.get("kind", "explain"),
                    "start": seg_start,
                    "end": seg_end,
                }
            )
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
    if user_music is not None:
        bg_music = user_music
        bg_vol = 0.14
    else:
        bg_music = tmp_dir / "trilha_auto.wav"
        _synth_soft_bg_wav(bg_music, duration_s=40.0, bpm=min(104, max(92, song_bpm)))
        # ~ -22 dB abaixo da voz (RMS voz ~ -16 dBFS, trilha_auto ~ -18.4 dBFS -> 0.08 ~ -22 dB relativo)
        bg_vol = 0.08

    mixed_mp4 = tmp_dir / f"{tid}_mixed.mp4"
    if song_interval is not None:
        s_st, s_en = song_interval
        bg_filter = f"[1:a]volume='if(between(t,{s_st:.3f},{s_en:.3f}),0,{bg_vol:.3f})':eval=frame[bg]"
    else:
        bg_filter = f"[1:a]volume={bg_vol:.3f}[bg]"
    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(master_mp4),
            "-stream_loop",
            "-1",
            "-i",
            str(bg_music),
            "-filter_complex",
            f"{bg_filter};[0:a][bg]amix=inputs=2:duration=first:dropout_transition=2:normalize=0,alimiter=limit=0.70:attack=2:release=50:level=disabled[aout]",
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

    out_ogv, out_mp4 = encode_mobile(master_mp4, tid, final_out_dir)
    total_duration_s = round(ffprobe_duration(out_mp4), 3)
    build_meta = {
        "topic_id": tid,
        "song_source": song_source,
        "song_interval": song_interval,
        "explain_intervals": explain_intervals,
        "total_duration_s": total_duration_s,
        "sha256_mp4": _sha256_file(out_mp4),
        "sha256_ogv": _sha256_file(out_ogv),
        "song_bpm": roteiro.get("song_bpm"),
        "song_tempo": song_tempo,
        "effective_bpm": effective_bpm,
        "song_lyrics": lyric_lines,
    }
    meta_path = final_out_dir / "build_meta.json"
    meta_path.write_text(json.dumps(build_meta, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"[OK] Meta salvo: {meta_path.relative_to(REPO_ROOT)} (song_source={song_source}, dur={total_duration_s}s)")
    return out_ogv, out_mp4


def main() -> None:
    parser = argparse.ArgumentParser(description="Fábrica de vídeos do Explorar")
    parser.add_argument("--list", action="store_true", help="Lista os 6 temas e status dos packs")
    parser.add_argument("--init-all", action="store_true", help="Inicializa packs dos 6 temas")
    parser.add_argument("--init", metavar="TOPIC_ID", help="Inicializa pack de um tema")
    parser.add_argument("--force", action="store_true", help="Permite sobrescrever roteiro.json/PROMPTS-GOOGLE-FLOW.md")
    parser.add_argument("--import-downloads", action="store_true", help="Importa cancao_cena.* de ~/Downloads para os packs")
    parser.add_argument("--encode-mobile", metavar="SRC_MP4", help="Codifica MP4 fonte no perfil mobile (.ogv + .mp4)")
    parser.add_argument("--publish", metavar="TOPIC_ID", help="Publica .ogv e .mp4 no GCS")
    parser.add_argument("--skip-qa", action="store_true", help="Pula verificação do gate QA antes de publicar")
    parser.add_argument("--build", metavar="TOPIC_ID", help="Monta vídeo a partir de tools/video-packs/<id>/")
    parser.add_argument("--build-all", action="store_true", help="Monta vídeos de todos os temas")
    parser.add_argument("--preview-song", action="store_true", help="Sintetiza WAV instrumental de 22s se faltar cancao_cena.*")
    parser.add_argument("--id", dest="topic_id", help="ID do tema (usado com --encode-mobile)")
    parser.add_argument("--out-dir", help="Diretório de saída dos arquivos .ogv e .mp4")
    args = parser.parse_args()

    temas = load_temas()

    if args.list:
        cmd_list(temas)
        return

    if args.import_downloads:
        cmd_import_downloads()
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
        publish_gcs(args.publish, out_dir, skip_qa=args.skip_qa)
        return

    if args.build_all:
        for tema in temas:
            build_pack(tema, preview_song=args.preview_song)
        return

    if args.build:
        tema = find_tema(temas, args.build)
        out_dir = Path(args.out_dir) if args.out_dir else (PACKS_DIR / args.build / "out")
        build_pack(tema, out_dir=out_dir, preview_song=args.preview_song)
        return

    parser.print_help()
    sys.exit(1)


if __name__ == "__main__":
    main()
