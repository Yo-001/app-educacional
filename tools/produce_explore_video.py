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

import requests
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
TEMAS_PATH = REPO_ROOT / "content" / "proximos-temas.json"
PACKS_DIR = Path(__file__).resolve().parent / "video-packs"
PILOTO_ROTEIRO_PATH = REPO_ROOT / "piloto-video-mat" / "roteiro.json"

GCS_VIDEOS_PREFIX = "gs://estudo-tts-cache-514315/videos/"
TTS_BASE = "https://estudo-exames-gpk7iv2l7a-ew.a.run.app/tts"
OGV_MAX_BYTES = 20_000_000

FONT_BOLD_CANDIDATES = (
    Path(r"C:\Windows\Fonts\segoeuib.ttf"),
    Path(r"C:\Windows\Fonts\arialbd.ttf"),
)
FONT_REG_CANDIDATES = (
    Path(r"C:\Windows\Fonts\segoeui.ttf"),
    Path(r"C:\Windows\Fonts\arial.ttf"),
)

THEME_COLORS: dict[str, tuple[tuple[int, int, int], tuple[int, int, int], tuple[int, int, int]]] = {
    "earth": ((20, 48, 74), (28, 78, 108), (56, 189, 248)),
    "words": ((46, 30, 74), (76, 48, 118), (244, 114, 182)),
    "stars": ((20, 28, 66), (38, 52, 114), (250, 204, 21)),
    "math": ((28, 42, 78), (44, 68, 122), (251, 146, 60)),
    "animals": ((20, 56, 44), (32, 90, 68), (74, 222, 128)),
}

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


def _load_font(bold: bool, size: int) -> ImageFont.FreeTypeFont | ImageFont.ImageFont:
    candidates = FONT_BOLD_CANDIDATES if bold else FONT_REG_CANDIDATES
    for path in candidates:
        if path.exists():
            return ImageFont.truetype(str(path), size)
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


def _render_pil_slide(scene: dict, out_png: Path) -> None:
    theme_name = scene.get("theme", "math")
    bg_top, bg_bot, accent = THEME_COLORS.get(theme_name, THEME_COLORS["math"])
    img = Image.new("RGB", (1280, 720), bg_top)
    draw = ImageDraw.Draw(img)

    for y in range(720):
        t = y / 719.0
        r = int(bg_top[0] + (bg_bot[0] - bg_top[0]) * t)
        g = int(bg_top[1] + (bg_bot[1] - bg_top[1]) * t)
        b = int(bg_top[2] + (bg_bot[2] - bg_top[2]) * t)
        draw.line([(0, y), (1280, y)], fill=(r, g, b))

    draw.rounded_rectangle([64, 56, 1216, 664], radius=28, fill=(15, 23, 42), outline=accent, width=3)

    font_badge = _load_font(True, 26)
    font_title = _load_font(True, 50)
    font_formula = _load_font(True, 34)
    font_bullet = _load_font(False, 32)

    badge = (scene.get("badge") or "").strip()
    if badge:
        bw = draw.textbbox((0, 0), badge, font=font_badge)[2] + 44
        draw.rounded_rectangle([104, 94, 104 + bw, 144], radius=20, fill=accent)
        draw.text((126, 104), badge, font=font_badge, fill=(15, 23, 42))

    y_cur = 174
    for line in _wrap_text(draw, scene.get("title", ""), font_title, 1060):
        draw.text((104, y_cur), line, font=font_title, fill=(248, 250, 252))
        y_cur += 62

    formula = (scene.get("formula") or "").strip()
    if formula:
        y_cur += 12
        draw.rounded_rectangle([104, y_cur, 1176, y_cur + 68], radius=16, fill=(30, 41, 59), outline=accent, width=2)
        draw.text((130, y_cur + 14), formula, font=font_formula, fill=accent)
        y_cur += 92

    bullets = scene.get("bullets") or []
    for bullet in bullets[:4]:
        y_cur += 14
        draw.ellipse([110, y_cur + 14, 126, y_cur + 30], fill=accent)
        for line in _wrap_text(draw, str(bullet), font_bullet, 1010):
            draw.text((146, y_cur), line, font=font_bullet, fill=(226, 232, 240))
            y_cur += 44

    img.save(out_png)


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

    segments: list[Path] = []
    for sc in roteiro.get("scenes", []):
        sc_id = sc["id"]
        audio_mp3 = audio_dir / f"{sc_id}.mp3"
        hash_file = audio_dir / f"{sc_id}.sha256"
        dur = _fetch_tts(sc.get("narration", ""), audio_mp3, hash_file)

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
                    str(audio_mp3),
                    "-t",
                    f"{dur + 0.35:.3f}",
                    "-vf",
                    "scale=1280:720:force_original_aspect_ratio=decrease,pad=1280:720:(ow-iw)/2:(oh-ih)/2,fps=24",
                    "-map",
                    "0:v:0",
                    "-map",
                    "1:a:0",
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
                    str(audio_mp3),
                    "-t",
                    f"{dur + 0.35:.3f}",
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
                "[1:a]volume=0.14[bg];[0:a][bg]amix=inputs=2:duration=first:dropout_transition=2[aout]",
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
