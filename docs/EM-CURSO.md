# EM CURSO — o que está acontecendo agora

Atualizado em 2026-11-18. Base: `029ca95` + `docs/`.

## Em processo

| ID | Quem | Faz o quê | Começou | Onde ver |
|---|---|---|---|---|
| NIV-00 | Homem-Formiga | Mapa do conteúdo atual para o modelo de níveis | 18/11 | `docs/CONTEUDO-MAPA.md` |

## Fechado nesta rodada

| ID | Quem | Resultado | Prova |
|---|---|---|---|
| OSA-04 | hermes | Cota de IA por IP no `/exam` (30/h, mesmo mecanismo do `/generate`); docs de desenho/teste/monitorização | `test_exam_rate_limit.py` (200 → 429); commit `bc43200` |
| — | hermes | README raiz do repositório + `docs/README.md` corrigido (o backend é stdlib, não Flask); doc duplicado do OSA-04 consolidado em `docs/` | commit de docs desta rodada |
| GAT-01 | hermes | Gatuno em colo do avatar da Mía enquanto fala, com balão de onomatopeias | commit de código desta rodada |
| UNI-01 | hermes | `escola-ocr` unificado no repo do app em `tools/escola-ocr/` (código versionado; fotos, `state/` e `escola.db` fora do git); chave lida de `OPENROUTER_API_KEY` | `python escola_db.py stats` a partir do novo caminho: 5 matérias, 47 páginas, 97 exercícios |
| PRC-01 | hermes (subagente interrompido no meio; CSS/cabeçalho aproveitados, JS feito na sessão) | Mía tutora falante, Gatuno mascote sem fala, textos/chat/cabeçalho | exercício real no navegador: `#mia.tutor`+`body.mia-tutor`, +10 moedas, «Siguiente» não avança sozinho, `#catSvg` reage (`cheer`) sem `talking`, vídeo da Mía para quando o áudio para, console vazio; screenshots em `História do app/` |
| OSA-05 | hermes | Base do livro passa a alimentar o app: `respuesta`/`dificultad` guardados na extração (antes `answer=NULL` e `1` fixos), extração por matéria (`extract.py redo <matéria>`) e `escola_db.py export` → `content/ejercicios-libro.json`; o export só deixa passar o que o app consegue corrigir (resposta curta com letra/número) | 269 exercícios na base, **121 corrigíveis** (mates 78, castelhano 38, galego 5); no navegador: escolha múltipla do livro («El prefijo 'des—' indica:» → «¡Muy bien!»), resposta escrita (`6+6` → `12`) e leitura de número («3.617» → «tres mil seiscientos diecisiete») |
| PRC-03 | — | Atualização da voz da Mía (Amostra 2 limpa `ref_clip_clean.wav` em fp32, remoção total de `edge-tts`/`speechSynthesis`, aba Mía com `speakChat` + boas-vindas pré-geradas + deploy GitHub Pages & Cloud Run) | `py_compile`, validação de `voice-profile.json` (29 arquivos) e `normFxKey` |
| TTS-01 | — | Publicação do serviço `estudo-tts` (Cloud Run NVIDIA L4 GPU + cache GCS privado `gs://estudo-tts-cache-514315`) e conexão de `index.html` ao TTS na nuvem para todas as abas (fallback local só em file/localhost + `warmCloudTTS()` ao abrir chat) | `GET /health` 200 OK (`device: cuda`, `tts_engine: omnivoice`), `node --check` do `<script>` de `index.html` |
| VID-01 | — | Vídeo explicativo da Mía sobre erros da última sessão (`POST /explain` + estúdio animado com lousa + pop-up/banner de revisita + mini-quiz de fixação + teste comparativo Opções 1/2/3) | implementação + suíte de geração/comparação em `teste-videos/` |
| SIM-01 | — | Sons próprios dos animais no minijogo **Simón Gatuno** (🐱 miau, 🐸 croac, 🦋 bater de asas + sinos, 🐝 zumbido + feedback acerto/erro) + modo **Genius** circular com rondas contínuas automáticas até errar, ritmo progressivo e recorde salvo (`state.simonBest`) | verificação sintática JS + teste unitário de Web Audio/fluxo em Node + deploy no GitHub Pages |
| CHAT-01 | — | Correção do erro no chat da Mía (OpenRouter sem saldo): provedor principal alterado para Gemini Free (`gemini-3.5-flash-lite`) com backup automático no Vertex AI (`app-educacional-480001`, trava rígida de €3/mês em GCS + alerta GCP) e distinção no front entre erro do servidor (429/5xx) e falha de rede | py_compile, unittest (test_chat_provider + suíte existente), node --check, /health e POST /chat ao vivo |
| CHAT-02 | — | Correção de eco no chat de voz da Mía (`index.html`): `SpeechRecognition` pausado/abortado (`rec.abort()` + `recGen`) durante todo o turno de resposta (`chatBusy`, `miaSpeaking`, `speechPlaying`) e cauda de eco de 1,2 s, filtro conservador para eco atrasado e desligamento automático do microfone ao sair da aba Mía | `node --check` nos `<script>` de `index.html`, `node test_voice_echo.js` e verificação ao vivo no GitHub Pages |
| PAI-02 | — | Acompanhamento à distância na nuvem (`FAM-XXXX-XXXX`, `?familia=...`, GCS `estudo-tts-cache-514315`, modo criança vs. pais somente leitura) | `backend/app.py`, `index.html`, `test_sync.py` (7/7), `test_sync_front.js` OK |
| PAI-01 | — | Diário de Sessões (data, minutos ativos, acertos/erros detalhados) + PIN na aba Papás + boletim semanal | `index.html`, `backend/app.py`, `test_parent_diary.js`, `test_sync.py` (8/8) |
| PWA-01 | — | PWA auto-atualizável (`manifest.json`, ícones da Mía `assets/icon-192.png` / `assets/icon-512.png`, `sw.js` network-first com `no-cache`) + links diretos `?crianca=` e `?familia=` | `manifest.json`, `sw.js`, `index.html`, `assets/icon-192.png`, `assets/icon-512.png`, `test_pwa.js` |
| PAI-03 | — | Ocultação do botão Papás no `#nav` (`syncParentNavVisibility`) e bloqueio automático da aba com PIN ou desafio de adulto (`A × B`) em `#card-pa-lock` no modo `child` (`?crianca=`), com atalho discreto de 5 toques em `#levelLine` para manutenção; modo `parent` (`?familia=`) livre | `index.html`, `docs/DECISOES.md` (`DEC-014`) |
| TUT-01 | — | Modo "Dever de Casa ao Vivo" com a Mía: envio de foto do dever no chat (`POST /chat` com `mode="homework"`) e botão **"Me ajuda"** nos exercícios (`mode="hint"`, até 3 pistas progressivas faladas sem revelar o gabarito `curEx.a`), com fallback local | `backend/app.py`, `index.html`, `sw.js`, `test_homework_tutor.py` (5/5), `test_homework_front.js` (3/3), `docs/DECISOES.md` (`DEC-015`) |
| EXM-01 | — | Plano Tranquilo até o Exame: cadastro de múltiplos exames com matéria/data, metas diárias com teto de 8 questões (~10–15 min), repetição espaçada `1/3/7/21` dias (`examSrs`) priorizando erros e prova mais próxima, e sync pai→filha via `POST /sync/plans` | `backend/app.py`, `index.html`, `sw.js`, `test_sync.py` (9/9), `test_exam_planner.js` (5/5), `docs/DECISOES.md` (`DEC-016`) |
| EXM-02 | — | Reformulação da tela "Preparar uma prova" na aba Papás em 3 passos guiados (acessível 50–60+), botões separados para câmera/galeria com leitura acumulativa e modos flexíveis (só fotos, só matéria/temas ou ambos) | node test_exam_planner.js (6/6), suíte JS completa OK, sw.js v6 |
| TTS-02 | — | Otimização de custos TTS: proxy/cache GCS em `estudo-exames` (`backend/app.py`), upstream sob demanda no Modal L4 (`backend-tts/modal_app.py`), notebook de pré-geração em lote no Colab (`tools/colab-tts-batch/pregenerate_tts_colab.ipynb`) e guia/Plano B (`docs/OTIMIZACAO-CUSTOS-TTS.md`) | `docs/OTIMIZACAO-CUSTOS-TTS.md`, `docs/DECISOES.md` (`DEC-017`) |
| LAB-01 | — | Versão de teste isolada Buddy Lab (`?lab=buddy` / `teste-buddy.html`): 5 ajustes reversíveis com chaves independentes (`antiStall`, `clozeOpts`, `energyBar`, `gatunoTrio`, `highFiveBridge`) em `lab/buddy-lab.js` + `lab/buddy-lab.css` e `sw.js` v13, sem alterar `backend/app.py` nem a experiência padrão de `index.html` | `node test_buddy_lab.js`, `node test_pwa.js`, `docs/DECISOES.md` (`DEC-018`) |
| GOD-00 | — | Setup Godot 4.8 (`godot-app/`), viewport 1280×720 GL Compatibility, `ApiClient.gd` (`/health`, `/chat`, `/tts` com cache 40), `AudioManager.gd` (FX local + MP3), `Main.tscn` e `SmokeTest.tscn` | `Godot_v4.8-stable_win64_console.exe --headless res://tests/SmokeTest.tscn` → `SMOKE GOD-00: PASS` |
| GOD-01 | — | Palco do castelo (`castle_room.jpg`), `MiaCharacter` & `GatunoCharacter` (`IDLE`/`TALKING`/`CHEER`/`WAIT`, Gatuno acariciável com `meow_soft` + `♥`), bus `"Voice"` com `AudioEffectSpectrumAnalyzer` (`get_voice_amplitude`/`get_mouth_level`), `CartoonButton` com mola + `btn_pop`, HUD cartoon (3 estrelas, moedas, bateria 6 blocos, legenda, mic ciano e overlay Diag) | `Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy res://tests/SmokeTest.tscn` → `SMOKE GOD-01: PASS` |
| GOD-02 | — | Chat ao vivo estilo Buddy.ai: `SttBridge.gd` (singleton Android + fallback desktop/toque + bloqueio de eco), `ChatSessionController.gd` (FSM + epoch guard, falas-ponte, extração cloze 2 cartões, bateria 6 blocos, trio com Gatuno, anti-trava 5s/11s, High Five + descanso), overlays em `Main.tscn`/`Main.gd` e `AudioManager.gd` (`play_bridge_fx`/`play_sfx_wav_if_quiet`). Teste real de microfone/STT no hardware Android fica para o APK Xiaomi em `GOD-04` | `Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy res://tests/SmokeTest.tscn` → `SMOKE GOD-02: PASS` |
| GOD-03 | — | Exercícios, provas e deveres no Godot 4: `ApiClient.gd` (`send_ocr`, `send_exam`, `image_file_to_data_url`, `send_chat` com `image`/`exercise`), `ProgressStore.gd` (SRS `1/3/7/21`, moedas/estrelas persistentes), `ExerciseBank.gd` (`ejercicios-libro.json`, `revisoes-provas.json`, fila SRS mista, 2 cartões, normalização ES/GL), `PracticeController.gd` (`hint`, `homework`, `/ocr`→`/exam`) e UI em `Main.tscn`/`Main.gd` (`ModeButton`, `PhotoButton`, `HintButton`, `PhotoOverlay`, `PhotoFileDialog`) | `Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy res://tests/SmokeTest.tscn` → `SMOKE GOD-03: PASS` |
| GOD-05 | — | Microfone contínuo Android no Chat Livre (`BigMicButton` em `Screen.CHAT`): `AudioStreamMicrophone` + `AudioEffectCapture` em bus `"Mic"` mudo, permissão runtime `RECORD_AUDIO`, VAD adaptativo + WAV PCM16 16 kHz, novo `POST /stt` com trava de silêncio e reabertura automática pós-fala da Mía sem eco; APK assinado regenerado | `test_stt.py` (6/6), `SMOKE GOD-04: PASS`, Cloud Run `estudo-exames` `/stt` ao vivo + `godot-app/build/mia-y-gatuno.apk` |
| GOD-06 | — | Adaptação das abas do site no app Android (Onda 1): Home Hub 2×4 + `Wave1TabsUI.gd` à direita (Mía & Gatuno 3D sempre visíveis à esquerda), **Ejercicios** (6 matérias + Práctica mixta + Relámpago 12), **Explorar** (`proximos-temas.json` 6 temas + player de cenas com voz da Mía + Mini-Quiz + `intro_done`), **Repaso** (planos dos pais + 5 blocos de `revisoes-provas.json`), **Tienda** (4 categorias + compra/equipar + badges visuais ao vivo + sync `owned`/`worn`) e **Papás** protegido por desafio adulto `A × B` + boletim + link Web | `SmokeTest.tscn` (10 telas em 16:9 e 20:9 + testes `WAVE-1`) → `SMOKE GOD-04: PASS` + APK assinado `godot-app/build/mia-y-gatuno.apk` |

