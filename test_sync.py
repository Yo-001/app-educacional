import hashlib
import http.client
import io
import json
import os
import sys
import tempfile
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


class SyncTests(unittest.TestCase):
    def setUp(self):
        self._orig = {
            "SYNC_BUCKET": app.SYNC_BUCKET,
            "SYNC_LOCAL_DIR": app.SYNC_LOCAL_DIR,
            "VERTEX_BUDGET_BUCKET": app.VERTEX_BUDGET_BUCKET,
            "_gcp_access_token": app._gcp_access_token,
            "urlopen": app.urllib.request.urlopen,
        }
        app._hits.clear()
        app.SYNC_BUCKET = "test-sync-bucket"
        app.SYNC_LOCAL_DIR = ""
        app.VERTEX_BUDGET_BUCKET = ""
        app._gcp_access_token = lambda: "fake-gcp-token"
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), app.H)
        self.port = self.server.server_address[1]
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.server.shutdown()
        self.server.server_close()
        app.SYNC_BUCKET = self._orig["SYNC_BUCKET"]
        app.SYNC_LOCAL_DIR = self._orig["SYNC_LOCAL_DIR"]
        app.VERTEX_BUDGET_BUCKET = self._orig["VERTEX_BUDGET_BUCKET"]
        app._gcp_access_token = self._orig["_gcp_access_token"]
        app.urllib.request.urlopen = self._orig["urlopen"]
        app._hits.clear()

    def _req(self, method, path, payload=None, ip="10.0.0.10"):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        headers = {"X-Forwarded-For": ip, "Connection": "close"}
        body = None
        if payload is not None:
            body = json.dumps(payload).encode("utf-8")
            headers["Content-Type"] = "application/json"
        conn.request(method, path, body=body, headers=headers)
        resp = conn.getresponse()
        raw = resp.read().decode("utf-8")
        cache_ctl = resp.getheader("Cache-Control")
        conn.close()
        return resp.status, json.loads(raw), cache_ctl

    def test_1_invalid_code_returns_400(self):
        for bad in ("", "abc-12", "A" * 21):
            st_push, body_push, _ = self._req("POST", "/sync/push", {"code": bad, "state": {"exDone": 1}}, ip="10.0.0.11")
            self.assertEqual(st_push, 400)
            self.assertIn("error", body_push)
            st_pull, body_pull, _ = self._req("POST", "/sync/pull", {"code": bad}, ip="10.0.0.12")
            self.assertEqual(st_pull, 400)
            self.assertIn("error", body_pull)

    def test_2_pull_missing_404(self):
        def fake_urlopen(req, timeout=6):
            raise urllib.error.HTTPError(req.full_url, 404, "Not Found", {}, io.BytesIO(b"not found"))

        app.urllib.request.urlopen = fake_urlopen
        status, body, _ = self._req("POST", "/sync/pull", {"code": "MIA-GATO-2026"}, ip="10.0.0.13")
        self.assertEqual(status, 404)
        self.assertIn("error", body)

    def test_3_push_pull_roundtrip_sha256_url_and_normalization(self):
        store = {}
        seen_urls = []

        def fake_urlopen(req, timeout=6):
            seen_urls.append(req.full_url)
            if req.get_method() == "POST":
                obj_name = req.full_url.split("name=")[1]
                store[obj_name] = json.loads(req.data.decode("utf-8"))
                return _fake_urlopen_response({"name": obj_name})
            obj_name = req.full_url.split("/o/")[1].split("?")[0]
            if obj_name not in store:
                raise urllib.error.HTTPError(req.full_url, 404, "Not Found", {}, io.BytesIO(b"missing"))
            return _fake_urlopen_response(store[obj_name])

        app.urllib.request.urlopen = fake_urlopen
        raw_code = "mia-gato-2026"
        norm = "MIAGATO2026"
        expected_hash = hashlib.sha256(norm.encode("utf-8")).hexdigest()

        st_push, body_push, cache_push = self._req(
            "POST",
            "/sync/push",
            {
                "code": raw_code,
                "device": "tablet",
                "state": {"name": "Maitê", "exDone": 12, "exRight": 10, "extraUnsafe": "drop"},
            },
            ip="10.0.0.14",
        )
        self.assertEqual(st_push, 200)
        self.assertTrue(body_push["ok"])
        self.assertEqual(cache_push, "no-store")

        st_pull, body_pull, cache_pull = self._req(
            "POST",
            "/sync/pull",
            {"code": "MIAGATO2026"},
            ip="10.0.0.14",
        )
        self.assertEqual(st_pull, 200)
        self.assertEqual(cache_pull, "no-store")
        self.assertTrue(body_pull["ok"])
        self.assertEqual(body_pull["device"], "tablet")
        self.assertEqual(body_pull["state"]["name"], "Maitê")
        self.assertEqual(body_pull["state"]["exDone"], 12)
        self.assertNotIn("extraUnsafe", body_pull["state"])

        self.assertGreaterEqual(len(seen_urls), 3)
        for u in seen_urls:
            self.assertIn(expected_hash, u)
            self.assertNotIn("mia", u.lower())
            self.assertNotIn("gato", u.lower())

    def test_4_conflict_409_and_force_overwrite(self):
        remote_doc = {
            "v": 1,
            "updatedAt": 2000,
            "device": "parent",
            "state": {"name": "Maitê", "exDone": 10, "exRight": 9},
        }

        def fake_urlopen(req, timeout=6):
            if req.get_method() == "POST":
                remote_doc.update(json.loads(req.data.decode("utf-8")))
                return _fake_urlopen_response({"ok": True})
            return _fake_urlopen_response(remote_doc)

        app.urllib.request.urlopen = fake_urlopen

        st1, b1, _ = self._req(
            "POST",
            "/sync/push",
            {"code": "FAMILIA-1234", "baseUpdatedAt": 2000, "state": {"exDone": 5, "exRight": 4}},
            ip="10.0.0.15",
        )
        self.assertEqual(st1, 409)
        self.assertEqual(b1["updatedAt"], 2000)

        st2, b2, _ = self._req(
            "POST",
            "/sync/push",
            {"code": "FAMILIA-1234", "baseUpdatedAt": 1000, "state": {"exDone": 10, "exRight": 9}},
            ip="10.0.0.15",
        )
        self.assertEqual(st2, 409)
        self.assertEqual(b2["state"]["exDone"], 10)

        st3, b3, _ = self._req(
            "POST",
            "/sync/push",
            {"code": "FAMILIA-1234", "baseUpdatedAt": 1000, "force": True, "state": {"exDone": 5, "exRight": 4}},
            ip="10.0.0.15",
        )
        self.assertEqual(st3, 200)
        self.assertTrue(b3["ok"])
        self.assertEqual(remote_doc["state"]["exDone"], 5)

    def test_5_gcs_500_on_pull_returns_502(self):
        def fake_urlopen(req, timeout=6):
            raise urllib.error.HTTPError(req.full_url, 500, "Server Error", {}, io.BytesIO(b"boom"))

        app.urllib.request.urlopen = fake_urlopen
        status, body, _ = self._req("POST", "/sync/pull", {"code": "FAMILIA-1234"}, ip="10.0.0.16")
        self.assertEqual(status, 502)
        self.assertIn("error", body)

    def test_6_rate_limit_429(self):
        app._hits["10.0.0.99|/sync/pull"] = [time.time()] * app.SYNC_RATE
        status, body, _ = self._req("POST", "/sync/pull", {"code": "FAMILIA-1234"}, ip="10.0.0.99")
        self.assertEqual(status, 429)
        self.assertIn("error", body)

    def test_7_health_sync_available_and_local_dir(self):
        app.SYNC_BUCKET = ""
        app.VERTEX_BUDGET_BUCKET = ""
        app.SYNC_LOCAL_DIR = ""
        st1, b1, _ = self._req("GET", "/health", ip="10.0.0.17")
        self.assertEqual(st1, 200)
        self.assertFalse(b1["sync_available"])

        with tempfile.TemporaryDirectory() as tmpdir:
            app.SYNC_LOCAL_DIR = tmpdir
            st2, b2, _ = self._req("GET", "/health", ip="10.0.0.17")
            self.assertEqual(st2, 200)
            self.assertTrue(b2["sync_available"])

    def test_8_session_log_synced_and_capped(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            app.SYNC_LOCAL_DIR = tmpdir
            sessions = [{"id": i, "ok": i} for i in range(35)] + ["bad-entry"]
            st_push, body_push, _ = self._req(
                "POST",
                "/sync/push",
                {"code": "SESSION-LOG-01", "state": {"exDone": 1, "sessionLog": sessions}},
                ip="10.0.0.18",
            )
            self.assertEqual(st_push, 200)
            self.assertTrue(body_push["ok"])

            st_pull, body_pull, _ = self._req(
                "POST",
                "/sync/pull",
                {"code": "SESSION-LOG-01"},
                ip="10.0.0.18",
            )
            self.assertEqual(st_pull, 200)
            pulled = body_pull["state"]["sessionLog"]
            self.assertEqual(len(pulled), 30)
            self.assertEqual(pulled[0]["id"], 0)
            self.assertEqual(pulled[-1]["id"], 29)

    def test_9_sync_plans_preserves_child_state_and_push_preserves_plans(self):
        with tempfile.TemporaryDirectory() as tmpdir:
            app.SYNC_LOCAL_DIR = tmpdir
            code = "EXAMS-PLAN-01"
            st1, b1, _ = self._req(
                "POST",
                "/sync/push",
                {"code": code, "device": "tablet", "state": {"exDone": 5, "exRight": 4}},
                ip="10.0.0.19",
            )
            self.assertEqual(st1, 200)
            orig_updated_at = b1["updatedAt"]

            bad_plan = {"id": "bad", "subject": "mates", "title": "Bad", "date": "12/12/2026", "exercises": []}
            plans = [
                {
                    "id": f"plan-{i}",
                    "subject": "MATES",
                    "title": f"Examen {i}",
                    "date": f"2026-12-{10 + i:02d}",
                    "topics": "sumas",
                    "createdAt": 1000 + i,
                    "exercises": [
                        {"q": f"2+{i}?", "a": str(2 + i), "tipo": "input"},
                        {"q": "   ", "a": "skip"},
                    ],
                }
                for i in range(9)
            ]

            st_bad, b_bad, _ = self._req(
                "POST",
                "/sync/plans",
                {"code": code, "examPlans": [bad_plan, plans[0]]},
                ip="10.0.0.19",
            )
            self.assertEqual(st_bad, 200)
            self.assertEqual(b_bad["count"], 1)

            st_plans, b_plans, _ = self._req(
                "POST",
                "/sync/plans",
                {"code": code, "examPlans": plans},
                ip="10.0.0.19",
            )
            self.assertEqual(st_plans, 200)
            self.assertTrue(b_plans["ok"])
            self.assertEqual(b_plans["count"], 8)
            plans_upd = b_plans["plansUpdatedAt"]
            self.assertGreater(plans_upd, 0)

            st_pull1, b_pull1, _ = self._req("POST", "/sync/pull", {"code": code}, ip="10.0.0.19")
            self.assertEqual(st_pull1, 200)
            self.assertEqual(b_pull1["updatedAt"], orig_updated_at)
            self.assertEqual(b_pull1["device"], "tablet")
            self.assertEqual(b_pull1["state"]["exDone"], 5)
            self.assertEqual(len(b_pull1["examPlans"]), 8)
            self.assertEqual(b_pull1["plansUpdatedAt"], plans_upd)
            self.assertTrue(all(p["id"] != "bad" for p in b_pull1["examPlans"]))
            self.assertEqual(len(b_pull1["examPlans"][0]["exercises"]), 1)
            self.assertTrue(b_pull1["examPlans"][0]["exercises"][0]["exam"])

            st2, b2, _ = self._req(
                "POST",
                "/sync/push",
                {
                    "code": code,
                    "device": "tablet",
                    "baseUpdatedAt": orig_updated_at,
                    "state": {
                        "exDone": 7,
                        "exRight": 6,
                        "examSrs": {"q1": {"box": 2}},
                        "examDailyDone": {"date": "2026-12-11", "count": 3},
                    },
                },
                ip="10.0.0.19",
            )
            self.assertEqual(st2, 200)

            st_pull2, b_pull2, _ = self._req("POST", "/sync/pull", {"code": code}, ip="10.0.0.19")
            self.assertEqual(st_pull2, 200)
            self.assertEqual(len(b_pull2["examPlans"]), 8)
            self.assertEqual(b_pull2["plansUpdatedAt"], plans_upd)
            self.assertEqual(b_pull2["state"]["examSrs"], {"q1": {"box": 2}})
            self.assertEqual(b_pull2["state"]["examDailyDone"], {"date": "2026-12-11", "count": 3})


if __name__ == "__main__":
    unittest.main(verbosity=2)
