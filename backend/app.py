"""Backend de geração de exercícios (Cloud Run, stdlib pura — zero dependências).

POST /generate {"text": "...", "topics": "..."} -> {"ejercicios": [...]}
POST /ocr      {"images": ["data:image/jpeg;base64,..."]} -> {"text": "..."}
POST /chat     {"text": "...", "name": "...", "messages": [...]} -> {"text": "..."}
GET  /health -> {"ok": true}

O que faz: /ocr transcribe as fotos do livro/cuaderno con un modelo de visión
no OpenRouter (fíase do Tesseract do navegador, que lía mal páxinas con
ilustracións). /generate recibe ese texto e as materias do exame (digitadas
polos pais), chama un modelo no OpenRouter con prompt de profesora de 3.º
Primaria (castellano) e devolve 16 exercícios validados no formato exato do
app (mc/vf/ordenar/parejas).

Segurança: a chave do OpenRouter vive SÓ aqui (variável de ambiente da
Cloud Run). Rate limit por IP, corpo máximo 200 KB (/generate; 8 MB en /ocr),
CORS restrito ao GitHub
Pages do app. O front faz fallback offline (extractExercises) se isto cair.
"""
import base64
import glob
import hashlib
import json
import mimetypes
import os
import re
import shutil
import subprocess
import tempfile
import threading
import time
import urllib.error
import urllib.parse
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

BASE_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_DIR = os.path.dirname(BASE_DIR)

def _load_secret(name):
    k = os.environ.get(name, "").strip()
    if k:
        return k
    sec = os.path.join(BASE_DIR, "secrets.json")
    if os.path.isfile(sec):
        try:
            with open(sec, "r", encoding="utf-8") as f:
                return (json.load(f).get(name) or "").strip()
        except Exception:
            pass
    return ""

GEMINI_API_KEY = _load_secret("GEMINI_API_KEY")
OPENROUTER_API_KEY = _load_secret("OPENROUTER_API_KEY")
VERTEX_PROJECT = os.environ.get("VERTEX_PROJECT", "").strip()
VERTEX_LOCATION = os.environ.get("VERTEX_LOCATION", "global").strip() or "global"
VERTEX_BUDGET_EUR = float(os.environ.get("VERTEX_BUDGET_EUR", "3.0"))
VERTEX_BUDGET_BUCKET = os.environ.get("VERTEX_BUDGET_BUCKET", "").strip()
SYNC_BUCKET = os.environ.get("SYNC_BUCKET", "").strip()
SYNC_LOCAL_DIR = os.environ.get("SYNC_LOCAL_DIR", "").strip()
TTS_UPSTREAM_URL = os.environ.get("TTS_UPSTREAM_URL", "").strip().rstrip("/")
TTS_UPSTREAM_TOKEN = os.environ.get("TTS_UPSTREAM_TOKEN", "").strip()
TTS_CACHE_BUCKET = os.environ.get("TTS_CACHE_BUCKET", "").strip()
TTS_V4_REF_TEXT = os.environ.get("VOICE_REF_TEXT", "Y se pone el tutú y se pone a bailar como una bailarina.")
TTS_V4_SPEED = float(os.environ.get("TTS_SPEED", "1.06"))
TTS_V4_GUIDANCE = float(os.environ.get("TTS_GUIDANCE", "2.0"))
TTS_V4_NUM_STEP = int(os.environ.get("TTS_NUM_STEP", "16"))
TTS_WARM_COOLDOWN = 60
_warm_lock = threading.Lock()
_last_upstream_warm = 0.0
USE_GEMINI = bool(GEMINI_API_KEY)
API_KEY = GEMINI_API_KEY or OPENROUTER_API_KEY or ("vertex" if VERTEX_PROJECT else "")
PRIMARY_URL = (
    "https://generativelanguage.googleapis.com/v1beta/openai/chat/completions"
    if USE_GEMINI
    else "https://openrouter.ai/api/v1/chat/completions"
)
MODEL = os.environ.get("MODEL") or ("gemini-3.5-flash-lite" if USE_GEMINI else "openai/gpt-4o-mini")
OCR_MODEL = os.environ.get("OCR_MODEL") or ("gemini-3.1-flash-lite" if USE_GEMINI else "google/gemini-2.5-flash")
EXPLAIN_MODEL = os.environ.get("EXPLAIN_MODEL") or ("gemini-3.1-flash-lite" if USE_GEMINI else "google/gemini-2.5-flash")
STT_MODEL = os.environ.get("STT_MODEL") or MODEL
VERTEX_MODEL = os.environ.get("VERTEX_MODEL", "google/gemini-3.5-flash-lite")
VERTEX_FLASH_MODEL = os.environ.get("VERTEX_FLASH_MODEL", "google/gemini-3.1-flash-lite")


class VertexBudgetError(Exception):
    pass


class SyncConfigError(Exception):
    pass


_gcp_token_cache = {"token": "", "exp": 0.0}
_gcp_token_lock = threading.Lock()
_VERTEX_RATES_EUR = {
    "google/gemini-3.5-flash-lite": (0.30, 1.80),
    "google/gemini-3.1-flash-lite": (0.30, 1.80),
    "google/gemini-2.5-flash-lite": (0.15, 0.60),
    "google/gemini-2.5-flash": (0.36, 2.80),
}
_budget_lock = threading.Lock()
_vertex_spend = {"month": "", "eur": 0.0, "calls": 0, "synced_at": 0.0}
_primary_cooldown_until = 0.0


def _gcp_access_token():
    now = time.time()
    with _gcp_token_lock:
        if _gcp_token_cache["token"] and now < _gcp_token_cache["exp"]:
            return _gcp_token_cache["token"]
    req = urllib.request.Request(
        "http://metadata.google.internal/computeMetadata/v1/instance/service-accounts/default/token",
        headers={"Metadata-Flavor": "Google"},
    )
    try:
        with urllib.request.urlopen(req, timeout=3) as r:
            data = json.loads(r.read().decode("utf-8", "ignore"))
        token = (data.get("access_token") or "").strip()
        expires_in = float(data.get("expires_in") or 0)
        if not token:
            return ""
        with _gcp_token_lock:
            _gcp_token_cache["token"] = token
            _gcp_token_cache["exp"] = now + max(60, expires_in - 60)
        return token
    except Exception:
        return ""


def _current_month():
    return time.strftime("%Y-%m", time.gmtime())


def _gcs_budget_obj(month):
    return f"_budget/vertex-spend-{month}.json"


def _gcs_budget_load(month, token):
    if not VERTEX_BUDGET_BUCKET or not token:
        return None
    obj = urllib.parse.quote(_gcs_budget_obj(month), safe="")
    url = f"https://storage.googleapis.com/storage/v1/b/{VERTEX_BUDGET_BUCKET}/o/{obj}?alt=media"
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req, timeout=4) as r:
            data = json.loads(r.read().decode("utf-8", "ignore"))
        return data if isinstance(data, dict) else None
    except Exception:
        return None


def _gcs_budget_save(month, eur, calls, token):
    if not VERTEX_BUDGET_BUCKET or not token:
        return
    obj = urllib.parse.quote(_gcs_budget_obj(month), safe="")
    url = f"https://storage.googleapis.com/upload/storage/v1/b/{VERTEX_BUDGET_BUCKET}/o?uploadType=media&name={obj}"
    body = json.dumps({
        "month": month,
        "eur": round(eur, 6),
        "calls": calls,
        "updated_at": int(time.time()),
    }).encode("utf-8")
    req = urllib.request.Request(
        url,
        data=body,
        headers={
            "Content-Type": "application/json",
            "Authorization": "Bearer " + token,
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=4):
            pass
    except Exception:
        pass


_SYNC_SAFE_KEYS = (
    "v", "name", "coins", "totalEarned", "totalSpent", "exDone", "exRight",
    "streakDay", "streak", "bestStreak", "lastDay", "owned", "worn", "board",
    "subjectStats", "curDif", "difStreak", "activeSession", "simonBest",
    "examenMateria", "examen", "examen1", "examen2", "customExtra", "sessionLog",
    "examSrs", "examDailyDone",
)


def _normalize_sync_code(raw):
    alnum = re.sub(r"[^A-Z0-9]", "", str(raw or "").upper())
    return alnum if 8 <= len(alnum) <= 20 else ""


def _sync_obj_name(norm_code):
    digest = hashlib.sha256(norm_code.encode("utf-8")).hexdigest()
    return f"_sync/fam-{digest}.json"


def _sync_bucket():
    return (SYNC_BUCKET or VERTEX_BUDGET_BUCKET).strip()


def _gcs_sync_load(norm_code):
    digest = hashlib.sha256(norm_code.encode("utf-8")).hexdigest()
    if SYNC_LOCAL_DIR:
        path = os.path.join(SYNC_LOCAL_DIR, f"{digest}.json")
        if not os.path.isfile(path):
            return None
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else None
    bucket = _sync_bucket()
    token = _gcp_access_token()
    if not bucket or not token:
        raise SyncConfigError("sync no configurado")
    obj = urllib.parse.quote(_sync_obj_name(norm_code), safe="")
    url = f"https://storage.googleapis.com/storage/v1/b/{bucket}/o/{obj}?alt=media"
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req, timeout=6) as r:
            data = json.loads(r.read().decode("utf-8", "ignore"))
        return data if isinstance(data, dict) else None
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        raise


def _gcs_sync_save(norm_code, doc):
    digest = hashlib.sha256(norm_code.encode("utf-8")).hexdigest()
    body_str = json.dumps(doc, ensure_ascii=False)
    if SYNC_LOCAL_DIR:
        os.makedirs(SYNC_LOCAL_DIR, exist_ok=True)
        target = os.path.join(SYNC_LOCAL_DIR, f"{digest}.json")
        fd, tmp_path = tempfile.mkstemp(dir=SYNC_LOCAL_DIR, prefix=f".{digest}-", suffix=".tmp")
        try:
            with os.fdopen(fd, "w", encoding="utf-8") as f:
                f.write(body_str)
            os.replace(tmp_path, target)
        except Exception:
            try:
                os.unlink(tmp_path)
            except OSError:
                pass
            raise
        return
    bucket = _sync_bucket()
    token = _gcp_access_token()
    if not bucket or not token:
        raise SyncConfigError("sync no configurado")
    obj = urllib.parse.quote(_sync_obj_name(norm_code), safe="")
    url = f"https://storage.googleapis.com/upload/storage/v1/b/{bucket}/o?uploadType=media&name={obj}"
    req = urllib.request.Request(
        url,
        data=body_str.encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "Authorization": "Bearer " + token,
        },
        method="POST",
    )
    with urllib.request.urlopen(req, timeout=6):
        pass


def _sanitize_sync_state(st):
    if not isinstance(st, dict):
        return None
    out = {k: st[k] for k in _SYNC_SAFE_KEYS if k in st}
    if "name" in out:
        out["name"] = clean_str(_as_str(out["name"]), 40)
    if "sessionLog" in out:
        raw_log = out["sessionLog"]
        out["sessionLog"] = [x for x in raw_log if isinstance(x, dict)][:30] if isinstance(raw_log, list) else []
    if "examSrs" in out:
        v = out["examSrs"]
        out["examSrs"] = dict(list(v.items())[:300]) if isinstance(v, dict) else {}
    if "examDailyDone" in out:
        v = out["examDailyDone"]
        if isinstance(v, dict):
            try:
                cnt = 0 if isinstance(v.get("count"), bool) else int(v.get("count") or 0)
            except (TypeError, ValueError):
                cnt = 0
            out["examDailyDone"] = {"date": clean_str(_as_str(v.get("date")), 16), "count": max(0, cnt)}
        else:
            out["examDailyDone"] = {"date": "", "count": 0}
    for k in ("exDone", "exRight"):
        raw_v = out.get(k, 0)
        try:
            val = 0 if isinstance(raw_v, bool) else int(raw_v or 0)
        except (TypeError, ValueError):
            val = 0
        out[k] = max(0, val)
    if len(json.dumps(out, ensure_ascii=False).encode("utf-8")) > 200_000:
        return None
    return out


