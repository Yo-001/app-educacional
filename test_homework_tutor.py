import http.client
import json
import os
import sys
import threading
import time
import unittest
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


def _post_chat(port, payload_obj, ip="10.0.0.60"):
    conn = http.client.HTTPConnection("127.0.0.1", port, timeout=5)
    body_bytes = json.dumps(payload_obj).encode("utf-8")
    conn.request(
        "POST",
        "/chat",
        body=body_bytes,
        headers={"Content-Type": "application/json", "X-Forwarded-For": ip},
    )
    resp = conn.getresponse()
    data = json.loads(resp.read().decode("utf-8"))
    conn.close()
    return resp.status, data


class HomeworkTutorTests(unittest.TestCase):
    def setUp(self):
        self._orig = {
            "API_KEY": app.API_KEY,
            "USE_GEMINI": app.USE_GEMINI,
            "PRIMARY_URL": app.PRIMARY_URL,
            "MODEL": app.MODEL,
            "VERTEX_PROJECT": app.VERTEX_PROJECT,
            "_primary_cooldown_until": app._primary_cooldown_until,
            "urlopen": app.urllib.request.urlopen,
        }
        app.USE_GEMINI = True
        app.API_KEY = "fake-gemini-key"
        app.PRIMARY_URL = "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
        app.MODEL = "gemini-3.5-flash-lite"
        app.VERTEX_PROJECT = ""
        app._primary_cooldown_until = 0.0
        app._hits.clear()
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), app.H)
        self.port = self.server.server_address[1]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        app.API_KEY = self._orig["API_KEY"]
        app.USE_GEMINI = self._orig["USE_GEMINI"]
        app.PRIMARY_URL = self._orig["PRIMARY_URL"]
        app.MODEL = self._orig["MODEL"]
        app.VERTEX_PROJECT = self._orig["VERTEX_PROJECT"]
        app._primary_cooldown_until = self._orig["_primary_cooldown_until"]
        app.urllib.request.urlopen = self._orig["urlopen"]
        app._hits.clear()

    def test_1_homework_mode_multimodal_image_without_text(self):
        captured = []

        def fake_urlopen(req, timeout=60):
            captured.append(json.loads(req.data.decode("utf-8")))
            return _fake_urlopen_response({"choices": [{"message": {"content": "Veo una suma. ¿Cuánto es 2 más 3?"}}]})

        app.urllib.request.urlopen = fake_urlopen
        data_url = "data:image/jpeg;base64,/9j/4AAQSkZJRgABAQAAAQABAAD/"
        status, data = _post_chat(self.port, {"mode": "homework", "image": data_url, "name": "Maitê"}, ip="10.0.0.61")
        self.assertEqual(status, 200)
        self.assertEqual(data, {"text": "Veo una suma. ¿Cuánto es 2 más 3?"})
        self.assertEqual(len(captured), 1)
        payload = captured[0]
        self.assertEqual(payload["max_tokens"], 180)
        sys_msg = payload["messages"][0]["content"]
        self.assertIn("NUNCA", sys_msg)
        self.assertIn("respuesta final", sys_msg)
        user_msg = payload["messages"][-1]["content"]
        self.assertIsInstance(user_msg, list)
        self.assertEqual(user_msg[0]["type"], "text")
        self.assertTrue(len(user_msg[0]["text"]) > 0)
        self.assertEqual(user_msg[1], {"type": "image_url", "image_url": {"url": data_url}})

    def test_2_invalid_image_returns_400(self):
        called = []
        app.urllib.request.urlopen = lambda req, timeout=60: called.append(req)
        for bad_img in ("http://evil", "data:text/html;base64,abc"):
            status, data = _post_chat(self.port, {"mode": "homework", "image": bad_img, "name": "Maitê"}, ip="10.0.0.62")
            self.assertEqual(status, 400)
            self.assertEqual(data.get("error"), "foto inválida")
        self.assertEqual(called, [])

    def test_3_hint_mode_with_exercise_step_2(self):
        captured = []

        def fake_urlopen(req, timeout=60):
            captured.append(json.loads(req.data.decode("utf-8")))
            return _fake_urlopen_response({"choices": [{"message": {"content": "Piensa en 7 veces 4 y el doble."}}]})

        app.urllib.request.urlopen = fake_urlopen
        status, data = _post_chat(
            self.port,
            {
                "mode": "hint",
                "text": "Dame una pista",
                "name": "Maitê",
                "exercise": {"q": "7 x 8 = ?", "tipo": "mc", "opts": ["54", "56", "64"], "hintStep": 2},
            },
            ip="10.0.0.63",
        )
        self.assertEqual(status, 200)
        self.assertEqual(data["text"], "Piensa en 7 veces 4 y el doble.")
        payload = captured[0]
        self.assertEqual(payload["max_tokens"], 140)
        self.assertEqual(payload["temperature"], 0.6)
        sys_msg = payload["messages"][0]["content"]
        self.assertIn("paso 2/3", sys_msg)
        self.assertIn("Pregunta: 7 x 8 = ?", sys_msg)
        self.assertIn("Tipo: mc", sys_msg)
        self.assertIn("Opciones: 54 | 56 | 64", sys_msg)

    def test_4_chat_body_size_limits(self):
        app.urllib.request.urlopen = lambda req, timeout=60: _fake_urlopen_response(
            {"choices": [{"message": {"content": "Veo tu foto."}}]}
        )
        img_300k = "data:image/jpeg;base64," + ("A" * 300_000)
        status_ok, data_ok = _post_chat(self.port, {"mode": "homework", "image": img_300k, "name": "Maitê"}, ip="10.0.0.64")
        self.assertEqual(status_ok, 200)
        self.assertEqual(data_ok, {"text": "Veo tu foto."})

        oversize = "data:image/jpeg;base64," + ("A" * 2_050_000)
        status_big, data_big = _post_chat(self.port, {"mode": "homework", "image": oversize, "name": "Maitê"}, ip="10.0.0.65")
        self.assertEqual(status_big, 400)
        self.assertIn("error", data_big)

    def test_5_normal_chat_backward_compatible(self):
        captured = []

        def fake_urlopen(req, timeout=60):
            captured.append(json.loads(req.data.decode("utf-8")))
            return _fake_urlopen_response({"choices": [{"message": {"content": "¡Hola Maitê!"}}]})

        app.urllib.request.urlopen = fake_urlopen
        status, data = _post_chat(self.port, {"text": "Hola Mía", "name": "Maitê"}, ip="10.0.0.66")
        self.assertEqual(status, 200)
        self.assertEqual(data, {"text": "¡Hola Maitê!"})
        payload = captured[0]
        self.assertEqual(payload["temperature"], 0.75)
        self.assertEqual(payload["max_tokens"], 130)
        self.assertEqual(payload["messages"][-1]["content"], "Hola Mía")


if __name__ == "__main__":
    unittest.main(verbosity=2)
