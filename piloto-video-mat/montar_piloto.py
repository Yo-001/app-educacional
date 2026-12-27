"""Montador do piloto de vídeo educativo de Matemática (Modo Flow / Modo Prévia)."""

from __future__ import annotations

import argparse
import json
import shutil
import subprocess
import time
from pathlib import Path
from urllib.parse import quote

import requests
from PIL import Image, ImageDraw, ImageFilter, ImageFont

TTS_BASE = "https://estudo-exames-gpk7iv2l7a-ew.a.run.app"
WIDTH = 1280
HEIGHT = 720
FPS = 24
FONT_BOLD = Path(r"C:\Windows\Fonts\segoeuib.ttf")
FONT_REG = Path(r"C:\Windows\Fonts\segoeui.ttf")

BASE_DIR = Path(__file__).resolve().parent
REPO_ROOT = BASE_DIR.parent

AUDIO_DIR = BASE_DIR / "audio"
CLIPS_DIR = BASE_DIR / "clips"
MUSICA_DIR = BASE_DIR / "musica"
TMP_DIR = BASE_DIR / "tmp"
OUT_DIR = BASE_DIR / "out"
ING_DIR = BASE_DIR / "ingredientes"

MIA_SRC = REPO_ROOT / "godot-app" / "assets" / "mia" / "mia.webp"
GATUNO_SRC = REPO_ROOT / "godot-app" / "assets" / "cat" / "gatuno.png"
BG_SRC = REPO_ROOT / "godot-app" / "assets" / "bg" / "castle_room.jpg"


def ensure_dirs() -> None:
    for d in (AUDIO_DIR, CLIPS_DIR, MUSICA_DIR, TMP_DIR, OUT_DIR, ING_DIR):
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
    path = FONT_BOLD if bold else FONT_REG
    return ImageFont.truetype(str(path), size)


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
    if not MIA_SRC.exists():
        raise FileNotFoundError(f"Asset ausente: {MIA_SRC}")
    if not GATUNO_SRC.exists():
        raise FileNotFoundError(f"Asset ausente: {GATUNO_SRC}")

    with Image.open(MIA_SRC) as im:
        im.convert("RGBA").save(mia_out, "PNG")
    shutil.copy2(GATUNO_SRC, gatuno_out)
    return mia_out, gatuno_out


def warm_tts() -> None:
    try:
        requests.get(f"{TTS_BASE}/tts/warm", timeout=15)
    except requests.RequestException:
        pass


def fetch_tts_audio(scene: dict, regen: bool) -> tuple[Path, float]:
    scene_id = scene["id"]
    narration = scene["narration"]
    audio_path = AUDIO_DIR / f"{scene_id}.mp3"

    need_download = regen or not audio_path.exists()
    if not need_download:
        try:
            if audio_path.stat().st_size <= 5000 or ffprobe_duration(audio_path) <= 2.0:
                need_download = True
        except Exception:
            need_download = True

    if need_download:
        url = f"{TTS_BASE}/tts?text={quote(narration)}"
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

    dur = ffprobe_duration(audio_path)
    if audio_path.stat().st_size <= 5000 or dur <= 2.0:
        raise RuntimeError(f"Áudio inválido para {scene_id}: size={audio_path.stat().st_size}, dur={dur:.2f}s")
    return audio_path, dur


def draw_subtitle_box(
    img: Image.Image, narration: str, max_box_width: int = 1140, bottom_margin: int = 24
) -> None:
    draw = ImageDraw.Draw(img, "RGBA")
    font = load_font(bold=False, size=24)
    pad_x = 26
    pad_y = 14
    lines = wrap_text(draw, narration, font, max_box_width - 2 * pad_x)
    line_h = 32
    box_h = len(lines) * line_h + 2 * pad_y
    box_w = max_box_width
    x0 = (WIDTH - box_w) // 2
    y0 = HEIGHT - bottom_margin - box_h
    draw.rounded_rectangle(
        [x0, y0, x0 + box_w, y0 + box_h],
        radius=18,
        fill=(10, 16, 30, 205),
        outline=(148, 163, 184, 90),
        width=2,
    )
    y = y0 + pad_y
    for line in lines:
        bbox = draw.textbbox((0, 0), line, font=font)
        tw = bbox[2] - bbox[0]
        tx = (WIDTH - tw) // 2
        draw.text((tx, y), line, font=font, fill=(248, 250, 252, 255))
        y += line_h