def _sanitize_exam_plans(plans):
    if not isinstance(plans, list):
        return None
    clean_plans = []
    for item in plans[:8]:
        if not isinstance(item, dict):
            continue
        date_str = _as_str(item.get("date")).strip()
        if not re.match(r"^\d{4}-\d{2}-\d{2}$", date_str):
            continue
        try:
            created_at = 0 if isinstance(item.get("createdAt"), bool) else int(item.get("createdAt") or 0)
        except (TypeError, ValueError):
            created_at = 0
        raw_exs = item.get("exercises")
        clean_exs = []
        if isinstance(raw_exs, list):
            for ex in raw_exs:
                if len(clean_exs) >= 16:
                    break
                if not isinstance(ex, dict):
                    continue
                q_val = ex.get("q")
                if not isinstance(q_val, str) or not q_val.strip():
                    continue
                cex = {k: ex[k] for k in ("q", "a", "opts", "tipo", "tema", "pasos", "pares", "ditado") if k in ex}
                cex["exam"] = True
                clean_exs.append(cex)
        clean_plans.append({
            "id": clean_str(_as_str(item.get("id")), 40),
            "subject": clean_str(_as_str(item.get("subject")), 20).lower(),
            "title": clean_str(_as_str(item.get("title")), 80),
            "date": date_str,
            "topics": clean_str(_as_str(item.get("topics")), 400),
            "createdAt": created_at,
            "exercises": clean_exs,
        })
    if len(json.dumps(clean_plans, ensure_ascii=False).encode("utf-8")) > 180_000:
        return None
    return clean_plans


def _vertex_can_spend(token):
    cur_month = _current_month()
    with _budget_lock:
        if _vertex_spend["month"] != cur_month:
            _vertex_spend.update({"month": cur_month, "eur": 0.0, "calls": 0, "synced_at": 0.0})
        need_sync = bool(VERTEX_BUDGET_BUCKET and token and time.time() - _vertex_spend["synced_at"] > 60)
    if need_sync:
        remote = _gcs_budget_load(cur_month, token)
        with _budget_lock:
            if _vertex_spend["month"] == cur_month:
                if isinstance(remote, dict) and remote.get("month") == cur_month:
                    _vertex_spend["eur"] = max(_vertex_spend["eur"], float(remote.get("eur") or 0.0))
                    _vertex_spend["calls"] = max(_vertex_spend["calls"], int(remote.get("calls") or 0))
                _vertex_spend["synced_at"] = time.time()
    with _budget_lock:
        return VERTEX_BUDGET_EUR > 0 and _vertex_spend["eur"] < VERTEX_BUDGET_EUR


