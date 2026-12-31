#!/usr/bin/env python3
"""3-pass QA review gate for Explorar educational videos (.mp4 + .ogv)."""

from __future__ import annotations

import argparse
from datetime import datetime, timezone
import hashlib
import io
import json
from pathlib import Path
import re
import subprocess
import sys
from typing import Any

import numpy as np
from PIL import Image, ImageDraw, ImageFont

REPO_ROOT = Path(__file__).resolve().parent.parent
PACKS_DIR = REPO_ROOT / "tools" / "video-packs"

OGV_MAX_BYTES = 20 * 1024 * 1024
MIN_DURATION_SEC = 55.0

LUFS_MIN = -19.0
LUFS_MAX = -11.5
TRUE_PEAK_MAX = -0.3
SPEECH_MUSIC_DIFF_MAX = 4.5

SILENCE_NOISE_DB = -42.0
SILENCE_MAX_SEC = 2.6

EXPLAIN_MAE_MIN = 0.4
SONG_MAE_MIN = 1.2
LYRIC_AREA_MAE_MIN = 1.0

LUMA_MEAN_MIN = 12.0
LUMA_MEAN_MAX = 245.0
LUMA_STD_MIN = 15.0


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as fh:
        for chunk in iter(lambda: fh.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def _run_cmd(cmd: list[str]) -> subprocess.CompletedProcess[bytes]:
    return subprocess.run(cmd, capture_output=True, check=False)


def ffprobe_info(path: Path) -> dict[str, Any]:
    proc = _run_cmd(
        [
            "ffprobe",
            "-v",
            "error",
            "-show_entries",
            "format=duration,size",
            "-show_streams",
            "-of",
            "json",
            str(path),
        ]
    )
    if proc.returncode != 0:
        err = proc.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"ffprobe failed for {path}: {err}")
    return json.loads(proc.stdout.decode("utf-8", errors="replace"))


def _parse_fps(rate_str: str) -> float:
    if not rate_str or rate_str == "0/0":
        return 0.0
    if "/" in rate_str:
        num, den = rate_str.split("/", 1)
        d = float(den)
        return float(num) / d if d else 0.0
    return float(rate_str)


def _get_stream(info: dict[str, Any], codec_type: str) -> dict[str, Any] | None:
    for st in info.get("streams", []):
        if st.get("codec_type") == codec_type:
            return st
    return None


def _get_duration(info: dict[str, Any], stream: dict[str, Any] | None = None) -> float:
    fmt_dur = info.get("format", {}).get("duration")
    if fmt_dur is not None:
        try:
            return float(fmt_dur)
        except (TypeError, ValueError):
            pass
    if stream and stream.get("duration") is not None:
        try:
            return float(stream["duration"])
        except (TypeError, ValueError):
            pass
    return 0.0


def load_build_meta(pack_dir: Path) -> dict[str, Any] | None:
    for candidate in (pack_dir / "out" / "build_meta.json", pack_dir / "build_meta.json"):
        if candidate.exists():
            return json.loads(candidate.read_text(encoding="utf-8"))
    return None


def load_roteiro(pack_dir: Path) -> dict[str, Any] | None:
    path = pack_dir / "roteiro.json"
    if path.exists():
        return json.loads(path.read_text(encoding="utf-8"))
    return None


def _even_subintervals(start: float, end: float, count: int) -> list[tuple[float, float]]:
    if end <= start or count <= 0:
        return []
    step = (end - start) / count
    return [(start + i * step, start + (i + 1) * step) for i in range(count)]