def create_flow_overlay(scene: dict, out_png: Path) -> Path:
    img = Image.new("RGBA", (WIDTH, HEIGHT), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img, "RGBA")

    f_badge = load_font(bold=True, size=22)
    f_formula = load_font(bold=True, size=28)

    badge_txt = scene["badge"]
    b_box = draw.textbbox((0, 0), badge_txt, font=f_badge)
    bw = (b_box[2] - b_box[0]) + 36
    bh = (b_box[3] - b_box[1]) + 20
    draw.rounded_rectangle(
        [32, 26, 32 + bw, 26 + bh],
        radius=16,
        fill=(15, 23, 42, 210),
        outline=(56, 189, 248, 220),
        width=2,
    )
    draw.text((50, 34), badge_txt, font=f_badge, fill=(125, 211, 252, 255))

    formula_txt = scene["formula"]
    f_box = draw.textbbox((0, 0), formula_txt, font=f_formula)
    fw = (f_box[2] - f_box[0]) + 40
    fh = (f_box[3] - f_box[1]) + 22
    fx0 = WIDTH - 32 - fw
    draw.rounded_rectangle(
        [fx0, 24, fx0 + fw, 24 + fh],
        radius=16,
        fill=(15, 23, 42, 215),
        outline=(251, 191, 36, 230),
        width=2,
    )
    draw.text((fx0 + 20, 33), formula_txt, font=f_formula, fill=(253, 224, 71, 255))

    draw_subtitle_box(img, scene["narration"])
    img.save(out_png, "PNG")
    return out_png


def paste_fit(canvas: Image.Image, asset_path: Path, box: tuple[int, int, int, int]) -> None:
    bx, by, bw, bh = box
    with Image.open(asset_path) as raw:
        im = raw.convert("RGBA")
        scale = min(bw / im.width, bh / im.height)
        nw = max(1, int(im.width * scale))
        nh = max(1, int(im.height * scale))
        im = im.resize((nw, nh), Image.Resampling.LANCZOS)
        px = bx + (bw - nw) // 2
        py = by + (bh - nh)
        canvas.alpha_composite(im, (px, py))


def create_preview_slide(
    scene: dict, mia_png: Path, gatuno_png: Path, out_png: Path
) -> Path:
    with Image.open(BG_SRC) as bg_raw:
        bg = bg_raw.convert("RGB")
        scale = max(WIDTH / bg.width, HEIGHT / bg.height)
        nw = int(bg.width * scale)
        nh = int(bg.height * scale)
        bg = bg.resize((nw, nh), Image.Resampling.LANCZOS)
        left = (nw - WIDTH) // 2
        top = (nh - HEIGHT) // 2
        bg = bg.crop((left, top, left + WIDTH, top + HEIGHT))
        bg = bg.filter(ImageFilter.GaussianBlur(radius=6))

    canvas = bg.convert("RGBA")
    shade = Image.new("RGBA", (WIDTH, HEIGHT), (10, 16, 32, 150))
    canvas = Image.alpha_composite(canvas, shade)

    paste_fit(canvas, mia_png, (30, 145, 300, 405))
    paste_fit(canvas, gatuno_png, (240, 310, 190, 240))

    draw = ImageDraw.Draw(canvas, "RGBA")

    # Tag discreta do modo prévia no topo esquerdo
    f_tag = load_font(bold=False, size=16)
    tag_txt = "Modo previa (esperando clip Google Flow)"
    t_box = draw.textbbox((0, 0), tag_txt, font=f_tag)
    draw.rounded_rectangle(
        [28, 22, 28 + (t_box[2] - t_box[0]) + 24, 54],
        radius=12,
        fill=(15, 23, 42, 195),
        outline=(148, 163, 184, 120),
        width=1,
    )
    draw.text((40, 28), tag_txt, font=f_tag, fill=(203, 213, 225, 255))

    # Lousa à direita
    bx0, by0, bx1, by1 = 445, 62, 1235, 545
    draw.rounded_rectangle(
        [bx0, by0, bx1, by1],
        radius=26,
        fill=(17, 44, 38, 235),
        outline=(180, 130, 70, 240),
        width=5,
    )

    f_badge = load_font(bold=True, size=20)
    f_title = load_font(bold=True, size=36)
    f_formula = load_font(bold=True, size=34)
    f_bullet = load_font(bold=False, size=25)

    badge_txt = scene["badge"]
    bb = draw.textbbox((0, 0), badge_txt, font=f_badge)
    draw.rounded_rectangle(
        [bx0 + 30, by0 + 26, bx0 + 30 + (bb[2] - bb[0]) + 28, by0 + 62],
        radius=14,
        fill=(56, 189, 248, 45),
        outline=(56, 189, 248, 200),
        width=2,
    )
    draw.text((bx0 + 44, by0 + 32), badge_txt, font=f_badge, fill=(125, 211, 252, 255))

    draw.text((bx0 + 30, by0 + 78), scene["title"], font=f_title, fill=(248, 250, 252, 255))

    # Caixa de fórmula
    draw.rounded_rectangle(
        [bx0 + 30, by0 + 138, bx1 - 30, by0 + 210],
        radius=16,
        fill=(15, 23, 42, 175),
        outline=(251, 191, 36, 220),
        width=2,
    )
    draw.text((bx0 + 50, by0 + 152), scene["formula"], font=f_formula, fill=(253, 224, 71, 255))

    y_cur = by0 + 240
    for item in scene["bullets"]:
        lines = wrap_text(draw, f"- {item}", f_bullet, (bx1 - bx0) - 70)
        for line in lines:
            draw.text((bx0 + 36, y_cur), line, font=f_bullet, fill=(226, 232, 240, 255))
            y_cur += 36
        y_cur += 8

    draw_subtitle_box(canvas, scene["narration"])
    canvas.convert("RGB").save(out_png, "PNG")
    return out_png