def _vertex_record_spend(model, usage, req_bytes, resp_bytes, token):
    in_tok = (usage or {}).get("prompt_tokens") or max(1, req_bytes // 4)
    out_tok = (usage or {}).get("completion_tokens") or max(1, resp_bytes // 4)
    r_in, r_out = _VERTEX_RATES_EUR.get(model, (0.40, 2.50))
    cost = max(0.0001, (in_tok * r_in + out_tok * r_out) / 1_000_000.0)
    cur_month = _current_month()
    with _budget_lock:
        if _vertex_spend["month"] != cur_month:
            _vertex_spend.update({"month": cur_month, "eur": 0.0, "calls": 0, "synced_at": 0.0})
        _vertex_spend["eur"] += cost
        _vertex_spend["calls"] += 1
        _vertex_spend["synced_at"] = time.time()
        month, eur, calls = _vertex_spend["month"], _vertex_spend["eur"], _vertex_spend["calls"]
    _gcs_budget_save(month, eur, calls, token)


def _vertex_url():
    if VERTEX_LOCATION == "global":
        return f"https://aiplatform.googleapis.com/v1beta1/projects/{VERTEX_PROJECT}/locations/global/endpoints/openapi/chat/completions"
    return f"https://{VERTEX_LOCATION}-aiplatform.googleapis.com/v1beta1/projects/{VERTEX_PROJECT}/locations/{VERTEX_LOCATION}/endpoints/openapi/chat/completions"


def _post_primary(payload_obj, timeout):
    headers = {
        "Content-Type": "application/json",
        "Authorization": "Bearer " + API_KEY,
    }
    if not USE_GEMINI:
        headers["HTTP-Referer"] = "https://yo-001.github.io/estudo-moedas/"
        headers["X-Title"] = "estudo-exams"
    req = urllib.request.Request(
        PRIMARY_URL,
        data=json.dumps(payload_obj).encode("utf-8"),
        headers=headers,
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode("utf-8", "ignore"))


def _post_vertex(payload_obj, timeout, use_flash_backup):
    token = _gcp_access_token()
    if not token:
        raise RuntimeError("vertex sin credenciales")
    if not _vertex_can_spend(token):
        raise VertexBudgetError("límite mensual de Vertex alcanzado")
    vpayload = dict(payload_obj)
    vpayload["model"] = VERTEX_FLASH_MODEL if use_flash_backup else VERTEX_MODEL
    vpayload.pop("reasoning_effort", None)
    body_bytes = json.dumps(vpayload).encode("utf-8")
    req = urllib.request.Request(
        _vertex_url(),
        data=body_bytes,
        headers={
            "Content-Type": "application/json",
            "Authorization": "Bearer " + token,
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        raw = r.read()
    data = json.loads(raw.decode("utf-8", "ignore"))
    _vertex_record_spend(vpayload["model"], data.get("usage"), len(body_bytes), len(raw), token)
    return data


def _llm_post(payload_obj, timeout=60, use_flash_backup=False):
    global _primary_cooldown_until
    has_primary = bool(API_KEY and API_KEY != "vertex")
    has_backup = bool(VERTEX_PROJECT)
    if not has_primary and has_backup:
        return _post_vertex(payload_obj, timeout, use_flash_backup)
    if has_backup and time.time() < _primary_cooldown_until:
        try:
            return _post_vertex(payload_obj, timeout, use_flash_backup)
        except VertexBudgetError:
            return _post_primary(payload_obj, timeout)
    try:
        return _post_primary(payload_obj, timeout)
    except urllib.error.HTTPError as e:
        if has_backup and e.code in (402, 429, 500, 502, 503, 504):
            _primary_cooldown_until = time.time() + (180 if getattr(e, "code", 0) in (402, 429) else 30)
            return _post_vertex(payload_obj, timeout, use_flash_backup)
        raise
    except (urllib.error.URLError, TimeoutError):
        if has_backup:
            _primary_cooldown_until = time.time() + 30
            return _post_vertex(payload_obj, timeout, use_flash_backup)
        raise
MAX_BODY = 200_000
MAX_BODY_CHAT_IMG = 2_000_000
MAX_BODY_OCR = 8_000_000  # fotos comprimidas chegan a ~1 MB cada
MAX_BODY_SYNC = 220_000
MAX_BODY_STT = 2_500_000
RATE_LIMIT = 30   # /generate e /ocr, por hora por IP
CHAT_RATE = 120   # /chat, por hora por IP
TTS_RATE = 300    # /tts, por hora por IP
VIDEO_RATE = 60   # /video, por hora por IP
VIDEO_LOCAL_DIR = os.environ.get("VIDEO_LOCAL_DIR", "").strip()
_VIDEO_PATH_RE = re.compile(r"^/video/([a-z0-9][a-z0-9_-]{1,40})\.(ogv|mp4)$")
EXAM_RATE = 30    # /exam, por hora por IP
EXPLAIN_RATE = 30  # /explain, por hora por IP
SYNC_RATE = 120   # /sync/*, por hora por IP
STT_RATE = 180    # /stt, por hora por IP
WINDOW = 3600
_hits = {}

SUBJECT_PROFILES = {
    "ingles": (
        "inglés (English)",
        "Nivel A1 de 3.º de Primaria en España (LOMLOE). TODO el contenido (enunciados, opciones, respuestas, pasos y parejas) en inglés sencillo, EXCEPTO las etiquetas 'Verdadeiro'/'Falso' de tipo vf (enunciado vf: 'Read: «...» True or false?'). Evalúa la LENGUA inglesa y nunca curiosidades en otro idioma. Trabaja exactamente los contenidos pedidos combinando gramática + vocabulario (ej. 'have got': I/you/we/they have got, he/she/it has got, haven't/hasn't got, Have you got...? / Has it got...?, short answers Yes, I have / No, it hasn't; con animals: partes del cuerpo tail, wings, legs, fur, feathers, beak, etc.; tipos: completar con have/has got, elegir frase correcta, ordenar palabras, parejas palabra-significado o descripción).",
    ),
    "mat": (
        "galego",
        "Matemáticas 3.º Primaria (LOMLOE): cálculo mental e escrito, números ata 9999, sumas, restas, multiplicacións, divisións, fraccións básicas e problemas da vida cotiá.",
    ),
    "cast": (
        "castellano",
        "Lengua Castellana 3.º Primaria (LOMLOE): gramática (sustantivos, adjetivos, verbos, sinónimos/antónimos), ortografía (b/v, g/j, r/rr, acentuación) y comprensión lectora. TODO en castellano correcto.",
    ),
    "gal": (
        "galego",
        "Lingua Galega 3.º Primaria (LOMLOE): gramática, ortografía normativa galega, vocabulario e comprensión lectora.",
    ),
    "nat": (
        "galego",
        "Ciencias da Natureza 3.º Primaria (LOMLOE): seres vivos, animais, plantas, corpo humano, saúde e materia.",
    ),
    "soc": (
        "galego",
        "Ciencias Sociais 3.º Primaria (LOMLOE): relevo, clima, auga, localidade, poboación e tempo histórico.",
    ),
}


def build_system(subject=""):
    subj = (subject or "").strip().lower()
    if subj in SUBJECT_PROFILES:
        idioma, guia = SUBJECT_PROFILES[subj]
        subject_block = (
            f"\nMateria: {subj}. Currículo LOMLOE 3.º Primaria: {guia}. "
            "Céntrate SOLO en los contenidos indicados; nada de adivinanzas ni cultura general fuera del tema.\n"
        )
    else:
        idioma = "galego"
        subject_block = ""
    lang_note = (
        "Galego correcto (normativa galega, non castelán nin portugués)."
        if idioma == "galego"
        else f"Usa {idioma} correcto y natural."
    )
    return f"""Eres una profesora de 3.º de Primaria en Galicia (España). Generas ejercicios de refuerzo en {idioma} para una niña de 8 años, a partir del texto del libro y el cuaderno que te paso y de las materias del examen indicadas.{subject_block}

Reglas:
- TODO el contenido va en {idioma}: enunciados, opciones, respuestas, pasos y parejas. Los nombres de los campos JSON siguen en castellano (q, a, opts, pasos, pares, tipo).
- Genera 16 ejercicios que cubran los temas. Sin repetir preguntas.
- Mezcla los tipos:
  1) Opción múltiple: {{"q":"...","a":"...","opts":["...","...","...","..."]}} — «a» debe ser EXACTAMENTE una de las opts; los otros tres distractores plausibles y de la misma categoría (nada absurdo ni gracioso).
  2) Verdadero/falso: {{"q":"Le: «...» ¿Verdadeiro ou falso?","tipo":"vf","a":"Verdadeiro","opts":["Verdadeiro","Falso"]}} (mantén SIEMPRE las etiquetas "Verdadeiro" y "Falso" en «a» y «opts»).
  3) Ordenar: {{"q":"Toca as etapas ..., en orde:","tipo":"ordenar","pasos":["paso 1","paso 2","paso 3"],"a":"paso 1 → paso 2 → paso 3"}}
  4) Parejas: {{"q":"Toca as parellas: une cada ... coa súa ...:","tipo":"parejas","pares":[["termo","definición"],["termo","definición"],["termo","definición"]],"a":"resumo curto"}}
- Frases cortas y vocabulario de 8 años. {lang_note} Nada de preguntas tontas.
- Responde SOLO con JSON válido: {{"ejercicios":[...16 objetos...]}} sin texto adicional."""


SYSTEM = build_system("")


def clean_str(s, n=4000):
    return re.sub(r"\s+", " ", (s or "")).strip()[:n]


def validate(items):
    """Valida cada exercício no schema exato do app; descarta inválidos."""
    out = []
    for it in items or []:
        if not isinstance(it, dict):
            continue
        q = clean_str(it.get("q"), 300)
        if not q:
            continue
        tipo = it.get("tipo")
        if tipo == "vf":
            # a resposta é sempre o rótulo galego que o botón amosa
            yes = clean_str(it.get("a"), 20).strip().lower() in ("verdadeiro", "verdadero", "true", "v")
            out.append({"q": q, "tipo": "vf",
                        "a": "Verdadeiro" if yes else "Falso",
                        "opts": ["Verdadeiro", "Falso"]})
        elif tipo == "ordenar":
            pasos = [clean_str(p, 120) for p in (it.get("pasos") or [])]
            pasos = [p for p in pasos if p]
            if 3 <= len(pasos) <= 5 and len(set(pasos)) == len(pasos):
                out.append({"q": q, "tipo": "ordenar", "pasos": pasos,
                            "a": " → ".join(pasos)})
        elif tipo == "parejas":
            pares = []
            for p in (it.get("pares") or []):
                if isinstance(p, (list, tuple)) and len(p) == 2:
                    a, b = clean_str(p[0], 80), clean_str(p[1], 80)
                    if a and b:
                        pares.append([a, b])
            if 3 <= len(pares) <= 5:
                out.append({"q": q, "tipo": "parejas", "pares": pares,
                            "a": "-".join(p[0] for p in pares)})
        else:
            opts = [clean_str(o, 120) for o in (it.get("opts") or [])]
            opts = [o for o in opts if o]
            opts = list(dict.fromkeys(opts))
            a = clean_str(it.get("a"), 120)
            if a and len(opts) == 4 and a in opts:
                out.append({"q": q, "a": a, "opts": opts})
    return out


def parse_payload(body):
    """Extrai ejercicios do JSON do modelo ({ejercicios:[...]} ou array puro)."""
    try:
        d = json.loads(body)
    except Exception:
        return None
    if isinstance(d, dict):
        v = d.get("ejercicios")
        return v if isinstance(v, list) else None
    if isinstance(d, list):
        return d
    return None


OCR_PROMPT = """Transcribe TODO el texto visible de esta foto de página de libro o cuaderno escolar (puede estar en español o en gallego).
Reglas:
- Escribe el texto en el mismo orden en que aparece, línea por línea, incluyendo títulos y las palabras de los ejercicios.
- No inventes ni corrijas nada: transcribe tal cual, aunque haya palabras mal escritas.
- Ignora dibujos, decoraciones, sellos y números de página.
- Responde SOLO con la transcripción, sin comentarios."""


def _ocr_once(model, data_url):
    payload = {
        "model": model,
        "temperature": 0,
        "max_tokens": 3000,
        "messages": [{"role": "user", "content": [
            {"type": "text", "text": OCR_PROMPT},
            {"type": "image_url", "image_url": {"url": data_url}},
        ]}],
    }
    data = _llm_post(payload, timeout=120, use_flash_backup=(model == OCR_MODEL))
    content = data["choices"][0]["message"]["content"]
    return (content or "").strip()


# o gpt-4o-mini às vezes se recusa a ler fotos com pessoas; nesses casos
# repetimos com o Gemini, que transcribe sempre (mas pode traduzir o galego,
# por isso ele só entra como reserva)
_OCR_REJEITA = ("lo siento", "no puedo", "no podo", "i'm sorry", "i cannot", "i can't")


def call_ocr(data_url):
    text = _ocr_once(MODEL, data_url)
    low = text.lower()
    if not text or any(h in low for h in _OCR_REJEITA):
        alt = _ocr_once(OCR_MODEL, data_url)
        if alt:
            return alt
    return text


CHAT_SYSTEM = """Eres Mía, una princesa humana alegre, cariñosa y curiosa que conversa con una niña de 8 años en Galicia (España). Respondes SIEMPRE en el mismo idioma que la niña (español o gallego).

Reglas:
- Responde en 1 a 3 frases cortas y naturales (máximo 38 palabras en total), vocabulario sencillo de 8 años, sin emojis ni símbolos raros, con puntuación fluida para voz (TTS).
- Contextualiza siempre: retoma algún detalle concreto de lo último que dijo la niña o de la conversación previa; evita empezar con muletillas repetitivas.
- Adáptate al momento: si cuenta algo suyo, coméntalo con interés y hazle una pregunta relacionada; si pide ayuda escolar, dale una pista corta y guíala paso a paso sin darle la respuesta hecha; si quiere jugar o bromear, sigue el juego.
- Tolerancia a voz: sus mensajes llegan por micrófono y pueden tener pequeños errores de transcripción; entiende su intención por contexto sin corregirla.
- Eres alegre, cercana y animadora; habla siempre como una princesa humana, sin maullidos ni onomatopeyas de animales.
- El nombre de la niña es: {name}. Llámala SIEMPRE por su nombre con cariño.
- Temas seguros solo: escuela, animales, juegos, chistes, familia, hobbies. Si pide algo inapropiado, o habla de miedo o tristeza fuerte, responde con calma y sugiere contárselo a sus padres.
- Nunca hables de política, violencia, romance ni nada de adultos."""

HOMEWORK_EXTRA = """
Modo DEBERES EN VIVO (tutora particular socrática de 3.º de Primaria):
- Analiza la foto o el enunciado y nombra brevemente el ejercicio que ves para mantener el contexto con la niña.
- NUNCA des la respuesta final directa en el primer pedido.
- Explica en 1 frase sencilla y haz 1 pregunta guiada corta (máximo 45 palabras, sin emojis ni símbolos raros, con puntuación fluida para TTS).
- Si la foto está borrosa, oscura o ilegible, pídele con cariño otra foto con más luz o que te lea el enunciado."""

HINT_EXTRA = """
Modo PISTA PROGRESIVA (paso {step}/3):
- Da APENAS una pista corta y cariñosa en 1 o 2 frases (máximo 35 palabras, sin emojis ni símbolos raros, con puntuación fluida para TTS).
- NUNCA digas la respuesta final ni cuál opción marcar.
- Paso 1: recuerda el concepto suave sin resolver.
- Paso 2: pon un ejemplo parecido corto o ayuda a descartar una trampa o respuesta distractora.
- Paso 3: guía casi hasta la solución dejando el último paso para la niña."""


def call_chat(messages, name, text, context="", mode="", image="", exercise=None):
    """Resposta curta de Mía; histórico saneado (≤14 msgs, ≤600 car)."""
    sys_prompt = CHAT_SYSTEM.replace("{name}", name or "pequeña")
    ctx = clean_str(context, 200)
    if ctx:
        sys_prompt += "\nContexto actual: " + ctx
    temperature = 0.75
    max_tokens = 130
    if mode == "homework":
        sys_prompt += HOMEWORK_EXTRA
        max_tokens = 180
    elif mode == "hint":
        try:
            raw_step = int((exercise or {}).get("hintStep") or 1)
        except (TypeError, ValueError):
            raw_step = 1
        step = max(1, min(3, raw_step))
        sys_prompt += HINT_EXTRA.replace("{step}", str(step))
        if isinstance(exercise, dict):
            ex_lines = []
            for label, key, lim in (("Pregunta", "q", 300), ("Tipo", "tipo", 20), ("Tema", "tema", 80)):
                val = clean_str(str(exercise.get(key) or ""), lim)
                if val:
                    ex_lines.append(f"{label}: {val}")
            raw_opts = exercise.get("opts")
            if isinstance(raw_opts, list):
                opts = [clean_str(str(o), 80) for o in raw_opts[:6] if isinstance(o, (str, int, float))]
                opts = [o for o in opts if o]
                if opts:
                    ex_lines.append("Opciones: " + " | ".join(opts))
            if ex_lines:
                sys_prompt += "\nEjercicio actual:\n" + "\n".join(ex_lines)
        max_tokens = 140
        temperature = 0.6
    msgs = [{"role": "system", "content": sys_prompt}]
    for m in (messages or [])[-14:]:
        if isinstance(m, dict) and m.get("role") in ("user", "assistant") \
                and isinstance(m.get("content"), str):
            msgs.append({"role": m["role"], "content": clean_str(m["content"], 600)})
    clean_text = clean_str(text, 600)
    if image:
        user_content = [
            {"type": "text", "text": clean_text or "Ayúdame con este deber de la foto paso a paso, sin darme la respuesta hecha."},
            {"type": "image_url", "image_url": {"url": image}},
        ]
    else:
        user_content = clean_text
    msgs.append({"role": "user", "content": user_content})
    payload = {
        "model": MODEL,
        "temperature": temperature,
        "max_tokens": max_tokens,
        "messages": msgs,
    }
    data = _llm_post(payload, timeout=60, use_flash_backup=bool(image))
    content = data["choices"][0]["message"]["content"]
    return (content or "").strip()[:800]


TTS_CACHE_DIR = os.environ.get("TTS_CACHE_DIR", os.path.join(BASE_DIR, "tts_cache"))
_tts_cache = {}
_tts_lock = threading.Lock()
_tts_inflight = {}
_tts_inflight_lock = threading.Lock()
_omni_proc = None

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

_DEFAULT_PROFILE = {
    "id": "amostra-2-entusiasmada",
    "voicestudio_profile_id": "mia_amostra2",
    "language": "auto",
    "params": {
        "instruct": "",
        "speed": 1.06,
        "guidance_scale": 2.0,
        "num_step": 12,
        "denoise": True,
        "postprocess_output": True,
    },
    "reference": {
        "clip": "content/audio/raw/ref_clip_clean.wav",
        "ref_text": "Y se pone el tutú y se pone a bailar como una bailarina.",
    },
}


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


def _detect_tts_lang_v4(text, default_lang="es"):
    """Detecta idioma para OmniVoice v4 ('gl' ou 'es')."""
    s = text or ""
    if _GL_WORD_RE.search(s) or _GL_STEM_RE.search(s):
        return "gl"
    return default_lang if default_lang in ("gl", "es") else "es"


def _normalize_tts_text_v4(text, lang="es"):
    """Normaliza texto para síntese TTS v4 removendo emojis e expandindo símbolos."""
    s = _EMOJI_RE.sub("", text or "")
    s = s.replace("«", "").replace("»", "")
    s = s.replace("×", " por ").replace("÷", " entre ").replace("=", " igual a ").replace("→", ", ")
    plus_word = " máis " if lang == "gl" else " más "
    s = re.sub(r"(?<=\d)\s*\+\s*(?=\d)|\s+\+\s+", plus_word, s)
    s = re.sub(r"\s+([.!?,])", r"\1", s)
    s = re.sub(r"([.!?,¡¿])\1+", r"\1", s)
    return re.sub(r"\s+", " ", s).strip()


def _tts_cache_key_v4(norm_text, lang):
    raw = "|".join([
        "v4_gpu_fp16",
        "amostra-2-entusiasmada",
        str(lang),
        str(TTS_V4_REF_TEXT),
        str(TTS_V4_SPEED),
        str(TTS_V4_GUIDANCE),
        str(TTS_V4_NUM_STEP),
        str(True),
        str(True),
        norm_text,
    ])
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()


def _tts_bucket():
    return (TTS_CACHE_BUCKET or SYNC_BUCKET or VERTEX_BUDGET_BUCKET).strip()


def _gcs_tts_load(key):
    bucket = _tts_bucket()
    token = _gcp_access_token()
    if not bucket or not token:
        return None
    obj = urllib.parse.quote(f"mp3/{key}.mp3", safe="")
    url = f"https://storage.googleapis.com/storage/v1/b/{bucket}/o/{obj}?alt=media"
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(req, timeout=8) as r:
            data = r.read()
        return data or None
    except urllib.error.HTTPError as e:
        if e.code == 404:
            return None
        return None
    except Exception:
        return None


def _gcs_tts_save(key, mp3_bytes):
    if not mp3_bytes:
        return
    bucket = _tts_bucket()
    token = _gcp_access_token()
    if not bucket or not token:
        return
    obj = urllib.parse.quote(f"mp3/{key}.mp3", safe="")
    url = f"https://storage.googleapis.com/upload/storage/v1/b/{bucket}/o?uploadType=media&name={obj}"
    req = urllib.request.Request(
        url,
        data=mp3_bytes,
        headers={
            "Content-Type": "audio/mpeg",
            "Authorization": "Bearer " + token,
        },
        method="POST",
    )
    try:
        with urllib.request.urlopen(req, timeout=15):
            pass
    except Exception:
        pass


def _fetch_tts_upstream(text):
    if not TTS_UPSTREAM_URL:
        raise RuntimeError("tts upstream no configurado")
    url = f"{TTS_UPSTREAM_URL}/tts?text={urllib.parse.quote(text, safe='')}"
    headers = {}
    if TTS_UPSTREAM_TOKEN:
        headers["Authorization"] = "Bearer " + TTS_UPSTREAM_TOKEN
    req = urllib.request.Request(url, headers=headers)
    with urllib.request.urlopen(req, timeout=180) as r:
        data = r.read()
    if not data:
        raise RuntimeError("voz vacía")
    return data


def _trigger_tts_warm():
    global _last_upstream_warm
    if not TTS_UPSTREAM_URL:
        return False
    now = time.time()
    with _warm_lock:
        if now - _last_upstream_warm < TTS_WARM_COOLDOWN:
            return False
        _last_upstream_warm = now

    def _warm():
        headers = {}
        if TTS_UPSTREAM_TOKEN:
            headers["Authorization"] = "Bearer " + TTS_UPSTREAM_TOKEN
        req = urllib.request.Request(f"{TTS_UPSTREAM_URL}/health", headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=10):
                pass
        except Exception:
            pass

    threading.Thread(target=_warm, daemon=True).start()
    return True


def _norm_fx_text(text):
    s = re.sub(r"\s+", " ", (text or "").strip().lower())
    s = re.sub(r"^[.!¡?¿]+|[.!¡?¿]+$", "", s)
    return re.sub(r"[¡¿]", "", s).strip()


def _load_voice_profile():
    p = os.path.join(REPO_DIR, "content", "audio", "voice-profile.json")
    if os.path.isfile(p):
        try:
            with open(p, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, dict):
                return data
        except Exception:
            pass
    return _DEFAULT_PROFILE


def _fx_file_for_text(text):
    prof = _load_voice_profile()
    norm = _norm_fx_text(text)
    if not norm:
        return None
    for item in (prof.get("fx") or {}).values():
        if not isinstance(item, dict):
            continue
        ft = _norm_fx_text(item.get("text"))
        rel = item.get("file") or ""
        if ft and ft == norm and rel:
            fp = os.path.join(REPO_DIR, rel.replace("/", os.sep))
            if os.path.isfile(fp):
                return fp
    return None


def _resolve_ref_audio(prof):
    rel = ((prof.get("reference") or {}).get("clip") or "").replace("/", os.sep)
    if rel:
        cand = os.path.join(REPO_DIR, rel)
        if os.path.isfile(cand):
            return cand
    appdata = os.environ.get("APPDATA", "")
    pid = prof.get("voicestudio_profile_id") or "mia_amostra2"
    vs_voice = os.path.join(appdata, "OmniVoice", "voices", f"{pid}.wav")
    if os.path.isfile(vs_voice):
        return vs_voice
    return None


def _voicestudio_python():
    env_py = os.environ.get("OMNIVOICE_PYTHON", "").strip()
    if env_py and os.path.isfile(env_py):
        return env_py
    appdata = os.environ.get("APPDATA", "")
    cand = os.path.join(appdata, "VoiceStudio", "runtime", "project", ".venv", "Scripts", "python.exe")
    if os.path.isfile(cand):
        return cand
    return None


def _omnivoice_cli():
    env_cli = os.environ.get("OMNIVOICE_CLI", "").strip()
    if env_cli and os.path.isfile(env_cli):
        return env_cli
    found = shutil.which("omnivoice-infer")
    if found:
        return found
    appdata = os.environ.get("APPDATA", "")
    cand = os.path.join(appdata, "VoiceStudio", "runtime", "project", ".venv", "Scripts", "omnivoice-infer.exe")
    if os.path.isfile(cand):
        return cand
    return None


def _ffmpeg_bin():
    found = shutil.which("ffmpeg")
    if found:
        return found
    appdata = os.environ.get("APPDATA", "")
    cand = os.path.join(appdata, "OmniVoice", "media_tools", "shims", "ffmpeg.exe")
    if os.path.isfile(cand):
        return cand
    return None


def _omnivoice_model_arg():
    local_app = os.environ.get("LOCALAPPDATA", "")
    hf_cache = os.path.join(local_app, "OmniVoice", "hf_cache")
    snaps = sorted(glob.glob(os.path.join(hf_cache, "models--k2-fsa--OmniVoice", "snapshots", "*")))
    for s in snaps:
        if (os.path.isfile(os.path.join(s, "model.safetensors"))
                and os.path.isfile(os.path.join(s, "config.json"))
                and os.path.isdir(os.path.join(s, "audio_tokenizer"))):
            return s, hf_cache, True
    return "k2-fsa/OmniVoice", hf_cache if os.path.isdir(hf_cache) else "", False


def _omni_env(hf_cache, offline):
    env = os.environ.copy()
    if hf_cache:
        env.setdefault("HF_HOME", hf_cache)
        env.setdefault("HF_HUB_CACHE", hf_cache)
    if offline:
        env.setdefault("HF_HUB_OFFLINE", "1")
    env.setdefault("TORCH_COMPILE_DISABLE", "1")
    env.setdefault("TORCHDYNAMO_DISABLE", "1")
    env.setdefault("TORCHINDUCTOR_DISABLE", "1")
    env.setdefault("FOR_DISABLE_CONSOLE_CTRL_HANDLER", "1")
    return env


_WORKER_CODE = r"""
import hashlib, json, os, sys, torch, torchaudio
_proto_out = sys.stdout
sys.stdout = sys.stderr
torch.set_num_threads(max(4, min(8, (os.cpu_count() or 6))))
cfg = json.loads(sys.argv[1])
_backend_dir = cfg.get("backend_dir") or os.path.join(
    os.path.dirname(os.path.dirname(os.path.dirname(sys.executable))),
    "backend",
)
if not os.path.isdir(_backend_dir):
    _backend_dir = os.path.join(os.environ.get("APPDATA", ""), "VoiceStudio", "runtime", "project", "backend")
if os.path.isdir(_backend_dir) and _backend_dir not in sys.path:
    sys.path.insert(0, _backend_dir)
from omnivoice.models.omnivoice import OmniVoice, OmniVoiceModelOutput, VoiceClonePrompt
from omnivoice.utils.dtype import tts_dtype_name
from services import audio_dsp as dsp

device = "cuda" if torch.cuda.is_available() else ("mps" if torch.backends.mps.is_available() else "cpu")
model = OmniVoice.from_pretrained(cfg["model"], device_map=device, dtype=getattr(torch, tts_dtype_name(device)))

_orig_forward = model.forward
def _fast_forward(input_ids, audio_mask, labels=None, attention_mask=None, document_ids=None, position_ids=None):
    if (
        labels is None
        and document_ids is None
        and input_ids.shape[0] == 2
        and attention_mask is not None
        and attention_mask.ndim == 4
    ):
        c_len = int(attention_mask[0, 0, 0].sum().item())
        u_len = int(attention_mask[1, 0, 0].sum().item())
        if 0 < u_len < c_len and c_len == input_ids.shape[-1]:
            cond_emb = model._prepare_embed_inputs(input_ids[0:1], audio_mask[0:1])
            cond_h = model.llm(
                inputs_embeds=cond_emb,
                attention_mask=attention_mask[0:1],
                return_dict=True,
                position_ids=position_ids,
            )[0][:, c_len - u_len : c_len, :]
            uncond_emb = model._prepare_embed_inputs(input_ids[1:2, :, :u_len], audio_mask[1:2, :u_len])
            uncond_pos = position_ids[:, :u_len] if position_ids is not None else None
            uncond_h = model.llm(
                inputs_embeds=uncond_emb,
                attention_mask=attention_mask[1:2, :, :u_len, :u_len],
                return_dict=True,
                position_ids=uncond_pos,
            )[0]
            pair_h = torch.cat([cond_h, uncond_h], dim=0)
            logits_pair = model.audio_heads(pair_h).view(
                2, u_len, model.config.num_audio_codebook, model.config.audio_vocab_size
            ).permute(0, 2, 1, 3)
            out_logits = logits_pair.new_zeros((2, model.config.num_audio_codebook, c_len, model.config.audio_vocab_size))
            out_logits[0, :, c_len - u_len : c_len, :] = logits_pair[0]
            out_logits[1, :, :u_len, :] = logits_pair[1]
            return OmniVoiceModelOutput(loss=None, logits=out_logits)
    return _orig_forward(
        input_ids=input_ids,
        audio_mask=audio_mask,
        labels=labels,
        attention_mask=attention_mask,
        document_ids=document_ids,
        position_ids=position_ids,
    )
model.forward = _fast_forward

_st = os.stat(cfg["ref_audio"]) if cfg.get("ref_audio") else None
_h = hashlib.sha1(f'{cfg.get("ref_audio")}|{_st.st_size if _st else 0}|{int(_st.st_mtime) if _st else 0}|{cfg.get("ref_text")}'.encode("utf-8")).hexdigest()[:16]
cache_pt = os.path.join(os.environ.get("APPDATA", ""), "OmniVoice", "prompt_cache", f"mia_prompt_{_h}.pt")
prompt = None
if os.path.isfile(cache_pt):
    try:
        prompt = VoiceClonePrompt.load(cache_pt, map_location=device)
    except Exception:
        prompt = None
if prompt is None and cfg.get("ref_audio"):
    prompt = model.create_voice_clone_prompt(ref_audio=cfg["ref_audio"], ref_text=cfg.get("ref_text"))
    try:
        os.makedirs(os.path.dirname(cache_pt), exist_ok=True)
        prompt.save(cache_pt)
    except Exception:
        pass

_proto_out.write(json.dumps({"ready": True, "device": device}) + "\n")
_proto_out.flush()

for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    req = json.loads(line)
    try:
        kw = dict(
            text=req["text"],
            language=req.get("language") or None,
            instruct=(req.get("instruct") or "").strip() or None,
            speed=float(req.get("speed", 1.06)),
            guidance_scale=float(req.get("guidance_scale", 2.0)),
            num_step=int(req.get("num_step", 12)),
            denoise=bool(req.get("denoise", True)),
            postprocess_output=bool(req.get("postprocess_output", True)),
        )
        if prompt is not None:
            kw["voice_clone_prompt"] = prompt
        audio = model.generate(**kw)[0]
        audio = dsp.trim_speech_padding(audio, model.sampling_rate)
        audio = dsp.apply_mastering(audio, model.sampling_rate)
        audio = dsp.normalize_audio(audio, target_dBFS=-2.0)
        audio = audio.detach().cpu().float()
        torchaudio.save(req["output"], audio.unsqueeze(0) if audio.ndim == 1 else audio, model.sampling_rate)
        _proto_out.write(json.dumps({"ok": True, "output": req["output"]}) + "\n")
    except Exception as exc:
        _proto_out.write(json.dumps({"ok": False, "error": str(exc)}) + "\n")
    _proto_out.flush()
"""


def _ensure_omni_worker(py_exe, model_arg, ref_audio, ref_text, hf_cache, offline):
    global _omni_proc
    if _omni_proc is not None and _omni_proc.poll() is None:
        return _omni_proc
    backend_dir = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(py_exe))), "backend")
    cfg = json.dumps({
        "model": model_arg,
        "ref_audio": ref_audio,
        "ref_text": ref_text,
        "backend_dir": backend_dir,
    })
    flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
    proc = subprocess.Popen(
        [py_exe, "-c", _WORKER_CODE, cfg],
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        text=True,
        encoding="utf-8",
        env=_omni_env(hf_cache, offline),
        creationflags=flags,
    )
    ready_line = proc.stdout.readline()
    if not ready_line:
        proc.kill()
        raise RuntimeError("omnivoice worker failed to start")
    _omni_proc = proc
    return proc


def _wav_to_mp3_or_bytes(wav_path):
    ff = _ffmpeg_bin()
    if ff:
        mp3_path = wav_path[:-4] + ".mp3"
        flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
        res = subprocess.run(
            [ff, "-y", "-i", wav_path, "-codec:a", "libmp3lame", "-qscale:a", "2", mp3_path],
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
            timeout=30,
            creationflags=flags,
        )
        if res.returncode == 0 and os.path.isfile(mp3_path):
            with open(mp3_path, "rb") as f:
                return f.read(), "audio/mpeg", ".mp3"
    with open(wav_path, "rb") as f:
        return f.read(), "audio/wav", ".wav"


def _synth_omnivoice(text, prof, lang=None):
    params = prof.get("params") or {}
    ref_audio = _resolve_ref_audio(prof)
    ref_text = (prof.get("reference") or {}).get("ref_text") or ""
    lang = lang or _detect_tts_lang(text)
    instruct = (params.get("instruct") or "").strip()
    speed = params.get("speed", 1.06)
    guidance = params.get("guidance_scale", 2.0)
    num_step = params.get("num_step", 12)
    denoise = bool(params.get("denoise", True))
    postproc = bool(params.get("postprocess_output", True))
    model_arg, hf_cache, offline = _omnivoice_model_arg()

    with tempfile.TemporaryDirectory() as tmpdir:
        wav_out = os.path.join(tmpdir, "out.wav")
        py_exe = _voicestudio_python()
        if py_exe:
            try:
                proc = _ensure_omni_worker(py_exe, model_arg, ref_audio, ref_text, hf_cache, offline)
                req = json.dumps({
                    "text": text,
                    "language": lang,
                    "instruct": instruct,
                    "speed": speed,
                    "guidance_scale": guidance,
                    "num_step": num_step,
                    "denoise": denoise,
                    "postprocess_output": postproc,
                    "output": wav_out,
                })
                proc.stdin.write(req + "\n")
                proc.stdin.flush()
                resp = proc.stdout.readline()
                if resp and json.loads(resp).get("ok") and os.path.isfile(wav_out):
                    return _wav_to_mp3_or_bytes(wav_out)
            except Exception:
                global _omni_proc
                if _omni_proc is not None:
                    try:
                        _omni_proc.kill()
                    except Exception:
                        pass
                    _omni_proc = None

        cli = _omnivoice_cli()
        if cli:
            cmd = [
                cli,
                "--model", model_arg,
                "--text", text,
                "--language", str(lang),
                "--speed", str(speed),
                "--guidance_scale", str(guidance),
                "--num_step", str(num_step),
                "--denoise", "true" if denoise else "false",
                "--postprocess_output", "true" if postproc else "false",
                "--output", wav_out,
            ]
            if instruct:
                cmd.extend(["--instruct", str(instruct)])
            if ref_audio:
                cmd.extend(["--ref_audio", ref_audio])
                if ref_text:
                    cmd.extend(["--ref_text", ref_text])
            flags = getattr(subprocess, "CREATE_NO_WINDOW", 0)
            res = subprocess.run(
                cmd,
                env=_omni_env(hf_cache, offline),
                stdout=subprocess.DEVNULL,
                stderr=subprocess.PIPE,
                timeout=180,
                creationflags=flags,
            )
            if res.returncode == 0 and os.path.isfile(wav_out):
                return _wav_to_mp3_or_bytes(wav_out)
            raise RuntimeError("omnivoice-infer failed: " + (res.stderr or b"").decode("utf-8", "ignore")[:200])

    raise RuntimeError("omnivoice unavailable")


def _tts_cache_key(text, prof, lang=""):
    params = prof.get("params") or {}
    ref = prof.get("reference") or {}
    raw = "|".join([
        "v3_clean_fp32",
        str(prof.get("id") or "amostra-2-entusiasmada"),
        str(lang or prof.get("language") or "es"),
        str(ref.get("clip") or ""),
        str(ref.get("ref_text") or ""),
        str((params.get("instruct") or "").strip()),
        str(params.get("speed", 1.06)),
        str(params.get("guidance_scale", 2.0)),
        str(params.get("num_step", 12)),
        str(bool(params.get("denoise", True))),
        str(bool(params.get("postprocess_output", True))),
        text,
    ])
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()


def _synth_tts(text):
    """Sintetiza exclusivamente co perfil clonado mia_amostra2 (OmniVoice/VoiceStudio) + caché en disco."""
    fx_path = _fx_file_for_text(text)
    if fx_path:
        with open(fx_path, "rb") as f:
            return f.read(), "audio/mpeg"

    prof = _load_voice_profile()
    prof_lang = (prof.get("language") or "auto").strip().lower()
    lang = _detect_tts_lang(text) if prof_lang in ("", "auto") else prof_lang
    norm_text = _normalize_tts_text(text, lang=lang)
    if not norm_text:
        raise RuntimeError("texto vacío")

    key = _tts_cache_key(norm_text, prof, lang=lang)
    os.makedirs(TTS_CACHE_DIR, exist_ok=True)
    for ext, ctype in ((".mp3", "audio/mpeg"), (".wav", "audio/wav")):
        cached_file = os.path.join(TTS_CACHE_DIR, key + ext)
        if os.path.isfile(cached_file):
            with open(cached_file, "rb") as f:
                data = f.read()
            if data:
                return data, ctype

    with _tts_lock:
        for ext, ctype in ((".mp3", "audio/mpeg"), (".wav", "audio/wav")):
            cached_file = os.path.join(TTS_CACHE_DIR, key + ext)
            if os.path.isfile(cached_file):
                with open(cached_file, "rb") as f:
                    data = f.read()
                if data:
                    return data, ctype

        audio, ctype, ext = _synth_omnivoice(norm_text, prof, lang=lang)
        if audio:
            try:
                with open(os.path.join(TTS_CACHE_DIR, key + ext), "wb") as f:
                    f.write(audio)
            except Exception:
                pass
        return audio, ctype


def _warmup_omni_worker():
    py_exe = _voicestudio_python()
    if not py_exe:
        return
    try:
        prof = _load_voice_profile()
        ref_audio = _resolve_ref_audio(prof)
        ref_text = (prof.get("reference") or {}).get("ref_text") or ""
        model_arg, hf_cache, offline = _omnivoice_model_arg()
        with _tts_lock:
            _ensure_omni_worker(py_exe, model_arg, ref_audio, ref_text, hf_cache, offline)
    except Exception:
        pass


EXPLAIN_SYSTEM = """Eres el guionista de un mini-episodio de dibujos animados (estilo Bluey / Khan Academy Kids) protagonizado por Mía (una princesa alegre y cercana) y Gatuno (su gato curioso y un poco despistado) para enseñar a {name}, una niña de 8 años.

Recibirás hasta 6 errores de su última sesión (cada uno con subjNm, tema, q, expected, given).

Estructura obligatoria de 4 escenas (o 5 escenas si hay 2 temas muy distintos, añadiendo una pareja "analogy"+"apply" para el segundo tema):
1) "kind": "intro" — Saludo alegre y cercano con Mía y Gatuno presentando qué van a descubrir hoy con {name}.
2) "kind": "analogy" — OBLIGATORIO usar una analogía concreta del mundo infantil (cocina, palliña/pajita, mochila, frascos de chuches, bloques LEGO, huevo sorpresa, botón mágico de deshacer) explicando POR QUÉ funciona el concepto. Gatuno suele hacer una pregunta curiosa o un pequeño despiste y Mía lo aclara con cariño.
3) "kind": "apply" — Conecta directamente la analogía con la pregunta fallada, mostrando con calidez por qué la respuesta correcta encaja y sin regañar.
4) "kind": "outro" — Frase mágica corta de celebración e invitación entusiasta al Mini-Quiz con Gatuno.

Reglas de idioma y voz (TTS / OmniVoice):
- Idioma: usa estrictamente el idioma de las preguntas falladas. Si están en gallego, escribe en gallego normativo correcto (nunca portugués ni castellano); si están en castellano, en castellano; si están en inglés, explica en español o gallego destacando las palabras en inglés.
- "narration": 1 a 3 frases cálidas y naturales (máximo 36 palabras en total), SIN emojis, SIN símbolos raros (nada de →, × ni ÷) y con puntuación fluida para leer en voz alta.

Texto mínimo en pantalla (el dibujo y la voz cuentan la historia):
- "title": muy corto (2-4 palabras, máximo 28 caracteres).
- "wrong" y "right": cortos (1-4 palabras, útiles sobre todo en "apply").
- "points" y "tip": opcionales y ultra-cortos (0-2 points, máximo 3-5 palabras cada uno).
- "visual": {"type": "story|diagram|math_blocks|compare|celebrate", "theme": "plants|animals|earth|math|words|stars", "highlight": "Folla = Cociña!", "formula": "", "beats": [{"emoji": "🥤", "label": "Raíz bebe", "role": "step"}]}
  - Guía de "visual.type": "story" para "intro" y "analogy"; "diagram", "math_blocks" o "compare" para "apply"; "celebrate" para "outro" (con "highlight": "Mini-Quiz!").
  - Cada elemento de "beats" (hasta 3) lleva un "emoji" expresivo y un "label" ultra-corto (1-3 palabras, máximo 20 caracteres) con "role": "step|bad|good|accent".

Mini-Quiz OBLIGATORIO:
- Añade "quiz" con 2 o 3 preguntas cortas de opción múltiple (3 o 4 opciones en "opts" y "a" coincidiendo exactamente con una de ellas) en el mismo idioma de las preguntas falladas y adaptado a 8 años.

Responde SOLO con JSON válido con este formato exacto:
{"title": "Repaso con Mía e Gatuno", "summary": "...", "scenes": [{"kind": "intro|analogy|apply|outro", "badge": "Naturais", "title": "...", "narration": "...", "visual": {"type": "story|diagram|math_blocks|compare|celebrate", "theme": "plants|animals|earth|math|words|stars", "icon": "🌿", "highlight": "Folla = Cociña!", "formula": "", "beats": [{"emoji": "🥤", "label": "Raíz bebe", "role": "step"}]}, "points": ["..."], "wrong": "...", "right": "...", "tip": "..."}], "quiz": [{"q": "...", "a": "...", "opts": ["...", "...", "..."]}]}"""


def _as_str(val):
    return val if isinstance(val, str) else ""


_SCENE_KINDS = ("intro", "analogy", "apply", "explain", "outro")
_VIS_TYPES = ("story", "diagram", "math_blocks", "compare", "celebrate")
_VIS_LEGACY = {"hero": "story", "flow": "story", "equation": "math_blocks"}
_VIS_THEMES = ("plants", "animals", "earth", "math", "words", "stars")
_VIS_ROLES = ("step", "bad", "good", "accent")


def validate_lesson(data):
    """Valida e normaliza o guion do mini-vídeo de Mía e Gatuno (lessonVer 3); devolve None se hai <2 escenas válidas."""
    if not isinstance(data, dict):
        return None
    if isinstance(data.get("lesson"), dict):
        data = data["lesson"]
    raw_scenes = data.get("scenes")
    if not isinstance(raw_scenes, list):
        return None
    scenes = []
    for sc in raw_scenes:
        if not isinstance(sc, dict):
            continue
        title = clean_str(_as_str(sc.get("title")), 48)
        narration = clean_str(_EMOJI_RE.sub("", _as_str(sc.get("narration"))), 340)
        if not title or not narration:
            continue
        kind = sc.get("kind") if sc.get("kind") in _SCENE_KINDS else "explain"
        badge = clean_str(_as_str(sc.get("badge")), 32)
        raw_pts = sc.get("points") if isinstance(sc.get("points"), list) else []
        points = [p for p in (clean_str(_as_str(x), 42) for x in raw_pts) if p][:2]
        wrong = clean_str(_as_str(sc.get("wrong")), 48)
        right = clean_str(_as_str(sc.get("right")), 48)
        tip = clean_str(_as_str(sc.get("tip")), 55)

        raw_vis = sc.get("visual") if isinstance(sc.get("visual"), dict) else {}
        default_vtype = (
            "story" if kind in ("intro", "analogy")
            else ("celebrate" if kind == "outro" else ("compare" if (wrong or right) else "story"))
        )
        raw_vtype = _VIS_LEGACY.get(raw_vis.get("type"), raw_vis.get("type"))
        vtype = raw_vtype if raw_vtype in _VIS_TYPES else default_vtype
        vtheme = raw_vis.get("theme") if raw_vis.get("theme") in _VIS_THEMES else "stars"
        vicon = clean_str(_as_str(raw_vis.get("icon")), 8)
        raw_beats = raw_vis.get("beats") if isinstance(raw_vis.get("beats"), list) and raw_vis.get("beats") else (
            raw_vis.get("items") if isinstance(raw_vis.get("items"), list) else []
        )
        beats = []
        for it in raw_beats:
            if isinstance(it, str):
                lb = clean_str(it, 24)
                if not lb:
                    continue
                beats.append({"emoji": "", "label": lb, "role": "step"})
            elif isinstance(it, dict):
                em = clean_str(_as_str(it.get("emoji")), 8)
                lb = clean_str(_as_str(it.get("label")), 24)
                if not em and not lb:
                    continue
                rl = it.get("role") if it.get("role") in _VIS_ROLES else "step"
                beats.append({"emoji": em, "label": lb, "role": rl})
            if len(beats) >= 3:
                break
        vformula = clean_str(_as_str(raw_vis.get("formula")), 32)
        vhighlight = clean_str(_as_str(raw_vis.get("highlight")), 30)

        scenes.append({
            "kind": kind,
            "badge": badge,
            "title": title,
            "narration": narration,
            "points": points,
            "wrong": wrong,
            "right": right,
            "tip": tip,
            "visual": {
                "type": vtype,
                "theme": vtheme,
                "icon": vicon,
                "beats": beats,
                "items": [dict(b) for b in beats],
                "formula": vformula,
                "highlight": vhighlight,
            },
        })
        if len(scenes) >= 6:
            break
    if len(scenes) < 2:
        return None
    raw_quiz = data.get("quiz") if isinstance(data.get("quiz"), list) else []
    valid_quiz = []
    for item in raw_quiz:
        if not isinstance(item, dict):
            continue
        q = clean_str(_as_str(item.get("q")), 180)
        a = clean_str(_as_str(item.get("a")), 100)
        raw_opts = item.get("opts") if isinstance(item.get("opts"), list) else []
        opts = list(dict.fromkeys(o for o in (clean_str(_as_str(x), 100) for x in raw_opts) if o))
        if q and a and 2 <= len(opts) <= 4 and a in opts:
            valid_quiz.append({"q": q, "a": a, "opts": opts})
            if len(valid_quiz) >= 3:
                break
    return {
        "lessonVer": 3,
        "title": clean_str(_as_str(data.get("title")), 70) or "Vídeo de Mía",
        "summary": clean_str(_as_str(data.get("summary")), 110),
        "scenes": scenes,
        "quiz": valid_quiz,
    }


def _call_explain_once(model, system_prompt, user_prompt):
    payload = {
        "model": model,
        "response_format": {"type": "json_object"},
        "temperature": 0.65,
        "max_tokens": 1800,
        "messages": [
            {"role": "system", "content": system_prompt},
            {"role": "user", "content": user_prompt},
        ],
    }
    data = _llm_post(payload, timeout=60, use_flash_backup=(model == EXPLAIN_MODEL))
    content = data["choices"][0]["message"]["content"]
    parsed = json.loads(content)
    return validate_lesson(parsed)


def _explain_user_prompt(errors):
    items = (errors or [])[:6]
    lines = []
    for i, err in enumerate(items, 1):
        prefix = "[EXAMEN] " if err.get("exam") else ""
        lines.append(
            f"{prefix}{i}. [{err.get('subjNm') or 'General'} | {err.get('tema') or 'Repaso'}] "
            f"Pregunta: {err.get('q')} | Respondido: {err.get('given') or '(sin respuesta)'} | "
            f"Correcto: {err.get('expected')}"
        )
    prompt = "Errores de la última sesión:\n" + "\n".join(lines)
    if any(err.get("exam") for err in items):
        prompt += (
            "\nIMPORTANTE: los errores marcados [EXAMEN] son de los contenidos de su próximo examen; "
            "priorízalos y explícalos con ejemplos del nivel de 3.º de Primaria."
        )
    if any(err.get("subj") == "ingles" for err in items):
        prompt += (
            "\nPara los errores de Inglés, los ejemplos, frases y respuestas que se muestran van en inglés "
            "(la narración puede seguir en el idioma habitual)."
        )
    return prompt


def call_explain(name, errors):
    """Gera un guion de mini-vídeo explicando os erros recentes con Mía e Gatuno."""
    user_prompt = _explain_user_prompt(errors)
    system_prompt = EXPLAIN_SYSTEM.replace("{name}", name or "pequeña")
    try:
        lesson = _call_explain_once(EXPLAIN_MODEL, system_prompt, user_prompt)
        if lesson:
            return lesson
    except Exception:
        pass
    try:
        return _call_explain_once(MODEL, system_prompt, user_prompt)
    except (json.JSONDecodeError, KeyError, IndexError, TypeError):
        return None


def call_model(text, topics, subject=""):
    if len(text.strip()) < 80:
        user = ("Materias/temas del examen:\n" + (topics or "sin especificar") +
                "\n\nNo hay texto del libro: genera los ejercicios a partir de estos temas, con vocabulario y gramática típicos de primaria para esos temas (p.ej. si es inglés, ejercicios en inglés).")
    else:
        user = ("Materias/temas del examen:\n" + (topics or "sin especificar") +
                "\n\nTexto del libro/cuaderno (OCR, puede tener errores):\n" + text[:6000])
    payload = {
        "model": MODEL,
        "response_format": {"type": "json_object"},
        "temperature": 0.6,
        "max_tokens": 4000,
        "messages": [{"role": "system", "content": build_system(subject)},
                     {"role": "user", "content": user}],
    }
    data = _llm_post(payload, timeout=120)
    content = data["choices"][0]["message"]["content"]
    return parse_payload(content) or []


STT_SYSTEM = (
    "Eres un transcriptor fiel de voz infantil. El audio proviene de una niña de 7 a 8 años "
    "en Galicia (España), que puede hablar en español o en gallego. "
    "Devuelve ÚNICAMENTE el texto exacto que dijo, sin comillas, sin markdown y sin explicaciones. "
    "Si solo hay silencio, respiración o ruido sin palabras inteligibles, devuelve una cadena vacía."
)

_SILENCE_STT_MARKERS = {
    "[silencio]", "(silencio)", "[silêncio]", "(silêncio)", "[silence]", "(silence)",
    "[ruido]", "(ruido)", "[ruído]", "(ruído)", "[noise]", "(noise)",
    "[inaudible]", "(inaudible)", "silencio", "silence", "ruido", "...", "…",
}


def _clean_stt_text(raw):
    s = clean_str(str(raw or ""), 500).strip("\"'«»").strip()
    if s.lower() in _SILENCE_STT_MARKERS or re.fullmatch(r"[\s.\-_,;:!?¿¡()\[\]]*", s):
        return ""
    return s


def _post_gemini_native_audio(audio_b64, audio_format, lang, timeout=30):
    url = (
        "https://generativelanguage.googleapis.com/v1beta/models/"
        f"{urllib.parse.quote(STT_MODEL, safe='')}:generateContent"
    )
    prompt_text = (
        f"Idioma esperado: {lang}. Transcribe exactamente lo que dice la niña. "
        "Si solo hay silencio o ruido sin palabras, responde vacío."
    )
    body = {
        "system_instruction": {"parts": [{"text": STT_SYSTEM}]},
        "contents": [
            {
                "parts": [
                    {"text": prompt_text},
                    {"inline_data": {"mime_type": f"audio/{audio_format}", "data": audio_b64}},
                ]
            }
        ],
        "generationConfig": {"temperature": 0.0, "maxOutputTokens": 160},
    }
    req = urllib.request.Request(
        url,
        data=json.dumps(body).encode("utf-8"),
        headers={
            "Content-Type": "application/json",
            "x-goog-api-key": GEMINI_API_KEY,
        },
    )
    with urllib.request.urlopen(req, timeout=timeout) as r:
        data = json.loads(r.read().decode("utf-8", "ignore"))
    try:
        return data["candidates"][0]["content"]["parts"][0].get("text", "")
    except (KeyError, IndexError, TypeError, AttributeError):
        return ""


def _is_silent_wav(raw_bytes, rms_threshold=0.005):
    """True when a PCM16 WAV carries only dead silence (avoids LLM hallucinations)."""
    import io, math, struct, wave
    try:
        with wave.open(io.BytesIO(raw_bytes), "rb") as w:
            if w.getsampwidth() != 2:
                return False
            frames = w.readframes(w.getnframes())
    except Exception:
        return False
    n = len(frames) // 2
    if n <= 0:
        return True
    step = max(1, n // 4000)
    total = 0.0
    count = 0
    for i in range(0, n, step):
        sample = struct.unpack_from("<h", frames, i * 2)[0] / 32768.0
        total += sample * sample
        count += 1
    return math.sqrt(total / max(1, count)) < rms_threshold


def call_stt(audio_b64, audio_format="wav", lang="es-ES"):
    prompt_text = (
        f"Idioma esperado: {lang}. Transcribe exactamente lo que dice la niña. "
        "Si solo hay silencio o ruido sin palabras, responde vacío."
    )
    payload = {
        "model": STT_MODEL,
        "temperature": 0.0,
        "max_tokens": 160,
        "messages": [
            {"role": "system", "content": STT_SYSTEM},
            {
                "role": "user",
                "content": [
                    {"type": "text", "text": prompt_text},
                    {"type": "input_audio", "input_audio": {"data": audio_b64, "format": audio_format}},
                ],
            },
        ],
    }
    try:
        data = _llm_post(payload, timeout=30, use_flash_backup=True)
    except urllib.error.HTTPError as e:
        if e.code == 400 and USE_GEMINI and GEMINI_API_KEY:
            raw = _post_gemini_native_audio(audio_b64, audio_format, lang, timeout=30)
            return _clean_stt_text(raw)
        raise
    try:
        raw = data["choices"][0]["message"]["content"] or ""
    except (KeyError, IndexError, TypeError, AttributeError):
        raw = ""
    return _clean_stt_text(raw)


class H(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def log_message(self, *a):
        pass

    def _allowed_origin(self):
        origin = (self.headers.get("Origin") or "").strip()
        if origin == "https://yo-001.github.io" or origin == "null":
            return origin
        if re.match(r"^https?://(localhost|127\.0\.0\.1)(:\d+)?$", origin):
            return origin
        return "https://yo-001.github.io"

    def _cors(self):
        self.send_header("Access-Control-Allow-Origin", self._allowed_origin())
        self.send_header("Vary", "Origin")
        self.send_header("Access-Control-Allow-Methods", "POST,GET,OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "Content-Type")
        self.send_header("Access-Control-Expose-Headers", "X-TTS-Cache")
        self.send_header("Access-Control-Allow-Private-Network", "true")

    def _json(self, code, obj):
        body = json.dumps(obj, ensure_ascii=False).encode("utf-8")
        self.send_response(code)
        self._cors()
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Type", "application/json; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_OPTIONS(self):
        self.send_response(204)
        self._cors()
        self.send_header("Content-Length", "0")
        self.end_headers()

    def _serve_static(self, rel_path):
        rel = urllib.parse.unquote(rel_path).lstrip("/") or "index.html"
        full = os.path.abspath(os.path.join(REPO_DIR, rel))
        if not (full == REPO_DIR or full.startswith(REPO_DIR + os.sep)):
            return False
        if not os.path.isfile(full):
            return False
        ctype, _ = mimetypes.guess_type(full)
        if full.endswith(".webp"):
            ctype = "image/webp"
        elif full.endswith(".webm"):
            ctype = "video/webm"
        elif full.endswith(".woff2"):
            ctype = "font/woff2"
        with open(full, "rb") as f:
            data = f.read()
        self.send_response(200)
        self._cors()
        if full.endswith((".html", ".json", ".mp3", ".wav")):
            self.send_header("Cache-Control", "no-cache, must-revalidate")
        self.send_header("Content-Type", ctype or "application/octet-stream")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)
        return True

    def do_GET(self):
        parsed = urllib.parse.urlparse(self.path)
        if parsed.path == "/health":
            self._json(200, {
                "ok": True,
                "tts_engine": "omnivoice",
                "tts_proxy": bool(TTS_UPSTREAM_URL),
                "profile": "amostra-2-entusiasmada",
                "tts_available": bool(_voicestudio_python() or _omnivoice_cli()),
                "llm_primary": ("gemini-free" if USE_GEMINI else ("openrouter" if OPENROUTER_API_KEY else "vertex")),
                "vertex_backup": bool(VERTEX_PROJECT),
                "vertex_budget_eur": VERTEX_BUDGET_EUR,
                "vertex_spent_eur": round(_vertex_spend["eur"], 4),
                "sync_available": bool(_sync_bucket() or SYNC_LOCAL_DIR),
                "videos_available": bool(_tts_bucket() or VIDEO_LOCAL_DIR),
            })
        elif parsed.path == "/tts/warm":
            warmed = _trigger_tts_warm()
            self._json(200, {"ok": True, "warmed": warmed})
        elif parsed.path == "/tts":
            self._do_tts()
        else:
            vm = _VIDEO_PATH_RE.match(parsed.path)
            if vm:
                return self._do_video(vm.group(1), vm.group(2))
            if self._serve_static(parsed.path):
                return
            self._json(404, {"error": "no encontrado"})

    def _do_tts(self):
        """Voz neural da Mía (Amostra 2 OmniVoice/VoiceStudio + caché en disco)."""
        ip = self.headers.get("X-Forwarded-For", "desconocido").split(",")[-1].strip()
        now = time.time()
        key = ip + "|/tts"
        hist = [t for t in _hits.get(key, []) if now - t < WINDOW]
        if len(hist) >= TTS_RATE:
            return self._json(429, {"error": "demasiadas peticiones"})
        _hits[key] = hist + [now]
        qs = urllib.parse.parse_qs(urllib.parse.urlparse(self.path).query)
        text = clean_str((qs.get("text") or [""])[0], 400)
        if not text:
            return self._json(400, {"error": "falta el texto"})
        if TTS_UPSTREAM_URL:
            lang = _detect_tts_lang_v4(text)
            norm_text = _normalize_tts_text_v4(text, lang=lang)
            if not norm_text:
                return self._json(400, {"error": "falta el texto"})
            cache_key = _tts_cache_key_v4(norm_text, lang)
            with _tts_lock:
                cached_hit = _tts_cache.get(cache_key)
            if cached_hit is not None:
                return self._send_audio(cached_hit[0], cache_status="mem")
            mp3_bytes = _gcs_tts_load(cache_key)
            if mp3_bytes:
                with _tts_lock:
                    if len(_tts_cache) > 400:
                        _tts_cache.clear()
                    _tts_cache[cache_key] = (mp3_bytes, "audio/mpeg")
                return self._send_audio(mp3_bytes, cache_status="gcs")
            inflight_ev = None
            cached_hit = None
            with _tts_inflight_lock:
                inflight_ev = _tts_inflight.get(cache_key)
                with _tts_lock:
                    cached_hit = _tts_cache.get(cache_key)
                if cached_hit is None:
                    if inflight_ev is None:
                        inflight_ev = threading.Event()
                        _tts_inflight[cache_key] = inflight_ev
                        is_leader = True
                    else:
                        is_leader = False
            if cached_hit is not None:
                return self._send_audio(cached_hit[0], cache_status="mem")
            if not is_leader:
                finished = inflight_ev.wait(timeout=185)
                with _tts_lock:
                    val = _tts_cache.get(cache_key)
                if val:
                    mp3_bytes, _ = val
                    return self._send_audio(mp3_bytes, cache_status="mem")
                else:
                    return self._json(502, {"error": "deduplicação falhou"})
            try:
                mp3_bytes = _fetch_tts_upstream(text)
                if not mp3_bytes:
                    return self._json(502, {"error": "voz vacía"})
                with _tts_lock:
                    if len(_tts_cache) > 400:
                        _tts_cache.clear()
                    _tts_cache[cache_key] = (mp3_bytes, "audio/mpeg")
                with _tts_inflight_lock:
                    ev = _tts_inflight.pop(cache_key, None)
                    if ev:
                        ev.set()
                threading.Thread(target=_gcs_tts_save, args=(cache_key, mp3_bytes), daemon=True).start()
                return self._send_audio(mp3_bytes, cache_status="upstream")
            except Exception as e:
                return self._json(502, {"error": "voz indisponível: " + type(e).__name__})
            finally:
                with _tts_inflight_lock:
                    ev = _tts_inflight.pop(cache_key, None)
                    if ev:
                        ev.set()

        h = hashlib.sha1(("v3_clean_fp32|amostra-2-entusiasmada|" + text).encode("utf-8")).digest()
        if h in _tts_cache:
            audio, ctype = _tts_cache[h]
            return self._send_audio(audio, ctype=ctype)
        try:
            audio, ctype = _synth_tts(text)
        except Exception as e:
            return self._json(502, {"error": "voz indisponível: " + type(e).__name__})
        if not audio:
            return self._json(502, {"error": "voz vacía"})
        if len(_tts_cache) > 400:
            _tts_cache.clear()
        _tts_cache[h] = (audio, ctype)
        self._send_audio(audio, ctype=ctype)

    def _send_audio(self, mp3_bytes, cache_status=None, ctype="audio/mpeg"):
        self.send_response(200)
        self._cors()
        self.send_header("Cache-Control", "no-cache, must-revalidate")
        if cache_status:
            self.send_header("X-TTS-Cache", str(cache_status))
        self.send_header("Content-Type", ctype)
        self.send_header("Content-Length", str(len(mp3_bytes)))
        self.end_headers()
        self.wfile.write(mp3_bytes)

    def _do_video(self, video_id, ext):
        """Stream de vídeos (.ogv/.mp4) desde disco local ou GCS con soporte Range."""
        ip = self.headers.get("X-Forwarded-For", "desconocido").split(",")[-1].strip()
        now = time.time()
        key = ip + "|/video"
        hist = [t for t in _hits.get(key, []) if now - t < WINDOW]
        if len(hist) >= VIDEO_RATE:
            return self._json(429, {"error": "demasiadas peticiones"})
        _hits[key] = hist + [now]

        ctype = "video/ogg" if ext == "ogv" else "video/mp4"
        range_hdr = (self.headers.get("Range") or "").strip()

        if VIDEO_LOCAL_DIR:
            local_path = os.path.join(VIDEO_LOCAL_DIR, f"{video_id}.{ext}")
            if os.path.isfile(local_path):
                total = os.path.getsize(local_path)
                rm = re.match(r"^bytes=(\d+)-(\d*)$", range_hdr) if range_hdr else None
                if rm:
                    start = int(rm.group(1))
                    end = min(int(rm.group(2)), total - 1) if rm.group(2) else total - 1
                    if not (0 <= start <= end < total):
                        return self._json(416, {"error": "rango inválido"})
                    length = end - start + 1
                    self.send_response(206)
                    self._cors()
                    self.send_header("Cache-Control", "public, max-age=86400")
                    self.send_header("Accept-Ranges", "bytes")
                    self.send_header("Content-Type", ctype)
                    self.send_header("Content-Range", f"bytes {start}-{end}/{total}")
                    self.send_header("Content-Length", str(length))
                    self.end_headers()
                    with open(local_path, "rb") as f:
                        f.seek(start)
                        remaining = length
                        while remaining > 0:
                            chunk = f.read(min(65536, remaining))
                            if not chunk:
                                break
                            self.wfile.write(chunk)
                            remaining -= len(chunk)
                    return
                self.send_response(200)
                self._cors()
                self.send_header("Cache-Control", "public, max-age=86400")
                self.send_header("Accept-Ranges", "bytes")
                self.send_header("Content-Type", ctype)
                self.send_header("Content-Length", str(total))
                self.end_headers()
                with open(local_path, "rb") as f:
                    while True:
                        chunk = f.read(65536)
                        if not chunk:
                            break
                        self.wfile.write(chunk)
                return

        bucket = _tts_bucket()
        if not bucket:
            return self._json(503, {"error": "vídeos no configurados"})
        token = _gcp_access_token()
        if not token:
            return self._json(503, {"error": "vídeos sin credenciales"})
        obj = urllib.parse.quote(f"videos/{video_id}.{ext}", safe="")
        url = f"https://storage.googleapis.com/storage/v1/b/{bucket}/o/{obj}?alt=media"
        headers = {"Authorization": "Bearer " + token}
        if range_hdr:
            headers["Range"] = range_hdr
        req = urllib.request.Request(url, headers=headers)
        try:
            with urllib.request.urlopen(req, timeout=30) as r:
                status = getattr(r, "status", 200)
                self.send_response(status)
                self._cors()
                self.send_header("Content-Type", ctype)
                self.send_header("Accept-Ranges", "bytes")
                self.send_header("Cache-Control", "public, max-age=86400")
                cl = r.headers.get("Content-Length")
                cr = r.headers.get("Content-Range")
                if cl:
                    self.send_header("Content-Length", cl)
                if cr:
                    self.send_header("Content-Range", cr)
                self.end_headers()
                while True:
                    chunk = r.read(65536)
                    if not chunk:
                        break
                    self.wfile.write(chunk)
        except urllib.error.HTTPError as e:
            if e.code == 404:
                return self._json(404, {"error": "vídeo no encontrado"})
            if e.code == 416:
                return self._json(416, {"error": "rango inválido"})
            return self._json(502, {"error": "error al obtener vídeo"})
        except Exception:
            return self._json(502, {"error": "error al obtener vídeo"})

    def do_POST(self):
        sync_paths = ("/sync/push", "/sync/pull", "/sync/plans")
        if self.path not in ("/generate", "/ocr", "/chat", "/exam", "/explain", "/stt") + sync_paths:
            return self._json(404, {"error": "no encontrado"})
        ip = self.headers.get("X-Forwarded-For", "desconocido").split(",")[-1].strip()
        now = time.time()
        key = ip + "|" + self.path
        lim = (
            CHAT_RATE if self.path == "/chat"
            else (TTS_RATE if self.path == "/tts"
                  else (EXAM_RATE if self.path == "/exam"
                        else (EXPLAIN_RATE if self.path == "/explain"
                              else (STT_RATE if self.path == "/stt"
                                    else (SYNC_RATE if self.path in sync_paths else RATE_LIMIT)))))
        )
        hist = [t for t in _hits.get(key, []) if now - t < WINDOW]
        if len(hist) >= lim:
            return self._json(429, {"error": "demasiadas peticiones, prueba en unos minutos"})
        try:
            n = int(self.headers.get("Content-Length", "0"))
        except Exception:
            n = 0
        limit = (
            MAX_BODY_OCR if self.path == "/ocr"
            else (MAX_BODY_CHAT_IMG if self.path == "/chat"
                  else (MAX_BODY_STT if self.path == "/stt"
                        else (MAX_BODY_SYNC if self.path in sync_paths else MAX_BODY)))
        )
        if n <= 0 or n > limit:
            return self._json(400, {"error": "cuerpo inválido o demasiado grande"})
        raw = self.rfile.read(n)
        try:
            reqj = json.loads(raw.decode("utf-8", "ignore"))
        except Exception:
            return self._json(400, {"error": "JSON inválido"})
        _hits[key] = hist + [now]
        if self.path == "/ocr":
            return self._do_ocr(reqj)
        if self.path == "/chat":
            return self._do_chat(reqj)
        if self.path == "/exam":
            return self._do_exam(reqj)
        if self.path == "/explain":
            return self._do_explain(reqj)
        if self.path == "/stt":
            return self._do_stt(reqj)
        if self.path == "/sync/push":
            return self._do_sync_push(reqj)
        if self.path == "/sync/pull":
            return self._do_sync_pull(reqj)
        if self.path == "/sync/plans":
            return self._do_sync_plans(reqj)
        self._do_generate(reqj)

    def _do_stt(self, reqj):
        raw_audio = reqj.get("audio")
        fmt = clean_str(str(reqj.get("format") or "wav"), 10).lower()
        lang = clean_str(str(reqj.get("lang") or "es-ES"), 16) or "es-ES"
        if fmt not in ("wav", "mp3", "ogg", "webm") or not isinstance(raw_audio, str) or not raw_audio.strip():
            return self._json(400, {"error": "audio inválido"})
        b64 = re.sub(r"^data:audio/[a-zA-Z0-9.+-]+;base64,", "", raw_audio.strip())
        b64 = re.sub(r"\s+", "", b64)
        if not b64:
            return self._json(400, {"error": "audio inválido"})
        try:
            raw_bytes = base64.b64decode(b64, validate=True)
        except Exception:
            return self._json(400, {"error": "base64 inválido"})
        if not (100 <= len(raw_bytes) <= 1_800_000):
            return self._json(400, {"error": "audio inválido"})
        if fmt == "wav" and (raw_bytes[:4] != b"RIFF" or raw_bytes[8:12] != b"WAVE"):
            return self._json(400, {"error": "audio inválido"})
        if fmt == "wav" and _is_silent_wav(raw_bytes):
            return self._json(200, {"text": ""})
        if not API_KEY:
            return self._json(503, {"error": "stt no configurado"})
        try:
            transcript = call_stt(b64, audio_format=fmt, lang=lang)
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", "ignore")[:300]
            return self._json(502, {"error": "IA " + str(e.code), "detalle": body})
        except VertexBudgetError:
            return self._json(503, {"error": "límite mensual del respaldo alcanzado"})
        except Exception as e:
            return self._json(502, {"error": "fallo del stt: " + type(e).__name__})
        self._json(200, {"text": transcript})

    def _do_chat(self, reqj):
        mode = clean_str(str(reqj.get("mode") or ""), 20).lower()
        if mode not in ("", "homework", "hint"):
            mode = ""
        raw_img = reqj.get("image")
        image = ""
        if raw_img is not None and raw_img != "":
            if not (isinstance(raw_img, str)
                    and re.match(r"^data:image/(jpeg|jpg|png|webp);base64,", raw_img)
                    and len(raw_img) <= 1_800_000):
                return self._json(400, {"error": "foto inválida"})
            image = raw_img
        text = clean_str(reqj.get("text", ""), 600)
        if not text and not image:
            return self._json(400, {"error": "mensaje vacío"})
        if image and not text:
            text = "Ayúdame con este deber de la foto paso a paso."
        if not API_KEY:
            return self._json(503, {"error": "chat no configurado"})
        name = clean_str(reqj.get("name", ""), 30)
        hist = reqj.get("messages") if isinstance(reqj.get("messages"), list) else []
        context = clean_str(reqj.get("context", ""), 200)
        exercise = reqj.get("exercise") if isinstance(reqj.get("exercise"), dict) else None
        try:
            reply = call_chat(hist, name, text, context, mode=mode, image=image, exercise=exercise)
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", "ignore")[:300]
            return self._json(502, {"error": "IA " + str(e.code), "detalle": body})
        except VertexBudgetError:
            return self._json(503, {"error": "límite mensual del respaldo alcanzado"})
        except Exception as e:
            return self._json(502, {"error": "fallo del chat: " + type(e).__name__})
        if not reply:
            return self._json(502, {"error": "Mía se quedó sin palabras"})
        self._json(200, {"text": reply})

    def _do_ocr(self, reqj):
        if not API_KEY:
            return self._json(503, {"error": "generador no configurado"})
        imgs = reqj.get("images") if isinstance(reqj.get("images"), list) else []
        imgs = [u for u in imgs if isinstance(u, str)
                and re.match(r"^data:image/(jpeg|jpg|png|webp);base64,", u)
                and len(u) < MAX_BODY_OCR][:8]
        if not imgs:
            return self._json(400, {"error": "no hay fotos válidas"})
        try:
            pages = [call_ocr(u) for u in imgs]
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", "ignore")[:300]
            return self._json(502, {"error": "IA " + str(e.code), "detalle": body})
        except VertexBudgetError:
            return self._json(503, {"error": "límite mensual del respaldo alcanzado"})
        except Exception as e:
            return self._json(502, {"error": "fallo del lector: " + type(e).__name__})
        text = "\n\n".join(p for p in pages if p).strip()
        if not text:
            return self._json(502, {"error": "no se vio texto en las fotos"})
        self._json(200, {"text": text})

    def _do_generate(self, reqj):
        text = clean_str(reqj.get("text", ""), 12000)
        topics = clean_str(reqj.get("topics", ""), 2000)
        subject = clean_str(reqj.get("subject", ""), 20).lower()
        if len(text) < 80 and len(topics.strip()) < 3:
            return self._json(400, {"error": "Texto muito curto: suba fotos do livro/cuaderno ou escreva o conteúdo."})
        if not API_KEY:
            return self._json(503, {"error": "generador no configurado"})
        try:
            items = call_model(text, topics, subject)
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", "ignore")[:300]
            return self._json(502, {"error": "IA " + str(e.code), "detalle": body})
        except VertexBudgetError:
            return self._json(503, {"error": "límite mensual del respaldo alcanzado"})
        except Exception as e:
            return self._json(502, {"error": "fallo do generador: " + type(e).__name__})
        valid = validate(items)
        if not valid:
            return self._json(502, {"error": "sin ejercicios válidos"})
        return self._json(200, {"ejercicios": valid})

    def _do_exam(self, reqj):
        """Gera exercícios via IA com rate limit por IP e dia."""
        text = clean_str(reqj.get("text", ""), 12000)
        topics = clean_str(reqj.get("topics", ""), 2000)
        subject = clean_str(reqj.get("subject", ""), 20).lower()
        if len(text) < 80 and len(topics.strip()) < 3:
            return self._json(400, {"error": "Texto muito curto: suba fotos do livro/cuaderno ou escreva o conteúdo."})
        if not API_KEY:
            return self._json(503, {"error": "generador no configurado"})
        try:
            items = call_model(text, topics, subject)
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", "ignore")[:300]
            return self._json(502, {"error": "IA " + str(e.code), "detalle": body})
        except VertexBudgetError:
            return self._json(503, {"error": "límite mensual del respaldo alcanzado"})
        except Exception as e:
            return self._json(502, {"error": "fallo do generador: " + type(e).__name__})
        valid = validate(items)
        if not valid:
            return self._json(502, {"error": "sin ejercicios válidos"})
        return self._json(200, {"ejercicios": valid})

    def _do_explain(self, reqj):
        raw_errors = reqj.get("errors") if isinstance(reqj.get("errors"), list) else []
        clean_errors = []
        for err in raw_errors:
            if not isinstance(err, dict):
                continue
            q = clean_str(_as_str(err.get("q")), 300)
            expected = clean_str(_as_str(err.get("expected")), 200)
            if not q or not expected:
                continue
            clean_errors.append({
                "subj": clean_str(_as_str(err.get("subj")), 20),
                "subjNm": clean_str(_as_str(err.get("subjNm")), 60),
                "tema": clean_str(_as_str(err.get("tema")), 80),
                "q": q,
                "expected": expected,
                "given": clean_str(_as_str(err.get("given")), 200),
                "exam": bool(err.get("exam")),
            })
            if len(clean_errors) >= 6:
                break
        if not clean_errors:
            return self._json(400, {"error": "faltan errores para explicar"})
        if not API_KEY:
            return self._json(503, {"error": "explicador no configurado"})
        name = clean_str(_as_str(reqj.get("name")), 30)
        try:
            lesson = call_explain(name, clean_errors)
        except urllib.error.HTTPError as e:
            body = e.read().decode("utf-8", "ignore")[:300]
            return self._json(502, {"error": "IA " + str(e.code), "detalle": body})
        except VertexBudgetError:
            return self._json(503, {"error": "límite mensual del respaldo alcanzado"})
        except Exception as e:
            return self._json(502, {"error": "fallo del explicador: " + type(e).__name__})
        if not lesson:
            return self._json(502, {"error": "sin guion válido"})
        return self._json(200, {"lesson": lesson})

    def _do_sync_pull(self, reqj):
        if not isinstance(reqj, dict):
            return self._json(400, {"error": "JSON inválido"})
        norm = _normalize_sync_code(reqj.get("code"))
        if not norm:
            return self._json(400, {"error": "código inválido"})
        try:
            doc = _gcs_sync_load(norm)
        except SyncConfigError as e:
            return self._json(503, {"error": str(e)})
        except Exception as e:
            return self._json(502, {"error": "fallo de sincronización: " + type(e).__name__})
        if doc is None:
            return self._json(404, {"error": "no hay datos para ese código"})
        return self._json(200, {
            "ok": True,
            "updatedAt": doc.get("updatedAt", 0),
            "device": doc.get("device", ""),
            "state": doc.get("state", {}),
            "examPlans": doc.get("examPlans", []),
            "plansUpdatedAt": doc.get("plansUpdatedAt", 0),
        })

    def _do_sync_plans(self, reqj):
        if not isinstance(reqj, dict):
            return self._json(400, {"error": "JSON inválido"})
        norm = _normalize_sync_code(reqj.get("code"))
        if not norm:
            return self._json(400, {"error": "código inválido"})
        clean_plans = _sanitize_exam_plans(reqj.get("examPlans"))
        if clean_plans is None:
            return self._json(400, {"error": "planes inválidos o demasiado grandes"})
        try:
            existing = _gcs_sync_load(norm)
        except SyncConfigError as e:
            return self._json(503, {"error": str(e)})
        except Exception as e:
            return self._json(502, {"error": "fallo de sincronización: " + type(e).__name__})
        doc = {
            "v": existing.get("v", 1) if existing else 1,
            "updatedAt": existing.get("updatedAt", 0) if existing else 0,
            "device": existing.get("device", "parent") if existing else "parent",
            "state": existing.get("state", {}) if existing else {},
            "examPlans": clean_plans,
            "plansUpdatedAt": int(time.time() * 1000),
        }
        try:
            _gcs_sync_save(norm, doc)
        except SyncConfigError as e:
            return self._json(503, {"error": str(e)})
        except Exception as e:
            return self._json(502, {"error": "fallo de sincronización: " + type(e).__name__})
        return self._json(200, {"ok": True, "plansUpdatedAt": doc["plansUpdatedAt"], "count": len(clean_plans)})

    def _do_sync_push(self, reqj):
        if not isinstance(reqj, dict):
            return self._json(400, {"error": "JSON inválido"})
        norm = _normalize_sync_code(reqj.get("code"))
        if not norm:
            return self._json(400, {"error": "código inválido"})
        clean_state = _sanitize_sync_state(reqj.get("state"))
        if clean_state is None:
            return self._json(400, {"error": "estado inválido o demasiado grande"})
        try:
            existing = _gcs_sync_load(norm)
        except SyncConfigError as e:
            return self._json(503, {"error": str(e)})
        except Exception as e:
            return self._json(502, {"error": "fallo de sincronización: " + type(e).__name__})
        force = bool(reqj.get("force"))
        if existing and not force:
            try:
                base_upd = int(reqj.get("baseUpdatedAt") or 0)
            except (TypeError, ValueError):
                base_upd = 0
            rem_upd = int(existing.get("updatedAt") or 0)
            rem_state = existing.get("state") if isinstance(existing.get("state"), dict) else {}
            try:
                rem_done = int(rem_state.get("exDone") or 0)
            except (TypeError, ValueError):
                rem_done = 0
            inc_done = clean_state.get("exDone", 0)
            if (base_upd and rem_upd > base_upd) or (rem_done > inc_done):
                return self._json(409, {
                    "error": "hay datos más recientes en la nube",
                    "updatedAt": rem_upd,
                    "state": rem_state,
                })
        doc = {
            "v": 1,
            "updatedAt": int(time.time() * 1000),
            "device": clean_str(_as_str(reqj.get("device", "child")), 20) or "child",
            "state": clean_state,
        }
        if existing:
            if "examPlans" in existing:
                doc["examPlans"] = existing["examPlans"]
            if "plansUpdatedAt" in existing:
                doc["plansUpdatedAt"] = existing["plansUpdatedAt"]
        try:
            _gcs_sync_save(norm, doc)
        except SyncConfigError as e:
            return self._json(503, {"error": str(e)})
        except Exception as e:
            return self._json(502, {"error": "fallo de sincronización: " + type(e).__name__})
        return self._json(200, {"ok": True, "updatedAt": doc["updatedAt"]})


def main():
    if _voicestudio_python():
        threading.Thread(target=_warmup_omni_worker, daemon=True).start()
    port = int(os.environ.get("PORT", "8080"))
    ThreadingHTTPServer(("0.0.0.0", port), H).serve_forever()


if __name__ == "__main__":
    main()
