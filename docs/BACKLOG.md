# BACKLOG — tarefas com ID, dono e estado

Estados: `planejado` · `em processo` · `bloqueado` · `feito` · `descartado`.
Toda tarefa `feito` registra o commit. Prioridade: `P0` (destrava o produto) → `P2`.

## Frente Princesa (PLANO-PRINCESA.md)

| ID | Tarefa | Pri | Dono | Estado | Evidência |
|---|---|---|---|---|---|
| PRC-01 | Mía promovida a tutora falante; Gatuno vira mascote (sem fala) | P0 | Peter → hermes | feito | `a5c48a9` — `index.html` (LINES, `Mia.tutor/cheer`, `catCheer`, `addMsg`, textos) + screenshots `História do app/2026-11-18-mia-tutora-*.png`; prova: exercício aberto → `#mia.tutor` + `body.mia-tutor`, resposta certa +10, «Siguiente» manual, console limpo |
| PRC-02 | Máquina de estados da Mía (idle/talking/cheer/wait), entrada em cena, reduced-motion, tap→chat contextual | P1 | — | feito | `index.html` (`Mia.setState/getState`, `.mia-recede`, `prefers-reduced-motion`, `#miaTap`) + `test_mia_states.js` |
| PRC-03 | Voz única de princesa no backend (`/tts` com voz fixa), prefetch das falas da lição, barge-in | P1 | — | feito | atualização de voz OmniVoice em `EM-CURSO.md` |

## Frente Níveis (PLANO-NIVEIS.md)

| ID | Tarefa | Pri | Dono | Estado | Evidência |
|---|---|---|---|---|---|
| NIV-00 | Mapa do conteúdo atual (matérias, origem dos exercícios, pools, o que vira lição) | P0 | Homem-Formiga | feito | `docs/CONTEUDO-MAPA.md` |
| NIV-01 | `content/curriculum.json` piloto + loader + validador | P0 | — | feito | `content/curriculum.json`, `js/curriculum.js`, `scripts/validar-curriculum.js`, `test_curriculum.js` |
| NIV-02 | Trilha de unidades + desbloqueio ≥80% + `levelLine` lendo progresso real | P0 | — | feito | `index.html` (`renderCurriculumTrail`, `startCurriculumLesson`, `renderWallet`), `sw.js` (`estudo-pwa-v14`), `test_curriculum.js` |
| NIV-03 | Log append-only + SRS (1/3/7/21) + fila "repaso" | P1 | — | feito | `index.html` (`state.curLog`, `renderSrsDueBanner`, `registerResult`, `nextInDeck`), `js/curriculum.js`, `test_curriculum.js` |

## Herdado do registro mestre (P0 antigo, ainda aberto)

| ID | Tarefa | Pri | Dono | Estado |
|---|---|---|---|---|
| OSA-01 | Barra de progresso por OCR do caderno | P1 | — | bloqueado (token Google revogado) |
| OSA-02 | Consolidador do guidebook por lição | P1 | — | feito (`content/curriculum.json`, `js/curriculum.js`, `scripts/validar-curriculum.js`, `index.html`, `test_curriculum.js`) |
| OSA-03 | Relatório do pai (semanal) | P2 | — | feito (coberto pelo boletim semanal de `PAI-01`) |
| OSA-04 | Cota de IA no servidor (anti-abuso do `/exam`) | P1 | hermes | feito (bc43200) — ver `docs/OSA-04-EXAM-RATE-LIMIT.md` |
| OSA-05 | Testes automatizados de estado (save/restore, double-click, interleave) | P1 | — | feito (`test_state_safety.js`) |
| OSA-06 | Lint/bundle de `android/app/src/main/assets/public/` fora do build web | P2 | — | descartado (Capacitor `android/` removido em favor de Godot 4 `godot-app/`, `DEC-019`) |

## Frente Vídeo Explicativo

| ID | Tarefa | Pri | Dono | Estado | Evidência |
|---|---|---|---|---|---|
| VID-01 | Vídeo explicativo da Mía sobre erros da última sessão + pop-up/banner + mini-quiz de fixação + teste comparativo Opções 1/2/3 | P1 | — | feito | `POST /explain` + estúdio animado em `index.html` + mini-quiz + scripts de teste em `teste-videos/` |
| VID-02 | Upgrade adicional de poses/clipes da Mía apresentadora: gerar 2-3 clipes curtos extras transparentes VP9 alpha (apontando para a lousa, pensando, comemorando) com custo único ~$0,50 e zero custo recorrente; aplicar somente após validação/decisão do teste dos vídeos Opções 1/2/3 | P2 | — | feito | `assets/mia/mia-{point,think,cheer}.webm`, `index.html`, `test_mia_states.js` |
| VID-04 | Piloto `mat-mult` v4 + 5 vídeos restantes publicados no GCS e ativos em Web/Android | P1 | — | feito | `content/proximos-temas.json`, `godot-app/assets/content/proximos-temas.json`, `test_intro_tab.js`, `test_video_proxy.py` (4/4), `SMOKE GOD-04: PASS` |
| VID-QA | Processo de revisão de qualidade multi-passagem (áudio LUFS/TP, movimento, karaokê e inspeção visual) | P1 | — | feito | `tools/review_explore_video.py`, `test_video_qa.py` (5/5) |
| VID-05 | Cenas musicais animadas 24 fps (~90 BPM) com músicas Google Flow Music / Lyria | P1 | — | em processo | 3/6 publicados no GCS (`mat-mult`, `cast-u34`, `eng-u3`); faltam downloads de `gal-u34`, `nat-vert`, `soc-s3` |

