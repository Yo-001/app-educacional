import http.client
import io
import json
import os
import sys
import tempfile
import threading
import unittest
import urllib.error
import urllib.request
from http.server import ThreadingHTTPServer
from pathlib import Path
from unittest import mock

REPO_ROOT = Path(__file__).resolve().parent
sys.path.insert(0, str(REPO_ROOT / "backend"))
import app  # noqa: E402


class _FakeGcsResponse:
    def __init__(self, data, status=200, headers=None):
        self._bio = io.BytesIO(data)
        self.status = status
        self.headers = headers or {"Content-Length": str(len(data))}

    def read(self, n=-1):
        return self._bio.read(n)

    def __enter__(self):
        return self

    def __exit__(self, *args):
        self._bio.close()


class VideoProxyTests(unittest.TestCase):
    def setUp(self):
        self._orig = {
            "VIDEO_LOCAL_DIR": app.VIDEO_LOCAL_DIR,
            "_tts_bucket": app._tts_bucket,
            "_gcp_access_token": app._gcp_access_token,
        }
        app._hits.clear()
        self._tmp = tempfile.TemporaryDirectory()
        self.srv = ThreadingHTTPServer(("127.0.0.1", 0), app.H)
        self.port = self.srv.server_address[1]
        self.thread = threading.Thread(target=self.srv.serve_forever, daemon=True)
        self.thread.start()

    def tearDown(self):
        self.srv.shutdown()
        self.srv.server_close()
        self.thread.join(timeout=2)
        self._tmp.cleanup()
        app.VIDEO_LOCAL_DIR = self._orig["VIDEO_LOCAL_DIR"]
        app._tts_bucket = self._orig["_tts_bucket"]
        app._gcp_access_token = self._orig["_gcp_access_token"]

    def _get(self, path, headers=None):
        conn = http.client.HTTPConnection("127.0.0.1", self.port, timeout=5)
        conn.request("GET", path, headers=headers or {})
        resp = conn.getresponse()
        body = resp.read()
        resp_headers = dict(resp.getheaders())
        conn.close()
        return resp.status, resp_headers, body

    def test_local_ogv_full_200(self):
        ogv_bytes = b"OggS\x00\x02dummy-ogv-stream-payload"
        Path(self._tmp.name, "mat-mult.ogv").write_bytes(ogv_bytes)
        app.VIDEO_LOCAL_DIR = self._tmp.name

        status, hdrs, body = self._get("/video/mat-mult.ogv")
        self.assertEqual(status, 200)
        self.assertEqual(hdrs.get("Content-Type"), "video/ogg")
        self.assertEqual(hdrs.get("Accept-Ranges"), "bytes")
        self.assertEqual(hdrs.get("Cache-Control"), "public, max-age=86400")
        self.assertEqual(body, ogv_bytes)

    def test_local_mp4_range_206(self):
        mp4_bytes = b"0123456789abcdefghijklmnopqrstuvwxyz"
        Path(self._tmp.name, "mat-mult.mp4").write_bytes(mp4_bytes)
        app.VIDEO_LOCAL_DIR = self._tmp.name

        status, hdrs, body = self._get("/video/mat-mult.mp4", headers={"Range": "bytes=0-9"})
        self.assertEqual(status, 206)
        self.assertEqual(hdrs.get("Content-Type"), "video/mp4")
        self.assertEqual(hdrs.get("Content-Range"), f"bytes 0-9/{len(mp4_bytes)}")
        self.assertEqual(hdrs.get("Content-Length"), "10")
        self.assertEqual(body, b"0123456789")

    def test_invalid_video_paths_return_404(self):
        app.VIDEO_LOCAL_DIR = self._tmp.name
        for bad_path in ("/video/../app.py", "/video/bad.exe"):
            status, _, _ = self._get(bad_path)
            self.assertEqual(status, 404, f"Expected 404 for {bad_path}")

    def test_gcs_proxy_200_and_404(self):
        app.VIDEO_LOCAL_DIR = ""
        app._tts_bucket = lambda: "fake-bucket"
        app._gcp_access_token = lambda: "fake-token"

        payload = b"OggS-gcs-video-bytes"
        with mock.patch.object(
            urllib.request,
            "urlopen",
            return_value=_FakeGcsResponse(
                payload,
                status=200,
                headers={"Content-Length": str(len(payload))},
            ),
        ) as mocked_open:
            status, hdrs, body = self._get("/video/mat-mult.ogv")
            self.assertEqual(status, 200)
            self.assertEqual(hdrs.get("Content-Type"), "video/ogg")
            self.assertEqual(hdrs.get("Accept-Ranges"), "bytes")
            self.assertEqual(body, payload)
            req = mocked_open.call_args[0][0]
            self.assertIn("videos%2Fmat-mult.ogv", req.full_url)
            self.assertEqual(req.headers.get("Authorization"), "Bearer fake-token")

        err_404 = urllib.error.HTTPError(
            url="https://storage.googleapis.com/x",
            code=404,
            msg="Not Found",
            hdrs={},
            fp=io.BytesIO(b""),
        )
        with mock.patch.object(urllib.request, "urlopen", side_effect=err_404):
            status, _, body = self._get("/video/missing-vid.mp4")
            self.assertEqual(status, 404)
            data = json.loads(body.decode("utf-8"))
            self.assertEqual(data.get("error"), "vídeo no encontrado")


if __name__ == "__main__":
    unittest.main()
