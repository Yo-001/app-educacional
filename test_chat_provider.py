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


class ChatProviderTests(unittest.TestCase):
    def setUp(self):
        self._orig = {
            "API_KEY": app.API_KEY,
            "USE_GEMINI": app.USE_GEMINI,
            "PRIMARY_URL": app.PRIMARY_URL,
            "MODEL": app.MODEL,
            "VERTEX_PROJECT": app.VERTEX_PROJECT,
            "VERTEX_LOCATION": app.VERTEX_LOCATION,
            "VERTEX_BUDGET_EUR": app.VERTEX_BUDGET_EUR,
            "VERTEX_BUDGET_BUCKET": app.VERTEX_BUDGET_BUCKET,
            "_primary_cooldown_until": app._primary_cooldown_until,
            "_vertex_spend": dict(app._vertex_spend),
            "_gcp_access_token": app._gcp_access_token,
            "urlopen": app.urllib.request.urlopen,
        }
        app._hits.clear()
        app._primary_cooldown_until = 0.0
        app._vertex_spend.update({"month": app._current_month(), "eur": 0.0, "calls": 0, "synced_at": time.time()})
        app.VERTEX_BUDGET_BUCKET = ""

    def tearDown(self):
        app.API_KEY = self._orig["API_KEY"]
        app.USE_GEMINI = self._orig["USE_GEMINI"]
        app.PRIMARY_URL = self._orig["PRIMARY_URL"]
        app.MODEL = self._orig["MODEL"]
        app.VERTEX_PROJECT = self._orig["VERTEX_PROJECT"]
        app.VERTEX_LOCATION = self._orig["VERTEX_LOCATION"]
        app.VERTEX_BUDGET_EUR = self._orig["VERTEX_BUDGET_EUR"]
        app.VERTEX_BUDGET_BUCKET = self._orig["VERTEX_BUDGET_BUCKET"]
        app._primary_cooldown_until = self._orig["_primary_cooldown_until"]
        app._vertex_spend.clear()
        app._vertex_spend.update(self._orig["_vertex_spend"])
        app._gcp_access_token = self._orig["_gcp_access_token"]
        app.urllib.request.urlopen = self._orig["urlopen"]
        app._hits.clear()

    def test_1_call_chat_gemini_free_primary_headers_and_payload(self):
        app.USE_GEMINI = True
        app.API_KEY = "fake-gemini-key"
        app.PRIMARY_URL = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        app.MODEL = "gemini-3.5-flash-lite"
        app.VERTEX_PROJECT = ""

        captured = []

        def fake_urlopen(req, timeout=60):
            captured.append(req)
            return _fake_urlopen_response({"choices": [{"message": {"content": "Hola Maitê!"}}]})

        app.urllib.request.urlopen = fake_urlopen
        reply = app.call_chat([], "Maitê", "Hola Mía")
        self.assertEqual(reply, "Hola Maitê!")
        self.assertEqual(len(captured), 1)
        req = captured[0]
        self.assertIn("generativelanguage.googleapis.com", req.full_url)
        headers = {k.lower(): v for k, v in req.header_items()}
        self.assertNotIn("http-referer", headers)
        body = json.loads(req.data.decode("utf-8"))
        self.assertEqual(body["model"], app.MODEL)
        self.assertNotIn("reasoning_effort", body)

    def test_2_failover_to_vertex_global_on_429_records_spend_and_cooldown(self):
        app.USE_GEMINI = True
        app.API_KEY = "fake-gemini-key"
        app.PRIMARY_URL = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        app.MODEL = "gemini-3.5-flash-lite"
        app.VERTEX_PROJECT = "app-educacional-480001"
        app.VERTEX_LOCATION = "global"
        app.VERTEX_BUDGET_EUR = 3.0
        app._gcp_access_token = lambda: "fake-gcp-token"

        urls = []

        def fake_urlopen(req, timeout=60):
            urls.append(req.full_url)
            if "generativelanguage.googleapis.com" in req.full_url:
                raise urllib.error.HTTPError(
                    req.full_url, 429, "Too Many Requests", {}, io.BytesIO(b"quota exceeded")
                )
            return _fake_urlopen_response({
                "choices": [{"message": {"content": "Respuesta desde Vertex"}}],
                "usage": {"prompt_tokens": 1000, "completion_tokens": 200},
            })

        app.urllib.request.urlopen = fake_urlopen
        before = time.time()
        res = app._llm_post({"model": app.MODEL, "messages": [{"role": "user", "content": "hola"}]})
        self.assertEqual(res["choices"][0]["message"]["content"], "Respuesta desde Vertex")
        self.assertEqual(len(urls), 2)
        self.assertIn("aiplatform.googleapis.com", urls[1])
        self.assertIn("/locations/global/", urls[1])
        self.assertGreater(app._vertex_spend["eur"], 0.0)
        self.assertGreater(app._primary_cooldown_until, before)

    def test_3_vertex_budget_exhausted_blocks_without_urlopen_and_chat_returns_503(self):
        app.USE_GEMINI = False
        app.API_KEY = "vertex"
        app.VERTEX_PROJECT = "app-educacional-480001"
        app.VERTEX_LOCATION = "global"
        app.VERTEX_BUDGET_EUR = 3.0
        app._vertex_spend.update({"month": app._current_month(), "eur": 3.0, "calls": 10, "synced_at": time.time()})
        app._gcp_access_token = lambda: "fake-gcp-token"

        vertex_calls = []

        def fake_urlopen(req, timeout=60):
            vertex_calls.append(req.full_url)
            return _fake_urlopen_response({"choices": [{"message": {"content": "no"}}]})

        app.urllib.request.urlopen = fake_urlopen
        with self.assertRaises(app.VertexBudgetError):
            app._post_vertex({"model": app.MODEL, "messages": []}, 60, False)
        self.assertEqual(vertex_calls, [])

        server = ThreadingHTTPServer(("127.0.0.1", 0), app.H)
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            app.urllib.request.urlopen = fake_urlopen
            import http.client
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
            conn.request(
                "POST",
                "/chat",
                body=json.dumps({"text": "Hola Mía", "name": "Maitê"}).encode("utf-8"),
                headers={"Content-Type": "application/json", "X-Forwarded-For": "10.0.0.50"},
            )
            resp = conn.getresponse()
            body = json.loads(resp.read().decode("utf-8"))
            conn.close()
            self.assertEqual(resp.status, 503)
            self.assertIn("error", body)
            self.assertEqual(vertex_calls, [])
        finally:
            server.shutdown()
            server.server_close()

    def test_4_post_chat_returns_200_with_text(self):
        app.USE_GEMINI = True
        app.API_KEY = "fake-gemini-key"
        app.PRIMARY_URL = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        app.MODEL = "gemini-3.5-flash-lite"
        app.VERTEX_PROJECT = ""

        def fake_urlopen(req, timeout=60):
            return _fake_urlopen_response({"choices": [{"message": {"content": "¡Qué bien, Maitê!"}}]})

        app.urllib.request.urlopen = fake_urlopen
        server = ThreadingHTTPServer(("127.0.0.1", 0), app.H)
        port = server.server_address[1]
        thread = threading.Thread(target=server.serve_forever, daemon=True)
        thread.start()
        try:
            import http.client
            conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
            conn.request(
                "POST",
                "/chat",
                body=json.dumps({"text": "Saqué un diez", "name": "Maitê"}).encode("utf-8"),
                headers={"Content-Type": "application/json", "X-Forwarded-For": "10.0.0.51"},
            )
            resp = conn.getresponse()
            body = json.loads(resp.read().decode("utf-8"))
            conn.close()
            self.assertEqual(resp.status, 200)
            self.assertEqual(body, {"text": "¡Qué bien, Maitê!"})
        finally:
            server.shutdown()
            server.server_close()


if __name__ == "__main__":
    unittest.main(verbosity=2)
