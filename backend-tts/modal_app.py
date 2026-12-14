"""Serviço TTS OmniVoice (perfil mia_amostra2) no Modal com GPU L4 + GPU snapshot.

Comandos de ativação:
    pip install modal
    modal setup
    modal volume put estudo-tts-voice content/audio/raw/ref_clip_clean.wav /ref_clip_clean.wav
    modal deploy backend-tts/modal_app.py
    gcloud run services update estudo-exames --region=europe-west1 --update-env-vars TTS_UPSTREAM_URL=https://<workspace>--estudo-tts-modal-omnivoicetts-serve.modal.run
"""
import hashlib
import hmac
import os
import re
import shutil
import subprocess
import tempfile
import threading

import modal

MODEL_DIR = "/app/model"
VOICE_REF_AUDIO = "/voice/ref_clip_clean.wav"
VOICE_PROMPT_CACHE_DIR = "/voice"
VOICE_REF_TEXT = "Y se pone el tutú y se pone a bailar como una bailarina."
TTS_NUM_STEP = 16
TTS_SPEED = 1.06
TTS_GUIDANCE = 2.0

_GL_WORD_RE = re.compile(
    r"\b(moi|ben|xenial|gañaches|moedas|tentalo|outra|imos|aló|acertaches|tesouro|non|limpo|feito|galego|auga|folla|follas|osíxeno|cal|cales|cantos|onde|verdadeiro|unha|dous|catro|árbores|raíz|talo|froito|semente|fungos|coñecemento|lingua)\b",
    re.IGNORECASE,
)
_GL_STEM_RE = re.compile(r"(unha|coñec)", re.IGNORECASE)
_EMOJI_RE = re.compile(
    "["
    "\U0001F300-\U0001FAFF"
    "\U00002600-\U000027BF"
    "\U0000FE00-\U0000FE0F"
    "\U0000200D"
    "]+",
    flags=re.UNICODE,
)


def _clean_str(s, n=400):
    return re.sub(r"\s+", " ", (s or "")).strip()[:n]


def _detect_tts_lang(text, default_lang="es"):
    """Detecta idioma para OmniVoice ('gl' ou 'es')."""
    s = text or ""
    if _GL_WORD_RE.search(s) or _GL_STEM_RE.search(s):
        return "gl"
    return default_lang if default_lang in ("gl", "es") else "es"


def _normalize_tts_text(text, lang="es"):
    """Normaliza texto para síntese TTS removendo emojis e expandindo símbolos."""
    s = _EMOJI_RE.sub("", text or "")
    s = s.replace("«", "").replace("»", "")
    s = s.replace("×", " por ").replace("÷", " entre ").replace("=", " igual a ").replace("→", ", ")
    plus_word = " máis " if lang == "gl" else " más "
    s = re.sub(r"(?<=\d)\s*\+\s*(?=\d)|\s+\+\s+", plus_word, s)
    s = re.sub(r"\s+([.!?,])", r"\1", s)
    s = re.sub(r"([.!?,¡¿])\1+", r"\1", s)
    return re.sub(r"\s+", " ", s).strip()


def _tts_cache_key(norm_text, lang):
    raw = "|".join([
        "v4_gpu_fp16",
        "amostra-2-entusiasmada",
        str(lang),
        str(VOICE_REF_TEXT),
        str(TTS_SPEED),
        str(TTS_GUIDANCE),
        str(TTS_NUM_STEP),
        str(True),
        str(True),
        norm_text,
    ])
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()


def trim_speech_padding(audio_tensor, sample_rate):
    """Remove generated edge silence before timing, retaining 50 ms of context."""
    import torch

    if audio_tensor.numel() == 0 or sample_rate <= 0:
        return audio_tensor
    envelope = audio_tensor.abs()
    if envelope.ndim > 1:
        envelope = envelope.amax(dim=tuple(range(envelope.ndim - 1)))
    voiced = torch.nonzero(envelope > 10 ** (-50.0 / 20.0))
    if voiced.numel() == 0:
        return audio_tensor
    margin = int(sample_rate * 0.05)
    start = max(0, int(voiced[0].item()) - margin)
    end = min(audio_tensor.shape[-1], int(voiced[-1].item()) + 1 + margin)
    return audio_tensor[..., start:end]