def infer_timeline(
    pack_dir: Path,
    roteiro: dict[str, Any] | None,
    build_meta: dict[str, Any] | None,
    total_dur: float,
) -> dict[str, Any]:
    """Resolve intro, explain, song, outro, and speech intervals in seconds."""
    if build_meta:
        segs = build_meta.get("segments") or build_meta.get("scenes")
        if isinstance(segs, list) and segs:
            intro = None
            explains: list[tuple[float, float]] = []
            song = None
            outro = None
            cursor = 0.0
            for seg in segs:
                if "start" in seg and "end" in seg:
                    st, en = float(seg["start"]), float(seg["end"])
                elif "duration" in seg:
                    st = cursor
                    en = cursor + float(seg["duration"])
                else:
                    continue
                cursor = en
                kind = str(seg.get("kind") or ("song" if seg.get("is_song") else "")).lower()
                if kind == "intro" and intro is None:
                    intro = (st, en)
                elif kind == "song" and song is None:
                    song = (st, en)
                elif kind == "outro":
                    outro = (st, en)
                else:
                    explains.append((st, en))
            if song is not None:
                if intro is None:
                    intro = (0.0, min(song[0], total_dur * 0.12))
                if not explains:
                    explains = _even_subintervals(intro[1], song[0], 3)
                if outro is None:
                    outro = (song[1], total_dur)
                speech = [(s, e) for s, e in ((0.0, song[0]), (song[1], total_dur)) if e - s >= 0.4]
                return {
                    "intro": intro,
                    "explains": explains,
                    "song": song,
                    "outro": outro,
                    "speech_intervals": speech,
                }

        song_iv = build_meta.get("song_interval")
        if isinstance(song_iv, (list, tuple)) and len(song_iv) == 2:
            s_st, s_en = float(song_iv[0]), float(song_iv[1])
            pre = max(0.0, s_st)
            intro_end = min(pre * 0.2, pre)
            intro = (0.0, intro_end)
            explains = _even_subintervals(intro_end, pre, 3)
            outro = (min(s_en, total_dur), total_dur)
            speech = [(s, e) for s, e in ((0.0, s_st), (s_en, total_dur)) if e - s >= 0.4]
            return {
                "intro": intro,
                "explains": explains,
                "song": (s_st, s_en),
                "outro": outro,
                "speech_intervals": speech,
            }

    # Try tmp/*_seg.mp4 durations when present
    tmp_dir = pack_dir / "tmp"
    if tmp_dir.exists() and roteiro and isinstance(roteiro.get("scenes"), list):
        scenes = list(roteiro["scenes"])
        cancao_seg = tmp_dir / "cancao_seg.mp4"
        if cancao_seg.exists():
            insert_idx = next(
                (i for i, s in enumerate(scenes) if s.get("kind") == "outro"),
                max(0, len(scenes) - 1),
            )
            scenes.insert(insert_idx, {"id": "cancao", "kind": "song"})
        cursor = 0.0
        intro = None
        explains = []
        song = None
        outro = None
        all_found = True
        for sc in scenes:
            seg_file = tmp_dir / f"{sc['id']}_seg.mp4"
            if not seg_file.exists():
                all_found = False
                break
            dur = _get_duration(ffprobe_info(seg_file))
            iv = (cursor, cursor + dur)
            cursor += dur
            kind = str(sc.get("kind", "explain")).lower()
            if kind == "intro" and intro is None:
                intro = iv
            elif kind == "song":
                song = iv
            elif kind == "outro":
                outro = iv
            else:
                explains.append(iv)
        if all_found and song is not None:
            intro = intro or (0.0, min(song[0], total_dur * 0.12))
            if not explains:
                explains = _even_subintervals(intro[1], song[0], 3)
            outro = outro or (song[1], total_dur)
            speech = [(s, e) for s, e in ((0.0, song[0]), (song[1], total_dur)) if e - s >= 0.4]
            return {
                "intro": intro,
                "explains": explains,
                "song": song,
                "outro": outro,
                "speech_intervals": speech,
            }

    # Proportional fallback over total_dur
    intro = (0.0, 0.12 * total_dur)
    explains = _even_subintervals(0.12 * total_dur, 0.56 * total_dur, 3)
    song = (0.56 * total_dur, 0.88 * total_dur)
    outro = (0.88 * total_dur, total_dur)
    speech = [(0.0, song[0]), (song[1], total_dur)]
    return {
        "intro": intro,
        "explains": explains,
        "song": song,
        "outro": outro,
        "speech_intervals": [iv for iv in speech if iv[1] - iv[0] >= 0.4],
    }


