#!/usr/bin/env python3
"""Tests for tools/review_explore_video.py 3-pass QA gate."""

from __future__ import annotations

import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import unittest

from PIL import Image, ImageDraw

REPO_ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(REPO_ROOT / "tools"))

import review_explore_video as qa  # noqa: E402


def _write_roteiro(pack_dir: Path) -> None:
    roteiro = {
        "id": pack_dir.name,
        "titulo": "Tema de Teste",
        "song_lyrics": [
            "Linha 1: aprendendo com ritmo e alegria,",
            "Linha 2: cada ideia brilha neste novo dia,",
            "Linha 3: cantamos juntos sem pressa e com cor,",
            "Linha 4: o conhecimento fica bem melhor!",
        ],
        "scenes": [
            {"id": "cena1", "kind": "intro"},
            {"id": "cena2", "kind": "explain"},
            {"id": "cena3", "kind": "explain"},
            {"id": "cena4", "kind": "explain"},
            {"id": "cena5", "kind": "outro"},
        ],
    }
    (pack_dir / "roteiro.json").write_text(
        json.dumps(roteiro, indent=2, ensure_ascii=False), encoding="utf-8"
    )


def _write_build_meta(
    pack_dir: Path, song_source: str, effective_bpm: float | None = None
) -> None:
    meta: dict[str, object] = {
        "song_source": song_source,
        "song_interval": [32.0, 50.0],
    }
    if effective_bpm is not None:
        meta["effective_bpm"] = effective_bpm
    (pack_dir / "out" / "build_meta.json").write_text(
        json.dumps(meta, indent=2), encoding="utf-8"
    )


def _generate_media_pair(out_dir: Path, topic_id: str, animated: bool) -> None:
    out_dir.mkdir(parents=True, exist_ok=True)
    mp4_path = out_dir / f"{topic_id}.mp4"
    ogv_path = out_dir / f"{topic_id}.ogv"
    dur = "56"

    if animated:
        # Moving patterns across whole frame including lyric card ROI (x=56..895, y=244..698)
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-f",
                "lavfi",
                "-i",
                f"testsrc2=size=1280x720:rate=24:duration={dur}",
                "-f",
                "lavfi",
                "-i",
                f"sine=frequency=440:sample_rate=44100:duration={dur}",
                "-vf",
                "drawbox=x='mod(t*120,760)+60':y='280+80*sin(t)':w=160:h=90:color=yellow@0.9:t=fill",
                "-af",
                "aformat=channel_layouts=stereo,loudnorm=I=-15:TP=-1.5:LRA=7",
                "-c:v",
                "libx264",
                "-preset",
                "ultrafast",
                "-crf",
                "28",
                "-pix_fmt",
                "yuv420p",
                "-c:a",
                "aac",
                "-b:a",
                "128k",
                "-shortest",
                str(mp4_path),
            ],
            check=True,
            capture_output=True,
        )
    else:
        # High-contrast static slide (MAE == 0)
        static_png = out_dir / "_static_slide.png"
        img = Image.new("RGB", (1280, 720), (35, 65, 130))
        d = ImageDraw.Draw(img)
        d.rectangle([60, 40, 1220, 180], fill=(245, 245, 250))
        d.rectangle([60, 240, 890, 680], fill=(255, 230, 170))
        d.ellipse([930, 320, 1210, 680], fill=(240, 130, 100))
        img.save(static_png)
        subprocess.run(
            [
                "ffmpeg",
                "-y",
                "-loop",
                "1",
                "-framerate",
                "24",
                "-t",
                dur,
                "-i",
                str(static_png),
                "-f",
                "lavfi",
                "-i",
                f"sine=frequency=440:sample_rate=44100:duration={dur}",
                "-af",
                "aformat=channel_layouts=stereo,loudnorm=I=-15:TP=-1.5:LRA=7",
                "-c:v",
                "libx264",
                "-preset",
                "ultrafast",
                "-crf",
                "28",
                "-pix_fmt",
                "yuv420p",
                "-c:a",
                "aac",
                "-b:a",
                "128k",
                "-shortest",
                str(mp4_path),
            ],
            check=True,
            capture_output=True,
        )
        static_png.unlink(missing_ok=True)

    subprocess.run(
        [
            "ffmpeg",
            "-y",
            "-i",
            str(mp4_path),
            "-vf",
            "scale=854:480,fps=24",
            "-c:v",
            "libtheora",
            "-q:v",
            "2",
            "-c:a",
            "libvorbis",
            "-ac",
            "1",
            "-q:a",
            "2",
            str(ogv_path),
        ],
        check=True,
        capture_output=True,
    )


class VideoQAGateTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.tmp_root = Path(tempfile.mkdtemp(prefix="test_video_qa_"))
        cls.anim_cache = cls.tmp_root / "_cache_anim"
        cls.static_cache = cls.tmp_root / "_cache_static"
        _generate_media_pair(cls.anim_cache, "fixture", animated=True)
        _generate_media_pair(cls.static_cache, "fixture", animated=False)

    @classmethod
    def tearDownClass(cls) -> None:
        shutil.rmtree(cls.tmp_root, ignore_errors=True)

    def _create_pack(
        self,
        topic_id: str,
        animated: bool,
        song_source: str,
        effective_bpm: float | None = None,
    ) -> Path:
        packs_dir = self.tmp_root / "packs"
        pack_dir = packs_dir / topic_id
        out_dir = pack_dir / "out"
        out_dir.mkdir(parents=True, exist_ok=True)
        cache = self.anim_cache if animated else self.static_cache
        shutil.copy2(cache / "fixture.mp4", out_dir / f"{topic_id}.mp4")
        shutil.copy2(cache / "fixture.ogv", out_dir / f"{topic_id}.ogv")
        _write_roteiro(pack_dir)
        _write_build_meta(pack_dir, song_source=song_source, effective_bpm=effective_bpm)
        return packs_dir

    def test_rejects_preview_synth(self) -> None:
        tid = "synth-case"
        packs_dir = self._create_pack(tid, animated=True, song_source="preview_synth")
        rc = qa.main(["--review", tid, "--packs-dir", str(packs_dir)])
        self.assertNotEqual(rc, 0)

        report = json.loads((packs_dir / tid / "out" / "qa_report.json").read_text(encoding="utf-8"))
        self.assertEqual(report["gate"], "REJECTED")
        last_round = report["rounds"][-1]
        self.assertEqual(last_round["pass1"]["checks"]["real_song_present"]["status"], "FAIL")

    def test_rejects_static_slide_zero_mae(self) -> None:
        tid = "static-case"
        packs_dir = self._create_pack(tid, animated=False, song_source="real_mp3")
        rc = qa.main(["--review", tid, "--packs-dir", str(packs_dir)])
        self.assertNotEqual(rc, 0)

        report = json.loads((packs_dir / tid / "out" / "qa_report.json").read_text(encoding="utf-8"))
        self.assertEqual(report["gate"], "REJECTED")
        p2 = report["rounds"][-1]["pass2"]
        self.assertEqual(p2["checks"]["explain_motion"]["status"], "FAIL")
        self.assertEqual(p2["checks"]["song_motion"]["status"], "FAIL")
        self.assertEqual(p2["checks"]["lyric_card_progression"]["status"], "FAIL")
        self.assertTrue(all(v == 0.0 for v in p2["metrics"]["explain_maes"]))

    def test_approves_animated_after_two_rounds_and_blocks_hash_change(self) -> None:
        tid = "valid-case"
        packs_dir = self._create_pack(tid, animated=True, song_source="real_mp3")

        # Single review leaves gate in PENDING_RECHECK and --check-gate blocked
        rc1 = qa.main(["--review", tid, "--packs-dir", str(packs_dir)])
        self.assertEqual(rc1, 0)
        report1 = json.loads((packs_dir / tid / "out" / "qa_report.json").read_text(encoding="utf-8"))
        self.assertEqual(report1["gate"], "PENDING_RECHECK")
        self.assertNotEqual(qa.main(["--check-gate", tid, "--packs-dir", str(packs_dir)]), 0)

        # Multi-review (2 full rounds) approves and unlocks --check-gate
        rc_multi = qa.main(["--multi-review", tid, "--packs-dir", str(packs_dir)])
        self.assertEqual(rc_multi, 0)
        report2 = json.loads((packs_dir / tid / "out" / "qa_report.json").read_text(encoding="utf-8"))
        self.assertEqual(report2["gate"], "APPROVED")
        self.assertGreaterEqual(len(report2["rounds"]), 2)
        self.assertTrue((packs_dir / tid / "out" / "qa_contact_sheet.png").exists())

        self.assertEqual(qa.main(["--check-gate", tid, "--packs-dir", str(packs_dir)]), 0)

        # Mutating the .mp4 invalidates the hash and blocks --check-gate
        mp4_path = packs_dir / tid / "out" / f"{tid}.mp4"
        with mp4_path.open("ab") as fh:
            fh.write(b"tamper")
        self.assertNotEqual(qa.main(["--check-gate", tid, "--packs-dir", str(packs_dir)]), 0)

    def test_rejects_fast_tempo_over_96_bpm(self) -> None:
        tid = "fast-bpm-case"
        packs_dir = self._create_pack(tid, animated=True, song_source="real_mp3", effective_bpm=108.0)
        rc = qa.main(["--review", tid, "--packs-dir", str(packs_dir)])
        self.assertNotEqual(rc, 0)
        report = json.loads((packs_dir / tid / "out" / "qa_report.json").read_text(encoding="utf-8"))
        self.assertEqual(report["gate"], "REJECTED")
        self.assertEqual(
            report["rounds"][-1]["pass1"]["checks"]["child_friendly_tempo"]["status"],
            "FAIL",
        )

    def test_accepts_child_friendly_tempo_under_96_bpm(self) -> None:
        tid = "slow-bpm-case"
        packs_dir = self._create_pack(tid, animated=True, song_source="real_mp3", effective_bpm=92.88)
        rc = qa.main(["--review", tid, "--packs-dir", str(packs_dir)])
        self.assertEqual(rc, 0)
        report = json.loads((packs_dir / tid / "out" / "qa_report.json").read_text(encoding="utf-8"))
        self.assertEqual(
            report["rounds"][-1]["pass1"]["checks"]["child_friendly_tempo"]["status"],
            "PASS",
        )


if __name__ == "__main__":
    unittest.main()