def apply_mastering(audio_tensor, sample_rate=24000):
    """Applies the broadcast pre-stage (highpass + gentle compression)."""
    import torch

    try:
        from pedalboard import Compressor, HighpassFilter, Pedalboard

        board = Pedalboard([
            HighpassFilter(cutoff_frequency_hz=60.0),
            Compressor(threshold_db=-15.0, ratio=1.5, attack_ms=2.0, release_ms=100.0),
        ])
        audio_np = audio_tensor.detach().cpu().to(torch.float32).numpy()
        was_1d = audio_np.ndim == 1
        if was_1d:
            audio_np = audio_np[None, :]
        effected = board(audio_np, sample_rate, reset=False)
        if was_1d:
            effected = effected[0]
        return torch.from_numpy(effected)
    except Exception:
        return audio_tensor


def normalize_audio(audio_tensor, target_dBFS=-2.0):
    """Peak-normalizes audio to target_dBFS when above -50 dBFS silence floor."""
    import torch

    if audio_tensor.numel() == 0:
        return audio_tensor
    max_val = torch.abs(audio_tensor).max()
    silence_floor = 10 ** (-50.0 / 20.0)
    if max_val > silence_floor:
        target_amp = 10 ** (target_dBFS / 20.0)
        audio_tensor = audio_tensor * (target_amp / max_val)
    return audio_tensor


app = modal.App("estudo-tts-modal")
voice_vol = modal.Volume.from_name("estudo-tts-voice", create_if_missing=True)

image = (
    modal.Image.debian_slim(python_version="3.11")
    .apt_install("ffmpeg", "libsndfile1", "git")
    .pip_install(
        "torch==2.8.0",
        "torchaudio==2.8.0",
        index_url="https://download.pytorch.org/whl/cu126",
    )
    .pip_install(
        "omnivoice==0.2.1",
        "pedalboard",
        "soundfile",
        "huggingface_hub",
        "fastapi[standard]",
    )
    .run_commands(
        'python -c "from huggingface_hub import snapshot_download; '
        "snapshot_download('k2-fsa/OmniVoice', local_dir='/app/model')\""
    )
    .env({
        "HF_HUB_OFFLINE": "1",
        "MODEL_DIR": "/app/model",
        "TORCH_COMPILE_DISABLE": "1",
        "TORCHDYNAMO_DISABLE": "1",
        "TORCHINDUCTOR_DISABLE": "1",
    })
)


