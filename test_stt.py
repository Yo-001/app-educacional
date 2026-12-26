import base64
import http.client
import io
import json
import os
import sys
import threading
import time
import unittest
import urllib.error
import urllib.request
from http.server import ThreadingHTTPServer

sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), "backend"))
import app  # noqa: E402


def _fake_urlopen_response(payload_obj):
    raw = json.dumps(payload_obj).encode("utf-8")

    class _Resp:
        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def read(self):
            return raw

    return _Resp()


def _make_valid_wav_b64(payload_len=128, amplitude=4000):
    import struct
    header = b"RIFF" + (36 + payload_len).to_bytes(4, "little") + b"WAVEfmt " + (16).to_bytes(4, "little")
    header += (1).to_bytes(2, "little") + (1).to_bytes(2, "little") + (16000).to_bytes(4, "little")
    header += (32000).to_bytes(4, "little") + (2).to_bytes(2, "little") + (16).to_bytes(2, "little")
    header += b"data" + payload_len.to_bytes(4, "little")
    n_samples = payload_len // 2
    samples = b"".join(struct.pack("<h", amplitude if i % 2 == 0 else -amplitude) for i in range(n_samples))
    if len(samples) < payload_len:
        samples += b"\x00" * (payload_len - len(samples))
    raw = header + samples
    return base64.b64encode(raw).decode("ascii")