def measure_ebur128(
    media_path: Path, intervals: list[tuple[float, float]] | None = None
) -> dict[str, float | None]:
    if intervals is None:
        cmd = [
            "ffmpeg",
            "-hide_banner",
            "-i",
            str(media_path),
            "-vn",
            "-af",
            "ebur128=peak=true",
            "-f",
            "null",
            "-",
        ]
    else:
        valid = [(max(0.0, s), e) for s, e in intervals if e > s + 0.05]
        if not valid:
            return {"lufs": None, "true_peak": None}
        if len(valid) == 1:
            s, e = valid[0]
            fc = f"[0:a]atrim=start={s:.3f}:end={e:.3f},asetpts=PTS-STARTPTS,ebur128=peak=true[aout]"
        else:
            parts = []
            labels = []
            for idx, (s, e) in enumerate(valid):
                parts.append(f"[0:a]atrim=start={s:.3f}:end={e:.3f},asetpts=PTS-STARTPTS[a{idx}]")
                labels.append(f"[a{idx}]")
            parts.append(f"{''.join(labels)}concat=n={len(valid)}:v=0:a=1,ebur128=peak=true[aout]")
            fc = ";".join(parts)
        cmd = [
            "ffmpeg",
            "-hide_banner",
            "-i",
            str(media_path),
            "-vn",
            "-filter_complex",
            fc,
            "-map",
            "[aout]",
            "-f",
            "null",
            "-",
        ]

    proc = _run_cmd(cmd)
    stderr = proc.stderr.decode("utf-8", errors="replace")
    summary_idx = stderr.rfind("Summary:")
    tail = stderr[summary_idx:] if summary_idx != -1 else stderr

    i_matches = re.findall(r"\bI:\s*([+-]?\d+(?:\.\d+)?)\s*LUFS", tail)
    tp_matches = re.findall(r"\bPeak:\s*([+-]?\d+(?:\.\d+)?)\s*dBFS", tail)
    lufs = float(i_matches[-1]) if i_matches else None
    tp = float(tp_matches[-1]) if tp_matches else None
    return {"lufs": lufs, "true_peak": tp}


def measure_silences(
    media_path: Path,
    total_dur: float,
    noise_db: float = SILENCE_NOISE_DB,
    min_dur: float = SILENCE_MAX_SEC,
) -> list[dict[str, float]]:
    cmd = [
        "ffmpeg",
        "-hide_banner",
        "-i",
        str(media_path),
        "-vn",
        "-af",
        f"silencedetect=noise={noise_db}dB:d={min_dur}",
        "-f",
        "null",
        "-",
    ]
    proc = _run_cmd(cmd)
    stderr = proc.stderr.decode("utf-8", errors="replace")

    silences: list[dict[str, float]] = []
    current_start: float | None = None
    for line in stderr.splitlines():
        m_start = re.search(r"silence_start:\s*([+-]?\d+(?:\.\d+)?)", line)
        if m_start:
            current_start = float(m_start.group(1))
            continue
        m_end = re.search(
            r"silence_end:\s*([+-]?\d+(?:\.\d+)?)\s*\|\s*silence_duration:\s*([+-]?\d+(?:\.\d+)?)",
            line,
        )
        if m_end:
            end_t = float(m_end.group(1))
            dur = float(m_end.group(2))
            start_t = current_start if current_start is not None else max(0.0, end_t - dur)
            current_start = None
            if dur > min_dur:
                silences.append({"start": start_t, "end": end_t, "duration": dur})

    if current_start is not None and total_dur - current_start > min_dur:
        silences.append(
            {"start": current_start, "end": total_dur, "duration": total_dur - current_start}
        )
    return silences


def _make_check(passed: bool, detail: str) -> dict[str, Any]:
    return {"status": "PASS" if passed else "FAIL", "detail": detail}


def _check_real_song(pack_dir: Path, build_meta: dict[str, Any] | None) -> dict[str, Any]:
    if build_meta is not None:
        song_source = build_meta.get("song_source")
        if song_source == "preview_synth":
            return _make_check(False, "song_source is preview_synth in build_meta.json")
        if song_source == "real_mp3":
            return _make_check(True, "song_source=real_mp3 in build_meta.json")

    musica_dir = pack_dir / "musica"
    for name in ("cancao_67.mp3", "cancao_cena.mp3"):
        cand = musica_dir / name
        if cand.exists():
            try:
                info = ffprobe_info(cand)
                ast = _get_stream(info, "audio")
                dur = _get_duration(info, ast)
                channels = int(ast.get("channels", 0)) if ast else 0
                sr = int(ast.get("sample_rate", 0)) if ast else 0
                ok = dur >= 20.0 and channels >= 2 and sr >= 44100
                return _make_check(
                    ok,
                    f"{name}: dur={dur:.1f}s, ch={channels}, sr={sr}Hz",
                )
            except Exception as exc:
                return _make_check(False, f"{name} probe failed: {exc}")

    return _make_check(False, "neither real_mp3 in build_meta.json nor valid cancao_67.mp3/cancao_cena.mp3 found")


def _check_song_lyrics(roteiro: dict[str, Any] | None) -> dict[str, Any]:
    if roteiro is None:
        return _make_check(False, "roteiro.json missing")
    lyrics = roteiro.get("song_lyrics")
    if not isinstance(lyrics, list) or len(lyrics) != 4:
        n = len(lyrics) if isinstance(lyrics, list) else type(lyrics).__name__
        return _make_check(False, f"song_lyrics must have 4 lines (got {n})")
    cleaned = [str(line).strip() for line in lyrics]
    if any(not line for line in cleaned):
        return _make_check(False, "song_lyrics contains empty line")
    too_long = [len(line) for line in cleaned if len(line) > 96]
    if too_long:
        return _make_check(False, f"song_lyrics line exceeds 96 chars: {too_long}")
    return _make_check(True, f"4 lines valid (max len {max(len(x) for x in cleaned)})")