@app.cls(
    image=image,
    gpu="L4",
    scaledown_window=60,
    min_containers=0,
    max_containers=1,
    enable_memory_snapshot=True,
    experimental_options={"enable_gpu_snapshot": True},
    volumes={"/voice": voice_vol},
)
class OmniVoiceTTS:
    @modal.enter(snap=True)
    def load(self):
        import torch
        from omnivoice import OmniVoice, VoiceClonePrompt

        self.device = "cuda" if torch.cuda.is_available() else "cpu"
        self.model = None
        self.prompt = None
        self.init_err = None
        self.gpu_lock = threading.Lock()
        self.cache_lock = threading.Lock()
        self.mem_cache = {}

        model_dir = os.environ.get("MODEL_DIR", MODEL_DIR)
        ref_audio = os.environ.get("VOICE_REF_AUDIO", VOICE_REF_AUDIO)
        ref_text = os.environ.get("VOICE_REF_TEXT", VOICE_REF_TEXT)
        prompt_dir = os.environ.get("VOICE_PROMPT_CACHE_DIR", VOICE_PROMPT_CACHE_DIR)

        try:
            dtype = torch.float16 if self.device == "cuda" else torch.float32
            self.model = OmniVoice.from_pretrained(model_dir, device_map=self.device, dtype=dtype)

            st = os.stat(ref_audio)
            raw = f"{ref_audio}|{st.st_size}|{int(st.st_mtime)}|{ref_text}"
            h = hashlib.sha1(raw.encode("utf-8")).hexdigest()[:16]
            os.makedirs(prompt_dir, exist_ok=True)
            pt_path = os.path.join(prompt_dir, f"mia_prompt_{h}.pt")

            loaded = None
            if os.path.isfile(pt_path):
                try:
                    loaded = VoiceClonePrompt.load(pt_path, map_location=self.device)
                except Exception:
                    loaded = None

            if loaded is None:
                loaded = self.model.create_voice_clone_prompt(
                    ref_audio=ref_audio,
                    ref_text=ref_text,
                )
                with tempfile.TemporaryDirectory() as td:
                    tmp_pt = os.path.join(td, f"mia_prompt_{h}.pt")
                    loaded.save(tmp_pt)
                    shutil.copyfile(tmp_pt, pt_path)
                try:
                    voice_vol.commit()
                except Exception:
                    pass

            self.prompt = loaded
        except Exception as exc:
            self.init_err = repr(exc)

    def _put_mem_cache(self, key, mp3_bytes):
        with self.cache_lock:
            if len(self.mem_cache) >= 400:
                self.mem_cache.clear()
            self.mem_cache[key] = mp3_bytes

    @modal.asgi_app()
    def serve(self):
        import soundfile
        import torch
        from fastapi import FastAPI, Header, Query
        from fastapi.responses import JSONResponse, Response

        web_app = FastAPI(title="estudo-tts-modal")
        upstream_token = os.environ.get("TTS_UPSTREAM_TOKEN", "").strip()
        num_step = int(os.environ.get("TTS_NUM_STEP", str(TTS_NUM_STEP)))
        speed = float(os.environ.get("TTS_SPEED", str(TTS_SPEED)))
        guidance = float(os.environ.get("TTS_GUIDANCE", str(TTS_GUIDANCE)))

        @web_app.get("/health")
        def health():
            return {
                "ok": True,
                "ready": self.model is not None and self.init_err is None,
                "error": self.init_err,
                "device": self.device,
                "tts_engine": "omnivoice",
                "profile": "amostra-2-entusiasmada",
            }

        @web_app.get("/tts")
        def tts(
            text: str = Query(default=""),
            authorization: str | None = Header(default=None),
        ):
            if upstream_token:
                expected = f"Bearer {upstream_token}"
                if not authorization or not hmac.compare_digest(authorization.strip(), expected):
                    return JSONResponse({"error": "no autorizado"}, status_code=401)

            cleaned = _clean_str(text, 400)
            if not cleaned:
                return JSONResponse({"error": "falta el texto"}, status_code=400)

            lang = _detect_tts_lang(cleaned)
            norm_text = _normalize_tts_text(cleaned, lang)
            if not norm_text:
                return JSONResponse({"error": "falta el texto"}, status_code=400)

            key = _tts_cache_key(norm_text, lang)
            with self.cache_lock:
                cached = self.mem_cache.get(key)
            if cached:
                return Response(
                    content=cached,
                    media_type="audio/mpeg",
                    headers={"Cache-Control": "public, max-age=604800"},
                )

            with self.gpu_lock:
                with self.cache_lock:
                    cached = self.mem_cache.get(key)
                if cached:
                    return Response(
                        content=cached,
                        media_type="audio/mpeg",
                        headers={"Cache-Control": "public, max-age=604800"},
                    )

                if self.init_err or self.model is None:
                    return JSONResponse(
                        {"error": "tts_unavailable", "detail": self.init_err},
                        status_code=502,
                    )

                try:
                    with torch.inference_mode():
                        audio = self.model.generate(
                            text=norm_text,
                            language=lang,
                            speed=speed,
                            guidance_scale=guidance,
                            num_step=num_step,
                            denoise=True,
                            postprocess_output=True,
                            voice_clone_prompt=self.prompt,
                        )[0]
                    audio = torch.as_tensor(audio, dtype=torch.float32).detach().cpu()

                    sr = int(getattr(self.model, "sampling_rate", 24000))
                    audio = trim_speech_padding(audio, sr)
                    audio = apply_mastering(audio, sr)
                    audio = normalize_audio(audio, target_dBFS=-2.0)

                    audio_np = audio.detach().cpu().to(torch.float32).numpy()
                    if audio_np.ndim == 2:
                        audio_np = audio_np.T

                    with tempfile.TemporaryDirectory() as td:
                        wav_tmp = os.path.join(td, "out.wav")
                        mp3_tmp = os.path.join(td, "out.mp3")
                        soundfile.write(wav_tmp, audio_np, sr, subtype="PCM_16")
                        res = subprocess.run(
                            [
                                "ffmpeg",
                                "-y",
                                "-i",
                                wav_tmp,
                                "-codec:a",
                                "libmp3lame",
                                "-qscale:a",
                                "2",
                                mp3_tmp,
                            ],
                            stdout=subprocess.DEVNULL,
                            stderr=subprocess.PIPE,
                            timeout=60,
                        )
                        if res.returncode != 0 or not os.path.isfile(mp3_tmp):
                            err_msg = (res.stderr or b"").decode("utf-8", "ignore")[:200]
                            raise RuntimeError("ffmpeg failed: " + err_msg)
                        with open(mp3_tmp, "rb") as f:
                            mp3_bytes = f.read()
                except Exception as exc:
                    return JSONResponse(
                        {"error": "tts_unavailable", "detail": repr(exc)},
                        status_code=502,
                    )

            self._put_mem_cache(key, mp3_bytes)
            return Response(
                content=mp3_bytes,
                media_type="audio/mpeg",
                headers={"Cache-Control": "public, max-age=604800"},
            )

        return web_app
