import http.client
import importlib.util
import json
import os
import sys
import threading
import types
import unittest
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(REPO_ROOT / "backend"))
import app  # noqa: E402


def _load_module(name, file_path):
    spec = importlib.util.spec_from_file_location(name, str(file_path))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod


def _load_tts_server():
    injected = {}
    for dep, stub in (
        ("soundfile", types.ModuleType("soundfile")),
        (
            "torch",
            types.SimpleNamespace(
                cuda=types.SimpleNamespace(is_available=lambda: False),
                float16="float16",
                float32="float32",
            ),
        ),
    ):
        if dep not in sys.modules:
            try:
                __import__(dep)
            except ImportError:
                sys.modules[dep] = stub
                injected[dep] = True
    try:
        return _load_module("tts_server", REPO_ROOT / "backend-tts" / "server.py")
    finally:
        for dep in injected:
            sys.modules.pop(dep, None)


tts_server = _load_tts_server()
extract_static_phrases = _load_module(
    "extract_static_phrases",
    REPO_ROOT / "tools" / "colab-tts-batch" / "extract_static_phrases.py",
)


class TtsCacheKeyParityTests(unittest.TestCase):
    def test_parity_spanish_galician_math_and_emojis(self):
        samples = [
            "¡Hola, Maitê! ¿Cómo estás hoy?",
            "¡Moi ben! Gañaches cinco moedas máis.",
            "Cal é a raíz dunha árbore? O coñecemento é moi bo.",
            "Calcula 3 × 4 + 5 ÷ 1 = 17.",
            "Canto é 2 + 3 × 4 = 14? Moi ben!",
            "6 × 7 = 42 → 42 ÷ 6 = 7",
            "¡Genial! 🎉🚀🐱 2 + 2 = 4 ✨",
            "¡Xenial! 🌳 Unha folla + dúas follas 🎉",
        ]
        for text in samples:
            lang_app = app._detect_tts_lang_v4(text)
            lang_srv = tts_server._detect_tts_lang(text)
            lang_ext = extract_static_phrases._detect_tts_lang_v4(text)
            self.assertEqual(lang_app, lang_srv, f"lang mismatch app vs server for {text!r}")
            self.assertEqual(lang_app, lang_ext, f"lang mismatch app vs extractor for {text!r}")

            norm_app = app._normalize_tts_text_v4(text, lang=lang_app)
            norm_srv = tts_server._normalize_tts_text(text, lang=lang_srv)
            norm_ext = extract_static_phrases._normalize_tts_text_v4(text, lang=lang_ext)
            self.assertEqual(norm_app, norm_srv, f"norm mismatch app vs server for {text!r}")
            self.assertEqual(norm_app, norm_ext, f"norm mismatch app vs extractor for {text!r}")

            key_app = app._tts_cache_key_v4(norm_app, lang_app)
            key_srv = tts_server._tts_cache_key(norm_srv, lang_srv)
            key_ext = extract_static_phrases._tts_cache_key_v4(norm_ext, lang_ext)
            self.assertEqual(key_app, key_srv, f"key mismatch app vs server for {text!r}")
            self.assertEqual(key_app, key_ext, f"key mismatch app vs extractor for {text!r}")
            self.assertEqual(len(key_app), 40)


