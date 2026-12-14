# Otimização de Custos TTS (`TTS-02`)

Registro da arquitetura de redução de custos de síntese de voz da Mía, diagnóstico de consumo no Cloud Run GPU, guias operacionais (Modal + Google Colab) e rotas alternativas (Plano B). Ver `DEC-017` em [DECISOES.md](DECISOES.md).

---

## 1. Diagnóstico Real (01–14/12/2026)

Na medição de produção entre **01/12/2026 e 14/12/2026** no serviço `estudo-tts` (Cloud Run GPU NVIDIA L4, `europe-west1`):

- **Áudio efetivamente sintetizado/útil:** `20,6 min` reais.
- **Tempo de GPU faturado:** `559 min` cobrados.
- **Ociosidade efetiva:** **96,3%** do tempo faturado correspondeu a instância L4 ociosa aguardando expirar a janela de inatividade (~15 min por ativação) e a aquecimentos repetidos, mesmo com `--min-instances=0`.

**Conclusão:** o problema não era o custo por segundo de inferência do `OmniVoice`, mas sim manter uma GPU L4 ligada em ociosidade para repetir frases estáticas e pequenos misses isolados.

---

## 2. Arquitetura Ativa (`TTS-02`)

Fluxo em produção:

```text
index.html (BACKEND_URL)
   │
   ▼  GET /tts?text=...  (e GET /tts/warm com cooldown)
estudo-exames (Cloud Run CPU leve — backend/app.py)
   ├─ 1) Cache em RAM (_tts_cache, teto 400 áudios)        ──► HIT: X-TTS-Cache: mem
   ├─ 2) Cache GCS privado (gs://estudo-tts-cache-514315/mp3/<sha1>.mp3) ──► HIT: X-TTS-Cache: gcs
   └─ 3) MISS: proxy HTTP(S) para TTS_UPSTREAM_URL         ──► HIT upstream: X-TTS-Cache: upstream
         (grava MP3 no GCS em background + popula RAM)
```

- **Chave determinística (`v4_gpu_fp16`):** `_tts_cache_key_v4(norm_text, lang)` em `backend/app.py` usa o mesmo algoritmo de normalização (`_normalize_tts_text_v4`), detecção de idioma (`gl`/`es`) e hash SHA-1 que `backend-tts/modal_app.py` e `tools/colab-tts-batch/extract_static_phrases.py`.
- **Fallback local/legacy:** se `TTS_UPSTREAM_URL` estiver vazio, `estudo-exames` recorre ao fluxo local (`_synth_tts`); em `index.html`, `FX_AUDIO` (29 arquivos locais em `content/audio/fx/`) continua resolvendo sem rede.

---

## 3. Guia Passo a Passo — Ativar Opção A: Modal (`backend-tts/modal_app.py`)

O serviço `estudo-tts-modal` roda `OmniVoice` (`k2-fsa/OmniVoice`, perfil `mia_amostra2`) em GPU L4 no Modal com `scaledown_window=60` (desliga em 60 s de ociosidade), `min_containers=0`, `max_containers=1`, `enable_memory_snapshot=True` e `enable_gpu_snapshot=True`.

1. **Instalar e autenticar a CLI do Modal:**
   ```bash
   pip install modal
   modal setup
   ```
2. **Enviar o áudio de referência da Mía para o volume persistente do Modal:**
   ```bash
   modal volume put estudo-tts-voice content/audio/raw/ref_clip_clean.wav /ref_clip_clean.wav
   ```
3. **(Opcional) Configurar token de autenticação:**
   Se desejar proteger o endpoint público do Modal, defina `TTS_UPSTREAM_TOKEN` no ambiente/secret do Modal e o mesmo valor em `estudo-exames`.
4. **Fazer o deploy do serviço TTS no Modal:**
   ```bash
   modal deploy backend-tts/modal_app.py
   ```
   Copie a URL ASGI gerada no formato `https://<workspace>--estudo-tts-modal-omnivoicetts-serve.modal.run`.
5. **Conectar o proxy `estudo-exames` ao upstream do Modal:**
   ```bash
   gcloud run services update estudo-exames --region=europe-west1 \
     --update-env-vars TTS_UPSTREAM_URL=https://<workspace>--estudo-tts-modal-omnivoicetts-serve.modal.run
   ```
   *(Se usar autenticação, incluir `,TTS_UPSTREAM_TOKEN=<token>`).*