class SttEndpointTests(unittest.TestCase):
    def setUp(self):
        self._orig = {
            "API_KEY": app.API_KEY,
            "GEMINI_API_KEY": app.GEMINI_API_KEY,
            "USE_GEMINI": app.USE_GEMINI,
            "PRIMARY_URL": app.PRIMARY_URL,
            "MODEL": app.MODEL,
            "STT_MODEL": app.STT_MODEL,
            "VERTEX_PROJECT": app.VERTEX_PROJECT,
            "VERTEX_LOCATION": app.VERTEX_LOCATION,
            "VERTEX_BUDGET_EUR": app.VERTEX_BUDGET_EUR,
            "VERTEX_BUDGET_BUCKET": app.VERTEX_BUDGET_BUCKET,
            "VERTEX_FLASH_MODEL": app.VERTEX_FLASH_MODEL,
            "_primary_cooldown_until": app._primary_cooldown_until,
            "_vertex_spend": dict(app._vertex_spend),
            "_gcp_access_token": app._gcp_access_token,
            "urlopen": app.urllib.request.urlopen,
        }
        app._hits.clear()
        app._primary_cooldown_until = 0.0
        app._vertex_spend.update({"month": app._current_month(), "eur": 0.0, "calls": 0, "synced_at": time.time()})
        app.VERTEX_BUDGET_BUCKET = ""
        app.USE_GEMINI = True
        app.GEMINI_API_KEY = "fake-gemini-key"
        app.API_KEY = "fake-gemini-key"
        app.PRIMARY_URL = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        app.MODEL = "gemini-3.5-flash-lite"
        app.STT_MODEL = "gemini-3.5-flash-lite"
        app.VERTEX_PROJECT = ""

    def tearDown(self):
        for k, v in self._orig.items():
            if k == "_vertex_spend":
                app._vertex_spend.clear()
                app._vertex_spend.update(v)
            elif k == "urlopen":
                app.urllib.request.urlopen = v
            else:
                setattr(app, k, v)
        app._hits.clear()

    def _post_stt(self, payload, ip="10.0.0.60"):
        server = ThreadingHTTPServer(("127.0.0.1", 0), app.H)
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
            conn.request(
                "POST",
                "/stt",
                body=json.dumps(payload).encode("utf-8"),
                headers={"Content-Type": "application/json", "X-Forwarded-For": ip},
            )
            resp = conn.getresponse()
            body = json.loads(resp.read().decode("utf-8"))
            conn.close()
            return resp.status, body
        finally:
            server.shutdown()
            server.server_close()

    def test_1_valid_wav_with_data_url_returns_200_and_input_audio_payload(self):
        captured = []

        def fake_urlopen(req, timeout=30):
            captured.append(req)
            return _fake_urlopen_response({"choices": [{"message": {"content": ' "Hola Mía" '}}]})

        app.urllib.request.urlopen = fake_urlopen
        wav_b64 = _make_valid_wav_b64()
        status, body = self._post_stt({
            "audio": f"data:audio/wav;base64,{wav_b64}",
            "format": "wav",
            "lang": "es-ES",
        })
        self.assertEqual(status, 200)
        self.assertEqual(body, {"text": "Hola Mía"})
        self.assertEqual(len(captured), 1)
        sent = json.loads(captured[0].data.decode("utf-8"))
        self.assertEqual(sent["model"], app.STT_MODEL)
        user_parts = sent["messages"][1]["content"]
        audio_parts = [p for p in user_parts if p.get("type") == "input_audio"]
        self.assertEqual(len(audio_parts), 1)
        self.assertEqual(audio_parts[0]["input_audio"]["format"], "wav")
        self.assertEqual(audio_parts[0]["input_audio"]["data"], wav_b64)

    def test_2_silence_markers_normalized_to_empty_string(self):
        wav_b64 = _make_valid_wav_b64()
        for idx, marker in enumerate(["[silencio]", "(ruido)", "...", ""]):
            app.urllib.request.urlopen = (
                lambda m: lambda req, timeout=30: _fake_urlopen_response({"choices": [{"message": {"content": m}}]})
            )(marker)
            status, body = self._post_stt(
                {"audio": wav_b64, "format": "wav"},
                ip=f"10.0.0.{70 + idx}",
            )
            self.assertEqual(status, 200)
            self.assertEqual(body, {"text": ""}, f"marker={marker!r}")

    def test_3_invalid_audio_returns_400(self):
        bad_wav_b64 = base64.b64encode(b"NOT_RIFF_DATA" + b"\x00" * 120).decode("ascii")
        cases = [
            {"audio": "", "format": "wav"},
            {"audio": "!!!not-base64!!!", "format": "wav"},
            {"audio": bad_wav_b64, "format": "wav"},
            {"audio": _make_valid_wav_b64(), "format": "flac"},
        ]
        for idx, payload in enumerate(cases):
            status, body = self._post_stt(payload, ip=f"10.0.0.{80 + idx}")
            self.assertEqual(status, 400, f"case={idx}")
            self.assertIn("error", body)

    def test_4_fallback_to_gemini_native_on_400(self):
        captured = []

        def fake_urlopen(req, timeout=30):
            captured.append(req)
            if "/openai/chat/completions" in req.full_url:
                raise urllib.error.HTTPError(
                    req.full_url, 400, "Bad Request", {}, io.BytesIO(b"input_audio unsupported")
                )
            return _fake_urlopen_response({
                "candidates": [{"content": {"parts": [{"text": "Bos días Mía"}]}}]
            })

        app.urllib.request.urlopen = fake_urlopen
        wav_b64 = _make_valid_wav_b64()
        status, body = self._post_stt({"audio": wav_b64, "format": "wav", "lang": "gl-ES"})
        self.assertEqual(status, 200)
        self.assertEqual(body, {"text": "Bos días Mía"})
        self.assertEqual(len(captured), 2)
        native_req = captured[1]
        self.assertIn(":generateContent", native_req.full_url)
        headers = {k.lower(): v for k, v in native_req.header_items()}
        self.assertEqual(headers.get("x-goog-api-key"), "fake-gemini-key")
        native_body = json.loads(native_req.data.decode("utf-8"))
        parts = native_body["contents"][0]["parts"]
        inline_parts = [p for p in parts if "inline_data" in p]
        self.assertEqual(len(inline_parts), 1)
        self.assertEqual(inline_parts[0]["inline_data"]["mime_type"], "audio/wav")
        self.assertEqual(inline_parts[0]["inline_data"]["data"], wav_b64)

    def test_5_failover_to_vertex_on_429(self):
        app.VERTEX_PROJECT = "app-educacional-480001"
        app.VERTEX_LOCATION = "global"
        app.VERTEX_BUDGET_EUR = 3.0
        app._gcp_access_token = lambda: "fake-gcp-token"
        urls = []

        def fake_urlopen(req, timeout=30):
            urls.append(req.full_url)
            if "generativelanguage.googleapis.com" in req.full_url:
                raise urllib.error.HTTPError(
                    req.full_url, 429, "Too Many Requests", {}, io.BytesIO(b"quota exceeded")
                )
            return _fake_urlopen_response({
                "choices": [{"message": {"content": "Siete por ocho"}}],
                "usage": {"prompt_tokens": 500, "completion_tokens": 20},
            })

        app.urllib.request.urlopen = fake_urlopen
        wav_b64 = _make_valid_wav_b64()
        status, body = self._post_stt({"audio": wav_b64, "format": "wav"})
        self.assertEqual(status, 200)
        self.assertEqual(body, {"text": "Siete por ocho"})
        self.assertEqual(len(urls), 2)
        self.assertIn("aiplatform.googleapis.com", urls[1])
        self.assertGreater(app._vertex_spend["eur"], 0.0)

    def test_6_silent_wav_returns_empty_without_calling_llm(self):
        called = []

        def fake_urlopen(req, timeout=30):
            called.append(req)
            return _fake_urlopen_response({"choices": [{"message": {"content": "colegio"}}]})

        app.urllib.request.urlopen = fake_urlopen
        wav_b64 = _make_valid_wav_b64(payload_len=3200, amplitude=0)
        status, body = self._post_stt({"audio": wav_b64, "format": "wav"}, ip="10.0.0.99")
        self.assertEqual(status, 200)
        self.assertEqual(body, {"text": ""})
        self.assertEqual(len(called), 0)


if __name__ == "__main__":
    unittest.main(verbosity=2)