class TtsProxyHandlerTests(unittest.TestCase):
    def setUp(self):
        self._orig = {
            "TTS_UPSTREAM_URL": app.TTS_UPSTREAM_URL,
            "TTS_UPSTREAM_TOKEN": app.TTS_UPSTREAM_TOKEN,
            "_gcs_tts_load": app._gcs_tts_load,
            "_gcs_tts_save": app._gcs_tts_save,
            "_fetch_tts_upstream": app._fetch_tts_upstream,
            "_last_upstream_warm": app._last_upstream_warm,
        }
        app._hits.clear()
        app._tts_cache.clear()
        app._last_upstream_warm = 0.0

        self.upstream_health_hits = 0

        test_case = self

        class FakeUpstreamHandler(BaseHTTPRequestHandler):
            def log_message(self, *args):
                pass

            def do_GET(self):
                if self.path == "/health":
                    test_case.upstream_health_hits += 1
                    body = json.dumps({"ok": True}).encode("utf-8")
                    self.send_response(200)
                    self.send_header("Content-Type", "application/json")
                    self.send_header("Content-Length", str(len(body)))
                    self.end_headers()
                    self.wfile.write(body)
                else:
                    self.send_response(404)
                    self.end_headers()

        self.upstream_srv = ThreadingHTTPServer(("127.0.0.1", 0), FakeUpstreamHandler)
        self.upstream_port = self.upstream_srv.server_address[1]
        self.upstream_thread = threading.Thread(
            target=self.upstream_srv.serve_forever, daemon=True
        )
        self.upstream_thread.start()

        app.TTS_UPSTREAM_URL = f"http://127.0.0.1:{self.upstream_port}"
        app.TTS_UPSTREAM_TOKEN = ""

        self.server = ThreadingHTTPServer(("127.0.0.1", 0), app.H)
        self.port = self.server.server_address[1]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        self.upstream_srv.shutdown()
        self.upstream_srv.server_close()
        app.TTS_UPSTREAM_URL = self._orig["TTS_UPSTREAM_URL"]
        app.TTS_UPSTREAM_TOKEN = self._orig["TTS_UPSTREAM_TOKEN"]
        app._gcs_tts_load = self._orig["_gcs_tts_load"]
        app._gcs_tts_save = self._orig["_gcs_tts_save"]
        app._fetch_tts_upstream = self._orig["_fetch_tts_upstream"]
        app._last_upstream_warm = self._orig["_last_upstream_warm"]
        app._hits.clear()
        app._tts_cache.clear()

    def _get(self, path, ip="10.0.0.20"):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        conn.request("GET", path, headers={"X-Forwarded-For": ip, "Connection": "close"})
        resp = conn.getresponse()
        body = resp.read()
        headers = {k.lower(): v for k, v in resp.getheaders()}
        conn.close()
        return resp.status, headers, body

    def test_tts_gcs_hit_then_mem_hit(self):
        gcs_calls = []
        upstream_calls = []
        gcs_audio = b"ID3-FAKE-GCS-MP3"

        def fake_gcs_load(key):
            gcs_calls.append(key)
            return gcs_audio

        def fake_fetch_upstream(text):
            upstream_calls.append(text)
            return b"ID3-SHOULD-NOT-BE-CALLED"

        app._gcs_tts_load = fake_gcs_load
        app._fetch_tts_upstream = fake_fetch_upstream

        status1, hdrs1, body1 = self._get("/tts?text=Hola%20Mait%C3%AA", ip="10.0.0.21")
        self.assertEqual(status1, 200)
        self.assertEqual(hdrs1.get("x-tts-cache"), "gcs")
        self.assertEqual(body1, gcs_audio)
        self.assertEqual(len(gcs_calls), 1)
        self.assertEqual(len(upstream_calls), 0)

        status2, hdrs2, body2 = self._get("/tts?text=Hola%20Mait%C3%AA", ip="10.0.0.21")
        self.assertEqual(status2, 200)
        self.assertEqual(hdrs2.get("x-tts-cache"), "mem")
        self.assertEqual(body2, gcs_audio)
        self.assertEqual(len(gcs_calls), 1)
        self.assertEqual(len(upstream_calls), 0)

    def test_tts_cache_miss_calls_upstream_and_saves_to_gcs(self):
        gcs_load_calls = []
        upstream_calls = []
        saved_records = []
        save_event = threading.Event()
        upstream_audio = b"ID3-FAKE-UPSTREAM-MP3"

        def fake_gcs_load(key):
            gcs_load_calls.append(key)
            return None

        def fake_fetch_upstream(text):
            upstream_calls.append(text)
            return upstream_audio

        def fake_gcs_save(key, mp3_bytes):
            saved_records.append((key, mp3_bytes))
            save_event.set()

        app._gcs_tts_load = fake_gcs_load
        app._fetch_tts_upstream = fake_fetch_upstream
        app._gcs_tts_save = fake_gcs_save

        phrase = "Calcula 2 + 2 = 4"
        expected_lang = app._detect_tts_lang_v4(phrase)
        expected_norm = app._normalize_tts_text_v4(phrase, lang=expected_lang)
        expected_key = app._tts_cache_key_v4(expected_norm, expected_lang)

        status, hdrs, body = self._get(
            "/tts?text=Calcula%202%20%2B%202%20%3D%204", ip="10.0.0.22"
        )
        self.assertEqual(status, 200)
        self.assertEqual(hdrs.get("x-tts-cache"), "upstream")
        self.assertEqual(body, upstream_audio)
        self.assertEqual(len(gcs_load_calls), 1)
        self.assertEqual(upstream_calls, [phrase])
        self.assertTrue(save_event.wait(timeout=2.0), "_gcs_tts_save was not triggered")
        self.assertEqual(saved_records, [(expected_key, upstream_audio)])

    def test_tts_warm_and_cooldown(self):
        st1, _, raw1 = self._get("/tts/warm", ip="10.0.0.23")
        data1 = json.loads(raw1.decode("utf-8"))
        self.assertEqual(st1, 200)
        self.assertTrue(data1.get("ok"))
        self.assertTrue(data1.get("warmed"))

        st2, _, raw2 = self._get("/tts/warm", ip="10.0.0.23")
        data2 = json.loads(raw2.decode("utf-8"))
        self.assertEqual(st2, 200)
        self.assertTrue(data2.get("ok"))
        self.assertFalse(data2.get("warmed"))

    def test_tts_concurrent_inflight_deduplication(self):
        upstream_calls = []
        entered = threading.Event()
        release = threading.Event()
        upstream_audio = b"ID3-CONCURRENT-MP3"

        def fake_gcs_load(key):
            return None

        def fake_fetch_upstream(text):
            upstream_calls.append(text)
            entered.set()
            release.wait(timeout=3.0)
            return upstream_audio

        app._gcs_tts_load = fake_gcs_load
        app._gcs_tts_save = lambda k, b: None
        app._fetch_tts_upstream = fake_fetch_upstream

        results = []
        errors = []

        def worker(ip):
            try:
                results.append(self._get("/tts?text=Prueba%20concurrencia", ip=ip))
            except Exception as exc:
                errors.append(exc)

        t1 = threading.Thread(target=worker, args=("10.0.0.24",))
        t2 = threading.Thread(target=worker, args=("10.0.0.25",))
        t1.start()
        self.assertTrue(entered.wait(timeout=2.0), "leader did not enter _fetch_tts_upstream")
        t2.start()
        # Give follower time to register on the inflight event before releasing upstream
        threading.Event().wait(0.15)
        release.set()
        t1.join(timeout=5.0)
        t2.join(timeout=5.0)

        self.assertEqual(errors, [])
        self.assertEqual(len(results), 2)
        self.assertEqual(len(upstream_calls), 1)
        for st, _, body in results:
            self.assertEqual(st, 200)
            self.assertEqual(body, upstream_audio)
        cache_headers = sorted(hdrs.get("x-tts-cache") for _, hdrs, _ in results)
        self.assertEqual(cache_headers, ["mem", "upstream"])


class ExtractStaticPhrasesTests(unittest.TestCase):
    def test_extract_real_content_files(self):
        phrases, stats = extract_static_phrases.extract_phrases(REPO_ROOT)
        self.assertGreater(stats["exercises"], 0)
        self.assertGreater(stats["unique_phrases"], 0)
        self.assertEqual(len(phrases), stats["unique_phrases"])
        self.assertGreater(stats["lang_es"], 0)
        self.assertGreater(stats["lang_gl"], 0)

        keys = [p["key"] for p in phrases]
        self.assertEqual(len(keys), len(set(keys)))

        for entry in phrases[:50]:
            self.assertIn(entry["lang"], ("es", "gl"))
            self.assertTrue(entry["norm_text"])
            self.assertEqual(
                entry["key"],
                app._tts_cache_key_v4(entry["norm_text"], entry["lang"]),
            )


if __name__ == "__main__":
    unittest.main()