def pass1_technical_audio(pack_dir: Path, topic_id: str) -> dict[str, Any]:
    out_dir = pack_dir / "out"
    mp4_path = out_dir / f"{topic_id}.mp4"
    ogv_path = out_dir / f"{topic_id}.ogv"
    checks: dict[str, dict[str, Any]] = {}
    metrics: dict[str, Any] = {}

    mp4_dur = 0.0
    if not mp4_path.exists():
        checks["mp4_valid"] = _make_check(False, f"missing {mp4_path.name}")
    else:
        try:
            mp4_info = ffprobe_info(mp4_path)
            vst = _get_stream(mp4_info, "video")
            ast = _get_stream(mp4_info, "audio")
            mp4_dur = _get_duration(mp4_info, vst)
            w = int(vst.get("width", 0)) if vst else 0
            h = int(vst.get("height", 0)) if vst else 0
            codec = vst.get("codec_name") if vst else None
            fps = _parse_fps(str(vst.get("avg_frame_rate") or vst.get("r_frame_rate") or "0")) if vst else 0.0
            ok = (
                codec == "h264"
                and w == 1280
                and h == 720
                and 23.5 <= fps <= 24.5
                and mp4_dur >= MIN_DURATION_SEC
                and ast is not None
            )
            metrics["mp4"] = {"width": w, "height": h, "codec": codec, "fps": round(fps, 3), "duration": round(mp4_dur, 3)}
            checks["mp4_valid"] = _make_check(
                ok, f"{w}x{h} {codec} {fps:.2f}fps dur={mp4_dur:.2f}s audio={ast is not None}"
            )
        except Exception as exc:
            checks["mp4_valid"] = _make_check(False, str(exc))

    if not ogv_path.exists():
        checks["ogv_valid"] = _make_check(False, f"missing {ogv_path.name}")
    else:
        try:
            with ogv_path.open("rb") as fh:
                magic = fh.read(4)
            size_b = ogv_path.stat().st_size
            ogv_info = ffprobe_info(ogv_path)
            vst = _get_stream(ogv_info, "video")
            ogv_dur = _get_duration(ogv_info, vst)
            w = int(vst.get("width", 0)) if vst else 0
            h = int(vst.get("height", 0)) if vst else 0
            codec = vst.get("codec_name") if vst else None
            ok = (
                magic == b"OggS"
                and size_b < OGV_MAX_BYTES
                and codec == "theora"
                and w == 854
                and h == 480
                and ogv_dur >= MIN_DURATION_SEC
            )
            metrics["ogv"] = {
                "magic": magic.decode("latin1"),
                "size_bytes": size_b,
                "width": w,
                "height": h,
                "codec": codec,
                "duration": round(ogv_dur, 3),
            }
            checks["ogv_valid"] = _make_check(
                ok, f"magic={magic!r} {w}x{h} {codec} size={size_b}B dur={ogv_dur:.2f}s"
            )
        except Exception as exc:
            checks["ogv_valid"] = _make_check(False, str(exc))

    build_meta = load_build_meta(pack_dir)
    roteiro = load_roteiro(pack_dir)
    checks["real_song_present"] = _check_real_song(pack_dir, build_meta)
    checks["song_lyrics_valid"] = _check_song_lyrics(roteiro)
    if build_meta is not None and build_meta.get("effective_bpm") is not None:
        try:
            eff_bpm = float(build_meta["effective_bpm"])
            metrics["effective_bpm"] = eff_bpm
            checks["child_friendly_tempo"] = _make_check(
                eff_bpm <= 96.0,
                f"effective_bpm={eff_bpm:.2f} (<= 96.0)",
            )
        except (TypeError, ValueError):
            checks["child_friendly_tempo"] = _make_check(
                False,
                f"invalid effective_bpm={build_meta.get('effective_bpm')!r}",
            )

    timeline = infer_timeline(pack_dir, roteiro, build_meta, mp4_dur) if mp4_dur > 0 else None

    if mp4_path.exists() and mp4_dur > 0 and timeline is not None:
        overall = measure_ebur128(mp4_path, None)
        speech = measure_ebur128(mp4_path, timeline["speech_intervals"])
        music = measure_ebur128(mp4_path, [timeline["song"]])
        metrics["audio"] = {"overall": overall, "speech": speech, "music": music}

        def _loud_ok(m: dict[str, float | None]) -> bool:
            lufs, tp = m.get("lufs"), m.get("true_peak")
            return (
                lufs is not None
                and tp is not None
                and LUFS_MIN <= lufs <= LUFS_MAX
                and tp <= TRUE_PEAK_MAX
            )

        checks["audio_loudness_overall"] = _make_check(
            _loud_ok(overall), f"LUFS={overall['lufs']}, TP={overall['true_peak']} dBTP"
        )
        checks["audio_loudness_speech"] = _make_check(
            _loud_ok(speech), f"LUFS={speech['lufs']}, TP={speech['true_peak']} dBTP"
        )
        checks["audio_loudness_music"] = _make_check(
            _loud_ok(music), f"LUFS={music['lufs']}, TP={music['true_peak']} dBTP"
        )

        if speech["lufs"] is not None and music["lufs"] is not None:
            diff = abs(speech["lufs"] - music["lufs"])
            metrics["audio"]["speech_music_diff_db"] = round(diff, 3)
            checks["audio_speech_music_balance"] = _make_check(
                diff <= SPEECH_MUSIC_DIFF_MAX,
                f"|{speech['lufs']:.2f} - {music['lufs']:.2f}| = {diff:.2f} dB (<= {SPEECH_MUSIC_DIFF_MAX})",
            )
        else:
            checks["audio_speech_music_balance"] = _make_check(False, "could not measure speech/music LUFS")

        silences = measure_silences(mp4_path, mp4_dur)
        metrics["silences_over_limit"] = silences
        checks["no_dead_silence"] = _make_check(
            len(silences) == 0,
            "none > 2.6s" if not silences else f"{len(silences)} silence(s) > 2.6s: {silences}",
        )
    else:
        for key in (
            "audio_loudness_overall",
            "audio_loudness_speech",
            "audio_loudness_music",
            "audio_speech_music_balance",
            "no_dead_silence",
        ):
            checks[key] = _make_check(False, "mp4 unavailable for audio analysis")

    passed = all(c["status"] == "PASS" for c in checks.values())
    return {
        "status": "PASS" if passed else "FAIL",
        "checks": checks,
        "metrics": metrics,
        "timeline": timeline,
    }