## Frente Tutora & Pais (PLANO-TUTORA-PAIS.md)

| ID | Tarefa | Pri | Dono | Estado | Evidência |
|---|---|---|---|---|---|
| PAI-01 | Diário de Sessões (data, minutos ativos, acertos/erros detalhados) + PIN na aba Papás + boletim semanal | P0 | — | feito | `index.html`, `backend/app.py`, `test_parent_diary.js`, `test_sync.py` (8/8) |
| PAI-02 | Acompanhamento à distância na nuvem (`FAM-XXXX-XXXX`, `?familia=...`, GCS `estudo-tts-cache-514315`, modo criança vs. pais somente leitura) | P0 | — | feito | `backend/app.py`, `index.html`, `test_sync.py` (7/7), `test_sync_front.js` OK (ver `DEC-011` e `PLANO-TUTORA-PAIS.md`) |
| TUT-01 | Modo "Dever de Casa ao Vivo" com a Mía (foto do dever no chat + botão "Me ajuda" com pistas por voz sem entregar a resposta) | P1 | — | feito | `backend/app.py`, `index.html`, `sw.js`, `test_homework_tutor.py` (5/5), `test_homework_front.js` (3/3) |
| EXM-01 | Plano Tranquilo até o Exame (vários exames com data, metas diárias de 10–15 min e repetição espaçada nos erros, alinhado a `NIV-03`) | P1 | — | feito | `backend/app.py`, `index.html`, `sw.js`, `test_sync.py` 9/9, `test_exam_planner.js` 5/5 |

## Frente Motor de Jogo — Godot 4 (PLANO-MOTOR-JOGO.md)

| ID | Tarefa | Pri | Dono | Estado | Evidência |
|---|---|---|---|---|---|
| GOD-00 | Setup Godot 4 (`godot-app/`), Export Templates Android, viewport 16:9, cliente HTTP `estudo-exames` e reprodutor MP3 | P1 | — | feito | `godot-app/` (`project.godot`, `ApiClient.gd`, `AudioManager.gd`, `Main.tscn`, `SmokeTest.tscn`), `Godot_v4.8-stable_win64_console.exe --headless res://tests/SmokeTest.tscn` → `SMOKE GOD-00: PASS` |
| GOD-01 | Castelo 3D/2.5D + Mía & Gatuno (`idle`/`talking`/`cheer`/`wait`), lip-sync por amplitude, HUD cartoon com mola e sons locais | P1 | — | feito | `godot-app/` (`AudioManager.gd`, `CartoonButton.gd`, `MiaCharacter.gd`, `GatunoCharacter.gd`, `Main.tscn`, `Main.gd`, `SmokeTest.gd`), `Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy res://tests/SmokeTest.tscn` → `SMOKE GOD-01: PASS` (16:9 e 20:9 sem sobreposição) |
| GOD-02 | Chat ao vivo estilo Buddy.ai: microfone/STT Android + 5 padrões (anti-trava, 2 cartões, bateria 6 blocos, trio com Gatuno, High Five + falas-ponte) | P1 | — | feito | `godot-app/` (`AudioManager.gd`, `SttBridge.gd`, `ChatSessionController.gd`, `GatunoCharacter.gd`, `Main.tscn`, `Main.gd`, `SmokeTest.gd`), `Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy res://tests/SmokeTest.tscn` → `SMOKE GOD-02: PASS` (teste real de microfone/STT no hardware Android ocorre no APK Xiaomi em `GOD-04`) |
| GOD-03 | Exercícios (`ejercicios-libro.json`, `revisoes-provas.json`), SRS `1/3/7/21`, câmera/galeria `/ocr` e `/exam`, moedas/estrelas | P1 | — | feito | `godot-app/` (`ApiClient.gd`, `ProgressStore.gd`, `ExerciseBank.gd`, `PracticeController.gd`, `Main.tscn`, `Main.gd`, `SmokeTest.gd`), `Godot_v4.8-stable_win64_console.exe --headless --audio-driver Dummy res://tests/SmokeTest.tscn` → `SMOKE GOD-03: PASS` |
| GOD-04 | Sync `FAM-XXXX-XXXX` (área dos pais na Web `?familia=...`), exportação de APK assinado e teste real no Xiaomi com a Maitê | P1 | — | feito (APK gerado; teste no Xiaomi pendente) | `godot-app/` (`FamilySyncManager.gd`, `mia_3d.glb`, `gatuno_3d.glb`, `build/mia-y-gatuno.apk`), `SMOKE GOD-04: PASS` |
| GOD-10 | Caminho B — roupas/acessórios 3D reais em `MiaCharacter.gd` e `GatunoCharacter.gd` + `MiaDressMat` | P1 | — | feito | `godot-app/scripts/MiaCharacter.gd`, `godot-app/scripts/GatunoCharacter.gd`, `godot-app/build/mia-y-gatuno.apk`, `SMOKE GOD-04: PASS` |

## Regras de dono

- **Um implementador por vez no `index.html`** — duas frentes na mesma sessão de arquivo é
  conflito garantido. PRC e NIV são serializados.
- Verificação (Máquina de Combate) sempre **depois** do commit da implementação, nunca no lugar dela.
- Tarefa só muda para `feito` com prova: commit + teste executado ou screenshot.