6. **Validar em produção:**
   - `GET https://estudo-exames-gpk7iv2l7a-ew.a.run.app/health` deve retornar `"tts_proxy": true`.
   - Testar `GET .../tts?text=Prueba` duas vezes: a 1ª deve devolver `X-TTS-Cache: upstream` e a 2ª `X-TTS-Cache: mem` (ou `gcs` após reiniciar instância).
   - Confirmado o funcionamento, o serviço legado `estudo-tts` no Cloud Run pode ser mantido parado ou removido para evitar novos acionamentos diretos.

---

## 4. Guia Passo a Passo — Batch Gratuito no Google Colab

Use `tools/colab-tts-batch/pregenerate_tts_colab.ipynb` para pré-gerar todas as frases estáticas do app diretamente para `gs://estudo-tts-cache-514315/mp3/`, eliminando cache misses das falas conhecidas.

1. **Abrir o notebook no Colab e ativar GPU:**
   - Abra `tools/colab-tts-batch/pregenerate_tts_colab.ipynb` no Google Colab.
   - Em `Runtime -> Change runtime type`, selecione **T4 GPU** (ou **L4 GPU**).
2. **Célula 1 (`cell-1-setup`):**
   - Instala `ffmpeg`, `libsndfile1`, PyTorch (`cu126`), `omnivoice==0.2.1`, `pedalboard`, `soundfile` e `huggingface_hub`.
   - Clona/atualiza `https://github.com/Yo-001/app-educacional.git` em `/content/app-educacional` e baixa `k2-fsa/OmniVoice` para `/content/model`.
3. **Célula 2 (`cell-2-gcs-auth`):**
   - Executa `google.colab.auth.authenticate_user()` (usar conta com permissão no bucket `estudo-tts-cache-514315`).
   - Copia `ref_clip_clean.wav` para `/content/ref_clip_clean.wav` e lê os `.mp3` já presentes em `gs://estudo-tts-cache-514315/mp3/` para pular o que já está em cache.
4. **Célula 3 (`cell-3-extract`):**
   - Executa `tools/colab-tts-batch/extract_static_phrases.py --repo /content/app-educacional --json --out /content/phrases_all.json`.
   - Filtra apenas as chaves ausentes no GCS e grava `/content/phrases_todo.json`.
5. **Célula 4 (`cell-4-generate`):**
   - Carrega `OmniVoice` em `float16` na GPU e gera apenas as frases de `phrases_todo.json`, aplicando `trim_speech_padding`, `apply_mastering` (`pedalboard`), `normalize_audio` (`-2.0 dBFS`) e conversão MP3 (`libmp3lame -qscale:a 2`) em `/content/out_mp3/`.
6. **Célula 5 (`cell-5-upload`):**
   - Envia os novos arquivos para o bucket sem sobrescrever existentes (`gsutil -m ... cp -n /content/out_mp3/*.mp3 gs://estudo-tts-cache-514315/mp3/`), definindo `Content-Type: audio/mpeg` e `Cache-Control: public, max-age=604800`.

---

## 5. Rotas Alternativas (Plano B)

Caso a **Opção A (Modal)** não atenda em custo, latência de cold start ou operação, permanecem mapeadas as seguintes rotas de substituição (trocando apenas o upstream atrás de `estudo-exames`):

| Rota | Provedor / Arquitetura | Estimativa de Custo | Principais Características e Riscos |
|---|---|---|---|
| **Rota B — RunPod Serverless** | GPU `L4` ou `T4` serverless com `idleTimeout=5s` | **~€ 0,80–1,50/mês** | Mantém exatamente o mesmo modelo `OmniVoice` e voz da Mía com janela ociosa mínima (5 s). Exige imagem Docker compatível no RunPod e atualização de `TTS_UPSTREAM_URL` (ou adaptador de payload se usar endpoint `/runsync`). |
| **Rota C — Fish Audio API** | API gerenciada ($15 / 1M caracteres) | **~€ 0,30–1,00/mês** | **Zero cold start** e clonagem instantânea de voz sem gerenciar GPU. **Obrigatório validar a pronúncia e naturalidade em galego (`gl`) antes de trocar.** |
| **Rota D — Cloud Run L4 apenas como upstream de cache miss** | Serviço `estudo-tts` atual no Cloud Run (`europe-west1`) | **~€ 3–6/mês** | Sem conta externa (100% GCP); o proxy + cache GCS + pré-geração no Colab reduzem drasticamente os acionamentos da L4, porém cada cache miss ainda paga o idle window do Cloud Run. |
| **Rota E — Gemini TTS** | API Google Gemini TTS (100% GCP) | **<€ 0,50/mês** | Zero cold start e operação unificada no GCP, **porém sem clonagem fiel da voz da Mía** (altera a identidade vocal da tutora). |