def _extract_frame(mp4_path: Path, timestamp_sec: float) -> Image.Image:
    cmd = [
        "ffmpeg",
        "-hide_banner",
        "-loglevel",
        "error",
        "-ss",
        f"{max(0.0, timestamp_sec):.3f}",
        "-i",
        str(mp4_path),
        "-frames:v",
        "1",
        "-f",
        "image2pipe",
        "-vcodec",
        "png",
        "-",
    ]
    proc = _run_cmd(cmd)
    if proc.returncode != 0 or not proc.stdout:
        err = proc.stderr.decode("utf-8", errors="replace").strip()
        raise RuntimeError(f"Failed to extract frame at {timestamp_sec:.2f}s: {err}")
    return Image.open(io.BytesIO(proc.stdout)).convert("RGB")


def _mae(img_a: Image.Image, img_b: Image.Image) -> float:
    arr_a = np.asarray(img_a, dtype=np.float32)
    arr_b = np.asarray(img_b, dtype=np.float32)
    return float(np.mean(np.abs(arr_a - arr_b)))


def _lyric_area_crop(img: Image.Image) -> Image.Image:
    w, h = img.size
    box = (int(0.04 * w), int(0.34 * h), int(0.70 * w), int(0.97 * h))
    return img.crop(box)


def _luma_stats(img: Image.Image) -> tuple[float, float]:
    arr = np.asarray(img, dtype=np.float32)
    y = 0.299 * arr[:, :, 0] + 0.587 * arr[:, :, 1] + 0.114 * arr[:, :, 2]
    return float(np.mean(y)), float(np.std(y))


def _build_contact_sheet(
    items: list[tuple[str, float, Image.Image]], out_path: Path
) -> Path:
    tile_w, tile_h = 400, 225
    header_h = 30
    pad = 12
    cols, rows = 3, 3
    sheet_w = pad + cols * (tile_w + pad)
    sheet_h = pad + rows * (tile_h + header_h + pad)
    sheet = Image.new("RGB", (sheet_w, sheet_h), (24, 28, 38))
    draw = ImageDraw.Draw(sheet)
    font = ImageFont.load_default()

    for idx, (label, ts, frame) in enumerate(items[:9]):
        r, c = divmod(idx, cols)
        x0 = pad + c * (tile_w + pad)
        y0 = pad + r * (tile_h + header_h + pad)
        draw.rectangle([x0, y0, x0 + tile_w, y0 + header_h], fill=(42, 48, 64))
        text = f"{label}  @ {ts:.2f}s"
        draw.text((x0 + 8, y0 + 8), text, fill=(240, 244, 250), font=font)
        thumb = frame.resize((tile_w, tile_h), Image.Resampling.LANCZOS)
        sheet.paste(thumb, (x0, y0 + header_h))

    out_path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out_path)
    return out_path