def render_flow_scene(
    clip_path: Path, overlay_png: Path, audio_path: Path, scene_dur: float, out_mp4: Path
) -> None:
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


def render_preview_scene(
    slide_png: Path, audio_path: Path, scene_dur: float, out_mp4: Path
) -> None:
    fade_out_st = max(0.0, scene_dur - 0.25)
    vf = (
        f"[0:v]fade=t=in:st=0:d=0.25,fade=t=out:st={fade_out_st:.3f}:d=0.25,format=yuv420p[vout];"
        f"[1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo,"
        f"apad=pad_dur=0.5,atrim=0:{scene_dur:.3f},asetpts=PTS-STARTPTS[aout]"
    )
    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-loop",
            "1",
            "-framerate",
            str(FPS),
            "-t",
            f"{scene_dur:.3f}",
            "-i",
            str(slide_png),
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


def find_music_file() -> Path | None:
    exts = {".mp3", ".wav", ".m4a", ".ogg"}
    candidates = sorted(
        p for p in MUSICA_DIR.iterdir() if p.is_file() and p.suffix.lower() in exts
    )
    return candidates[0] if candidates else None


def mix_background_music(video_in: Path, music_path: Path, video_out: Path) -> None:
    total_dur = ffprobe_duration(video_in)
    fade_st = max(0.0, total_dur - 1.2)
    fc = (
        f"[1:a]aresample=44100,aformat=sample_fmts=fltp:channel_layouts=stereo,"
        f"volume=0.12,atrim=0:{total_dur:.3f},afade=t=out:st={fade_st:.3f}:d=1.2[mus];"
        f"[0:a][mus]amix=inputs=2:duration=first:dropout_transition=2:normalize=0[aout]"
    )
    run_cmd(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(video_in),
            "-stream_loop",
            "-1",
            "-i",
            str(music_path),
            "-filter_complex",
            fc,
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


def run_self_test(roteiro: dict) -> None:
    ensure_dirs()
    st_dir = TMP_DIR / "selftest"
    if st_dir.exists():
        shutil.rmtree(st_dir)
    st_dir.mkdir(parents=True, exist_ok=True)

    try:
        clip_syn = st_dir / "clip_4s.mp4"
        music_syn = st_dir / "music_3s.wav"
        overlay_png = st_dir / "overlay.png"
        flow_mp4 = st_dir / "scene_flow.mp4"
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
        run_cmd(
            [
                "ffmpeg",
                "-y",
                "-f",
                "lavfi",
                "-i",
                "sine=frequency=440:duration=3",
                str(music_syn),
            ]
        )

        cena1 = roteiro["scenes"][0]
        audio_c1 = AUDIO_DIR / "cena1.mp3"
        if audio_c1.exists() and audio_c1.stat().st_size > 5000:
            audio_test = audio_c1
        else:
            audio_test = st_dir / "speech_5s.wav"
            run_cmd(
                [
                    "ffmpeg",
                    "-y",
                    "-f",
                    "lavfi",
                    "-i",
                    "sine=frequency=330:duration=5",
                    str(audio_test),
                ]
            )

        audio_dur = ffprobe_duration(audio_test)
        scene_dur = audio_dur + 0.5
        create_flow_overlay(cena1, overlay_png)
        render_flow_scene(clip_syn, overlay_png, audio_test, scene_dur, flow_mp4)
        mix_background_music(flow_mp4, music_syn, mixed_mp4)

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
            f"[SELF-TEST OK] Flow + Mixagem validados: {WIDTH}x{HEIGHT}, "
            f"dur={dur:.2f}s, streams=video+audio"
        )
    finally:
        shutil.rmtree(st_dir, ignore_errors=True)


