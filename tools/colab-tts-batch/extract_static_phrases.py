"""Extrai frases faláveis únicas do conteúdo estático para pré-geração TTS v4 (stdlib pura)."""
import argparse
import hashlib
import json
import os
import re
import sys
from pathlib import Path

VOICE_REF_TEXT = os.environ.get(
    "VOICE_REF_TEXT",
    "Y se pone el tutú y se pone a bailar como una bailarina.",
)
TTS_NUM_STEP = int(os.environ.get("TTS_NUM_STEP", "16"))
TTS_SPEED = float(os.environ.get("TTS_SPEED", "1.06"))
TTS_GUIDANCE = float(os.environ.get("TTS_GUIDANCE", "2.0"))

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


def _norm_fx_text(text):
    s = re.sub(r"\s+", " ", (text or "").strip().lower())
    s = re.sub(r"^[.!¡?¿]+|[.!¡?¿]+$", "", s)
    return re.sub(r"[¡¿]", "", s).strip()


def _detect_tts_lang_v4(text, default_lang="es"):
    """Detecta idioma para OmniVoice ('gl' ou 'es')."""
    s = text or ""
    if _GL_WORD_RE.search(s) or _GL_STEM_RE.search(s):
        return "gl"
    return default_lang if default_lang in ("gl", "es") else "es"


def _normalize_tts_text_v4(text, lang="es"):
    """Normaliza texto para síntese TTS removendo emojis e expandindo símbolos."""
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
        str(VOICE_REF_TEXT),
        str(TTS_SPEED),
        str(TTS_GUIDANCE),
        str(TTS_NUM_STEP),
        str(True),
        str(True),
        norm_text,
    ])
    return hashlib.sha1(raw.encode("utf-8")).hexdigest()


def _load_fx_exclusions(voice_profile_path):
    fx_norms = set()
    fx_keys = set()
    with open(voice_profile_path, "r", encoding="utf-8") as f:
        profile = json.load(f)
    for item in (profile.get("fx") or {}).values():
        if not isinstance(item, dict):
            continue
        txt = _clean_str(item.get("text") or "", 400)
        if not txt:
            continue
        fx_norms.add(_norm_fx_text(txt))
        lang = _detect_tts_lang_v4(txt)
        norm_txt = _normalize_tts_text_v4(txt, lang)
        if norm_txt:
            fx_keys.add(_tts_cache_key_v4(norm_txt, lang))
    return fx_norms, fx_keys


def _iter_exercises(ejercicios_path, revisoes_path):
    with open(ejercicios_path, "r", encoding="utf-8") as f:
        ejercicios_data = json.load(f)
    if isinstance(ejercicios_data, dict):
        for subj, items in ejercicios_data.items():
            if isinstance(items, list):
                for ex in items:
                    if isinstance(ex, dict):
                        yield f"libro:{subj}", ex

    with open(revisoes_path, "r", encoding="utf-8") as f:
        revisoes_data = json.load(f)
    if isinstance(revisoes_data, list):
        for blk in revisoes_data:
            if not isinstance(blk, dict):
                continue
            blk_id = blk.get("id") or "revisao"
            for ex in blk.get("exercicios") or []:
                if isinstance(ex, dict):
                    yield f"revisao:{blk_id}", ex


def extract_phrases(repo_root=None):
    root = Path(repo_root) if repo_root else Path(__file__).resolve().parents[2]
    ejercicios_path = root / "content" / "ejercicios-libro.json"
    revisoes_path = root / "content" / "revisoes-provas.json"
    voice_profile_path = root / "content" / "audio" / "voice-profile.json"

    fx_norms, fx_keys = _load_fx_exclusions(voice_profile_path)

    seen_keys = {}
    phrases = []
    stats = {
        "exercises": 0,
        "candidates": 0,
        "excluded_fx": 0,
        "empty_after_norm": 0,
        "duplicates": 0,
    }

    def add_candidate(raw_text, source):
        if not isinstance(raw_text, str):
            raw_text = str(raw_text)
        cleaned = _clean_str(raw_text, 400)
        if not cleaned:
            return
        stats["candidates"] += 1
        if _norm_fx_text(cleaned) in fx_norms:
            stats["excluded_fx"] += 1
            return
        lang = _detect_tts_lang_v4(cleaned)
        norm_text = _normalize_tts_text_v4(cleaned, lang)
        if not norm_text:
            stats["empty_after_norm"] += 1
            return
        key = _tts_cache_key_v4(norm_text, lang)
        if key in fx_keys:
            stats["excluded_fx"] += 1
            return
        if key in seen_keys:
            stats["duplicates"] += 1
            return
        entry = {
            "key": key,
            "text": cleaned,
            "norm_text": norm_text,
            "lang": lang,
            "source": source,
        }
        seen_keys[key] = entry
        phrases.append(entry)

    for source, ex in _iter_exercises(ejercicios_path, revisoes_path):
        stats["exercises"] += 1
        tipo = (ex.get("tipo") or "").strip().lower()

        if ex.get("q"):
            add_candidate(ex["q"], source)

        if ex.get("adultoAviso"):
            add_candidate(ex["adultoAviso"], source)

        if ex.get("a") and tipo not in ("papel", "ordenar", "parejas"):
            add_candidate("La respuesta correcta es: " + str(ex["a"]), source)

        for pair in ex.get("pares") or []:
            if isinstance(pair, (list, tuple)):
                for item in pair:
                    if item:
                        add_candidate(item, source)

        for step in ex.get("pasos") or []:
            if step:
                add_candidate(step, source)

    stats["unique_phrases"] = len(phrases)
    stats["fx_count"] = len(fx_norms)
    stats["lang_es"] = sum(1 for p in phrases if p["lang"] == "es")
    stats["lang_gl"] = sum(1 for p in phrases if p["lang"] == "gl")
    return phrases, stats


def main(argv=None):
    parser = argparse.ArgumentParser(
        description="Extrai frases faláveis únicas para pré-geração TTS v4."
    )
    parser.add_argument(
        "--repo",
        default=None,
        help="Raiz do repositório app-educacional (padrão: detecção automática).",
    )
    parser.add_argument(
        "--json",
        action="store_true",
        help="Imprime a lista de frases em JSON (utf-8).",
    )
    parser.add_argument(
        "--out",
        default=None,
        help="Opcional: salva o JSON extraído no arquivo indicado.",
    )
    args = parser.parse_args(argv)

    phrases, stats = extract_phrases(args.repo)

    if args.out:
        out_path = Path(args.out)
        out_path.parent.mkdir(parents=True, exist_ok=True)
        out_path.write_text(
            json.dumps(phrases, ensure_ascii=False, indent=2),
            encoding="utf-8",
        )

    if args.json:
        if hasattr(sys.stdout, "reconfigure"):
            sys.stdout.reconfigure(encoding="utf-8")
        print(json.dumps(phrases, ensure_ascii=False, indent=2))
    else:
        print(
            f"Exercícios: {stats['exercises']} | "
            f"Candidatos: {stats['candidates']} | "
            f"FX excluídas ({stats['fx_count']}): {stats['excluded_fx']} | "
            f"Duplicadas: {stats['duplicates']} | "
            f"Únicas: {stats['unique_phrases']} (es={stats['lang_es']}, gl={stats['lang_gl']})"
        )
        if args.out:
            print(f"JSON salvo em: {args.out}")


if __name__ == "__main__":
    main()