## Bloqueado

| Item | Bloqueio | Evidência | Desbloqueia com |
|---|---|---|---|
| Pipeline OCR do caderno (OSA-01, escola-ocr) | Refresh token do Google revogado (`400 invalid_grant`) | `POST oauth2.googleapis.com/token` com `google_token.json` | Leonardo aprovar a tela de consentimento + publicar o app OAuth (em *Testing* o token morre em 7 dias) |
| "Organização por níveis" completa (NIV-01+) | Falta o mapa do conteúdo (NIV-00) | Nenhum `curriculum.json`; conteúdo nasce no pool local + IA | NIV-00 entregue |
| APK Android (AND-01) | Plano escrito, execução não autorizada | `docs/PLANO-ANDROID.md` (plano do Hulk, revisto) | Leonardo mandar começar; antes disso, fechar as 5 decisões do §3 do plano |

## Próximo na fila (ordem decidida)

1. **GOD-04 (Plano A — Godot 4)** (depende de `GOD-03` concluído): Sync `FAM-XXXX-XXXX` (área dos pais na Web `?familia=...`), exportação de APK assinado e teste real no Xiaomi com a Maitê — ver `docs/PLANO-MOTOR-JOGO.md`.
2. **NIV-00** fecha → revisão do mapa → **NIV-01** (JSON piloto + loader + validador).
3. **PRC-02/03** em paralelo a NIV-01 (não tocam o mesmo trecho: estados da personagem vs. loader de conteúdo) — só depois de PRC-01 fechar, porque as duas mexem em `index.html`.
4. **OSA-05** (testes de estado) antes de NIV-02, para o desbloqueio não virar regressão silenciosa.
5. **VID-02** (poses/clipes VP9 alpha extras da Mía apresentadora) — aguardando validação do teste dos vídeos Opções 1/2/3 (`VID-01`).

## Não começar sem decisão do Leonardo

- Publicar o app OAuth como *In production* (evita reautorizar a cada 7 dias).
- Escopo do piloto NIV-01: qual matéria entra primeiro.
- Voz da princesa em `PRC-03`: manter a voz atual do `/tts` ou trocar por voz feminina fixa (custo/latência iguais).