def build_pilot(roteiro: dict, regen_audio: bool) -> None:
    ensure_dirs()
    mia_png, gatuno_png = prepare_ingredients()
    warm_tts()

    scenes_meta: list[dict] = []
    modes_used: set[str] = set()
    concat_lines: list[str] = []

    for scene in roteiro["scenes"]:
        sid = scene["id"]
        audio_path, audio_dur = fetch_tts_audio(scene, regen=regen_audio)
        scene_dur = audio_dur + 0.5
        scene_mp4 = TMP_DIR / f"{sid}.mp4"
        clip_path = CLIPS_DIR / f"{sid}.mp4"

        if clip_path.exists():
            mode = "flow"
            overlay_png = TMP_DIR / f"{sid}_overlay.png"
            create_flow_overlay(scene, overlay_png)
            render_flow_scene(clip_path, overlay_png, audio_path, scene_dur, scene_mp4)
        else:
            mode = "previa"
            slide_png = TMP_DIR / f"{sid}_slide.png"
            create_preview_slide(scene, mia_png, gatuno_png, slide_png)
            render_preview_scene(slide_png, audio_path, scene_dur, scene_mp4)

        modes_used.add(mode)
        concat_lines.append(f"file '{scene_mp4.name}'")
        scenes_meta.append(
            {
                "id": sid,
                "mode": mode,
                "audio_duration_s": round(audio_dur, 3),
                "scene_duration_s": round(scene_dur, 3),
            }
        )

    concat_txt = TMP_DIR / "concat.txt"
    concat_txt.write_text("\n".join(concat_lines) + "\n", encoding="utf-8")

    joined_mp4 = TMP_DIR / "joined.mp4"
    run_cmd(
        ["ffmpeg", "-y", "-f", "concat", "-safe", "0", "-i", concat_txt.name, "-c", "copy", joined_mp4.name],
        cwd=TMP_DIR,
    )

    music_file = find_music_file()
    has_music = music_file is not None
    if music_file is not None:
        final_src = TMP_DIR / "mixed.mp4"
        mix_background_music(joined_mp4, music_file, final_src)
    else:
        final_src = joined_mp4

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
        "has_music": has_music,
        "total_duration_s": round(total_dur, 3),
        "mp4_bytes": out_mp4.stat().st_size,
        "ogv_bytes": out_ogv.stat().st_size,
        "scenes": scenes_meta,
    }
    manifest_path = OUT_DIR / "manifest.json"
    manifest_path.write_text(json.dumps(manifest, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")

    print(
        f"[OK] Piloto gerado ({overall_mode}, has_music={has_music}): "
        f"{total_dur:.2f}s | mp4={manifest['mp4_bytes']}B | ogv={manifest['ogv_bytes']}B"
    )


def main() -> None:
    parser = argparse.ArgumentParser(description="Montador do piloto de Matemática")
    parser.add_argument("--regen-audio", action="store_true", help="Regerar áudios TTS")
    parser.add_argument("--self-test", action="store_true", help="Testar Modo Flow + música sintética")
    args = parser.parse_args()

    roteiro = json.loads((BASE_DIR / "roteiro.json").read_text(encoding="utf-8"))
    if args.self_test:
        run_self_test(roteiro)
    else:
        build_pilot(roteiro, regen_audio=args.regen_audio)


if __name__ == "__main__":
    main()