def pass2_visual_effects(
    pack_dir: Path, topic_id: str, timeline: dict[str, Any] | None = None
) -> dict[str, Any]:
    out_dir = pack_dir / "out"
    mp4_path = out_dir / f"{topic_id}.mp4"
    checks: dict[str, dict[str, Any]] = {}
    metrics: dict[str, Any] = {}

    if not mp4_path.exists():
        for k in ("contact_sheet", "explain_motion", "song_motion", "lyric_card_progression", "legibility_contrast"):
            checks[k] = _make_check(False, f"missing {mp4_path.name}")
        return {"status": "FAIL", "checks": checks, "metrics": metrics}

    info = ffprobe_info(mp4_path)
    total_dur = _get_duration(info, _get_stream(info, "video"))
    if timeline is None:
        timeline = infer_timeline(pack_dir, load_roteiro(pack_dir), load_build_meta(pack_dir), total_dur)

    intro_iv = timeline["intro"]
    explain_ivs = timeline["explains"]
    if len(explain_ivs) >= 3:
        picked_explains = [explain_ivs[0], explain_ivs[len(explain_ivs) // 2], explain_ivs[-1]]
    elif explain_ivs:
        picked_explains = _even_subintervals(explain_ivs[0][0], explain_ivs[-1][1], 3)
    else:
        picked_explains = _even_subintervals(intro_iv[1], timeline["song"][0], 3)

    song_st, song_en = timeline["song"]
    song_dur = max(0.5, song_en - song_st)
    outro_st, outro_en = timeline["outro"]

    def _clamp(t: float) -> float:
        return max(0.05, min(max(0.05, total_dur - 0.15), t))

    key_specs: list[tuple[str, float]] = [
        ("Intro", _clamp(0.5 * (intro_iv[0] + intro_iv[1]))),
        ("Explic 1", _clamp(0.5 * (picked_explains[0][0] + picked_explains[0][1]))),
        ("Explic 2", _clamp(0.5 * (picked_explains[1][0] + picked_explains[1][1]))),
        ("Explic 3", _clamp(0.5 * (picked_explains[2][0] + picked_explains[2][1]))),
        ("Cancao 20%", _clamp(song_st + 0.20 * song_dur)),
        ("Cancao 45%", _clamp(song_st + 0.45 * song_dur)),
        ("Cancao 70%", _clamp(song_st + 0.70 * song_dur)),
        ("Cancao 90%", _clamp(song_st + 0.90 * song_dur)),
        ("Outro", _clamp(0.5 * (outro_st + outro_en))),
    ]

    key_frames: list[tuple[str, float, Image.Image]] = [
        (label, ts, _extract_frame(mp4_path, ts)) for label, ts in key_specs
    ]

    sheet_path = out_dir / "qa_contact_sheet.png"
    _build_contact_sheet(key_frames, sheet_path)
    checks["contact_sheet"] = _make_check(sheet_path.exists(), str(sheet_path))

    # Explanatory scenes motion: MAE across 1.0s spacing > 0.4
    explain_maes: list[float] = []
    for iv in picked_explains:
        iv_s, iv_e = iv
        if iv_e - iv_s >= 1.2:
            t_a = iv_s + 0.1 * (iv_e - iv_s)
            t_b = t_a + 1.0
        else:
            t_a = max(0.05, min(total_dur - 1.15, 0.5 * (iv_s + iv_e) - 0.5))
            t_b = t_a + 1.0
        fa = _extract_frame(mp4_path, t_a)
        fb = _extract_frame(mp4_path, t_b)
        explain_maes.append(round(_mae(fa, fb), 4))

    metrics["explain_maes"] = explain_maes
    min_exp_mae = min(explain_maes) if explain_maes else 0.0
    checks["explain_motion"] = _make_check(
        min_exp_mae > EXPLAIN_MAE_MIN,
        f"min MAE(1.0s)={min_exp_mae:.4f} (> {EXPLAIN_MAE_MIN}), all={explain_maes}",
    )

    # Song frames (indices 4..7): motion + lyric card area progression
    song_imgs = [item[2] for item in key_frames[4:8]]
    song_pair_maes = [round(_mae(song_imgs[i], song_imgs[i + 1]), 4) for i in range(3)]
    lyric_crops = [_lyric_area_crop(im) for im in song_imgs]
    lyric_pair_maes = [round(_mae(lyric_crops[i], lyric_crops[i + 1]), 4) for i in range(3)]

    metrics["song_pair_maes"] = song_pair_maes
    metrics["lyric_pair_maes"] = lyric_pair_maes

    min_song_mae = min(song_pair_maes)
    min_lyric_mae = min(lyric_pair_maes)
    checks["song_motion"] = _make_check(
        min_song_mae > SONG_MAE_MIN,
        f"min MAE={min_song_mae:.4f} (> {SONG_MAE_MIN}), pairs={song_pair_maes}",
    )
    checks["lyric_card_progression"] = _make_check(
        min_lyric_mae > LYRIC_AREA_MAE_MIN,
        f"min lyric ROI MAE={min_lyric_mae:.4f} (> {LYRIC_AREA_MAE_MIN}), pairs={lyric_pair_maes}",
    )

    # Contrast / legibility across all 9 key frames
    luma_list = []
    bad_frames = []
    for label, ts, im in key_frames:
        mean_y, std_y = _luma_stats(im)
        luma_list.append({"label": label, "t": round(ts, 2), "mean": round(mean_y, 2), "std": round(std_y, 2)})
        if not (LUMA_MEAN_MIN < mean_y < LUMA_MEAN_MAX and std_y > LUMA_STD_MIN):
            bad_frames.append(f"{label}(mean={mean_y:.1f},std={std_y:.1f})")
    metrics["luma_stats"] = luma_list
    checks["legibility_contrast"] = _make_check(
        len(bad_frames) == 0,
        "all 9 frames legible" if not bad_frames else f"failed frames: {', '.join(bad_frames)}",
    )

    passed = all(c["status"] == "PASS" for c in checks.values())
    return {
        "status": "PASS" if passed else "FAIL",
        "checks": checks,
        "metrics": metrics,
        "contact_sheet": str(sheet_path),
    }


def pass3_multi_round_gate(
    pack_dir: Path,
    topic_id: str,
    pass1_res: dict[str, Any],
    pass2_res: dict[str, Any],
) -> dict[str, Any]:
    out_dir = pack_dir / "out"
    out_dir.mkdir(parents=True, exist_ok=True)
    mp4_path = out_dir / f"{topic_id}.mp4"
    ogv_path = out_dir / f"{topic_id}.ogv"
    report_path = out_dir / "qa_report.json"

    cur_mp4_sha = sha256_file(mp4_path) if mp4_path.exists() else None
    cur_ogv_sha = sha256_file(ogv_path) if ogv_path.exists() else None

    if report_path.exists():
        report = json.loads(report_path.read_text(encoding="utf-8"))
    else:
        report = {"topic_id": topic_id, "rounds": []}

    rounds: list[dict[str, Any]] = list(report.get("rounds", []))
    all_checks = {**pass1_res.get("checks", {}), **pass2_res.get("checks", {})}
    fail_count = sum(1 for c in all_checks.values() if c.get("status") != "PASS")
    round_status = "PASS" if fail_count == 0 else "FAIL"

    now_iso = datetime.now(timezone.utc).isoformat()
    round_entry = {
        "round": len(rounds) + 1,
        "timestamp": now_iso,
        "sha256_mp4": cur_mp4_sha,
        "sha256_ogv": cur_ogv_sha,
        "status": round_status,
        "fail_count": fail_count,
        "pass1": {
            "status": pass1_res["status"],
            "checks": pass1_res["checks"],
            "metrics": pass1_res.get("metrics", {}),
        },
        "pass2": {
            "status": pass2_res["status"],
            "checks": pass2_res["checks"],
            "metrics": pass2_res.get("metrics", {}),
            "contact_sheet": pass2_res.get("contact_sheet"),
        },
    }
    rounds.append(round_entry)

    matching_passes = sum(
        1
        for r in rounds
        if r.get("status") == "PASS"
        and r.get("fail_count", 0) == 0
        and cur_mp4_sha is not None
        and cur_ogv_sha is not None
        and r.get("sha256_mp4") == cur_mp4_sha
        and r.get("sha256_ogv") == cur_ogv_sha
    )

    if round_status == "FAIL":
        gate = "REJECTED"
    elif matching_passes >= 2:
        gate = "APPROVED"
    else:
        gate = "PENDING_RECHECK"

    report.update(
        {
            "topic_id": topic_id,
            "gate": gate,
            "matching_pass_rounds": matching_passes,
            "approved_sha256_mp4": cur_mp4_sha if gate == "APPROVED" else None,
            "approved_sha256_ogv": cur_ogv_sha if gate == "APPROVED" else None,
            "updated_at": now_iso,
            "rounds": rounds,
        }
    )
    report_path.write_text(json.dumps(report, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    return report


def review_topic(packs_dir: Path, topic_id: str) -> dict[str, Any]:
    pack_dir = packs_dir / topic_id
    p1 = pass1_technical_audio(pack_dir, topic_id)
    p2 = pass2_visual_effects(pack_dir, topic_id, timeline=p1.get("timeline"))
    return pass3_multi_round_gate(pack_dir, topic_id, p1, p2)


def check_gate(packs_dir: Path, topic_id: str) -> tuple[bool, str]:
    pack_dir = packs_dir / topic_id
    out_dir = pack_dir / "out"
    report_path = out_dir / "qa_report.json"
    mp4_path = out_dir / f"{topic_id}.mp4"
    ogv_path = out_dir / f"{topic_id}.ogv"

    if not report_path.exists():
        return False, f"qa_report.json missing for {topic_id}"
    if not mp4_path.exists() or not ogv_path.exists():
        return False, f"output media missing for {topic_id}"

    report = json.loads(report_path.read_text(encoding="utf-8"))
    if report.get("gate") != "APPROVED":
        return False, f"gate is {report.get('gate')} (expected APPROVED)"

    cur_mp4 = sha256_file(mp4_path)
    cur_ogv = sha256_file(ogv_path)
    if report.get("approved_sha256_mp4") != cur_mp4 or report.get("approved_sha256_ogv") != cur_ogv:
        return False, "media hash changed since approval"

    matching_passes = sum(
        1
        for r in report.get("rounds", [])
        if r.get("status") == "PASS"
        and r.get("fail_count", 0) == 0
        and r.get("sha256_mp4") == cur_mp4
        and r.get("sha256_ogv") == cur_ogv
    )
    if matching_passes < 2:
        return False, f"only {matching_passes} approved round(s) matching current hashes (need >= 2)"

    return True, f"APPROVED ({matching_passes} rounds, mp4={cur_mp4[:12]})"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="3-pass QA review gate for Explorar videos")
    group = parser.add_mutually_exclusive_group(required=True)
    group.add_argument("--review", metavar="TOPIC_ID", help="Run 1 review round for topic")
    group.add_argument("--review-all", action="store_true", help="Run 1 review round for all packs")
    group.add_argument("--multi-review", metavar="TOPIC_ID", help="Run 2 full review rounds for topic")
    group.add_argument("--check-gate", metavar="TOPIC_ID", help="Verify APPROVED gate and matching hashes")
    parser.add_argument("--packs-dir", default=str(PACKS_DIR), help="Override video-packs directory")
    args = parser.parse_args(argv)

    packs_dir = Path(args.packs_dir)

    if args.review:
        report = review_topic(packs_dir, args.review)
        last = report["rounds"][-1]
        print(f"[{args.review}] round={last['round']} status={last['status']} gate={report['gate']} fails={last['fail_count']}")
        return 0 if last["status"] == "PASS" else 1

    if args.multi_review:
        report = None
        for _ in range(2):
            report = review_topic(packs_dir, args.multi_review)
            last = report["rounds"][-1]
            print(f"[{args.multi_review}] round={last['round']} status={last['status']} gate={report['gate']} fails={last['fail_count']}")
        assert report is not None
        return 0 if report.get("gate") == "APPROVED" else 1

    if args.review_all:
        if not packs_dir.exists():
            print(f"Packs dir not found: {packs_dir}")
            return 1
        topic_ids = sorted(p.name for p in packs_dir.iterdir() if p.is_dir())
        any_fail = False
        for tid in topic_ids:
            report = review_topic(packs_dir, tid)
            last = report["rounds"][-1]
            print(f"[{tid}] round={last['round']} status={last['status']} gate={report['gate']} fails={last['fail_count']}")
            if last["status"] != "PASS":
                any_fail = True
        return 1 if any_fail else 0

    if args.check_gate:
        ok, msg = check_gate(packs_dir, args.check_gate)
        print(f"[{args.check_gate}] {msg}")
        return 0 if ok else 1

    return 1


if __name__ == "__main__":
    sys.exit(main())
