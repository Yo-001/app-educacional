# DECISÕES — registro append-only

Não editar entrada antiga; mudança de rumo vira entrada nova que cita a anterior.

## DEC-001 · A Princesa é a Mía, promovida a tutora falante (2026-11-18)

**Decisão (Leonardo):** a personagem falante do app passa a ser a Mía — a foto real da menina
de vestido que já flutua pelo app — e o Gatuno deixa de ser tutor: vira a mascote dela.
**Motivo:** zero arte nova (já existe `mia.webp` + `mia-talk.webm` com alfa e lip-sync de 1,4 s);
a identidade visual já está no app; a criança ganha uma personagem, não um adesivo.
**Alternativas descartadas:** princesa ilustrada nova (exigiria geração de arte e reescrever o
lip-sync); Mía com roupa de princesa sobre a foto (retrabalho de arte sem ganho de função).
**Consequência:** `LINES`, cabeçalho, textos de introdução e chat passam a ter uma única voz;
o gato mantém presença visual e reação, sem fala. Ver `PLANO-PRINCESA.md`.

## DEC-002 · Níveis = curso → unidade → lição, com desbloqueio ≥80% e SRS (2026-11-18)

**Decisão:** adotar o modelo de currículo do registro mestre (`APP Educacional.md`, PARTE II)
como estrutura do app, com quatro invariantes: lição atômica com fechamento manual; desbloqueio
sequencial com média ≥80% na unidade anterior; repetição espaçada 1/3/7/21 dias; moeda não é nível.
**Motivo:** é o que o app prometia e nunca entregou — hoje `levelLine` sobe com moedas e o
conteúdo é um pool plano, sem lição nem progressão.
**Restrição de escopo:** nada de conteúdo inventado; `NIV-00` mapeia o que já existe antes de
qualquer JSON. Conteúdo gerado por IA fica fora do SRS.
**Consequência:** progresso passa a ter log append-only próprio; `state.stats` vira só exibição.
Ver `PLANO-NIVEIS.md`.

## DEC-003 · Os docs do repositório são a fonte de verdade do acompanhamento (2026-11-18)

**Decisão:** plano, backlog, estado em curso e decisões vivem em `docs/` neste repositório e são
atualizados **no mesmo commit** que muda comportamento. `APP Educacional.md` continua como
registro mestre do produto (pesquisa Buddy.ai/TalkPal, arquitetura ampla) e aponta para cá.
**Motivo:** acompanhamento preciso exige estado versionado junto do código que ele descreve;
documento em pasta solta (`Documents/`) desincroniza do HEAD sem ninguém notar.
**Consequência:** tarefa não registrada não existe; `feito` exige commit + prova.

## DEC-004 · Com exercício aberto, a princesa se planta (não vagueia) e a mascote reage em vez de falar (2026-11-18)

**Decisão:** enquanto há exercício aberto na aba *Ejercicios*, `#mia` recebe `.tutor` +
`body.mia-tutor`: fica fixa embaixo à direita, num tamanho maior, e a página reserva 290px
embaixo para ela não cobrir pergunta nem opções; fora dali volta a flutuar. A boca do
`#catSvg` deixa de ser o rosto da fala (`speak()` não usa mais `.talking`) e passa a ser
reação: `catCheer()` abre e fecha por 1,1s após cada resultado.
**Motivo:** a fala precisa de um rosto único (a princesa); o vagar aleatório cruzava sobre a
questão e o gato animado disputava a autoria da voz.
**Consequência:** `Mia.tutor(on)` vira a única fonte de verdade do modo, chamada por `syncTutor()`
em `setTab`/`startExercise`/fim de coleção/`btnBack`; a mascote continua na cabecera como
retrato com rótulo. Estados ricos da personagem ficam para PRC-02.

## DEC-005 · Só entra no app o exercício que se pode corrigir (2026-11-18)

**Decisão:** `escola_db.py export` grava `content/ejercicios-libro.json` só com exercícios que têm
resposta. Se a resposta estiver entre ≥3 opções, o exercício entra como escolha múltipla; caso
contrário entra como resposta escrita (`tipo:"escri"`, que o app já corrige com `answersMatch`).
O app carrega esse ficheiro e usa-o em 2 de cada 3 perguntas, com o gerador da matéria como reserva
(`SUBJECTS[k].gen` embrulhado uma vez no arranque).
**Motivo:** a extração antiga gravava `answer=NULL` e `difficulty=1` fixos, por isso 138 exercícios
nunca chegariam ao app; e sem opções inventadas não há como corrigir escolha múltipla.
**Consequência:** a cobertura passa a ser medida em "corrigíveis" (121 de 269 hoje) e matérias sem
resposta no texto (inglês, sociais) ficam de fora. O export também exige resposta curta (≤60 caracteres)
com letra ou número, porque o app compara uma resposta só; atividade de relacionar/colorear entra como
"aberta" e não chega ao app. Se o ficheiro não carregar, o app continua a funcionar com os geradores —
nada depende da rede.

## DEC-006 · Serviço dedicado `estudo-tts` em Cloud Run GPU + cache GCS privado (2026-11-23)

**Decisão:** publicar o serviço dedicado `estudo-tts` no Cloud Run (`europe-west1`, GPU NVIDIA L4,
`--no-gpu-zonal-redundancy`, `--min-instances=0`, `--max-instances=1`) executando `k2-fsa/OmniVoice`
com o perfil `mia_amostra2`, e conectar `index.html` a ele como `TTS_BACKEND_URL` para todas as abas
(com fallback ao servidor local apenas em `file:` / `localhost` / `127.0.0.1` e warm-up ao abrir o chat).
**Motivo:** permitir síntese de voz da Mía em qualquer dispositivo sem depender de servidor local,
mantendo custo zero em repouso (`min-instances=0`) e sem acordar a GPU em chamadas de texto/exame.
**Consequência:** o cache persistente e o áudio de referência ficam no bucket GCS privado
`gs://estudo-tts-cache-514315` montado em `/cache`, fora do repositório Git; `estudo-exames` segue
separado em CPU leve para `/chat`, `/ocr`, `/generate` e `/exam`; os 29 FX locais em `content/audio/fx/`
continuam gratuitos e instantâneos no cliente.

## DEC-007 · Vídeo explicativo apresentado pela Mía sobre erros da última sessão + mini-quiz (2026-11-23)

**Decisão:** implementar um estúdio explicativo in-app apresentado pela Mía (`POST /explain` em
`backend/app.py` + `estudo-tts` OmniVoice + lousa animada + mini-quiz pós-vídeo) para revisar os erros
da última sessão ao revisitar o app (~$0,12/mês em chamadas de texto/cache).
**Motivo:** entregar uma revisão audiovisual acolhedora, rápida e sob controle no cliente, aproveitando a
identidade da Mía e o serviço de voz já em produção, sem dependência frágil nem custo fixo elevado.
**Alternativas descartadas:** NotebookLM (sem API pública de consumidor e dependente de cookies frágeis);
APIs pagas de avatar 3D ($30–$105/mês, inviáveis para o orçamento do projeto).
**Consequência:** o fluxo de revisão fica integrado ao app com custo marginal mínimo; fica planejado o
upgrade `VID-02` (poses/clipes curtos extras transparentes VP9 alpha da Mía apresentadora) após validação
do teste comparativo das Opções 1/2/3.


## DEC-008 · Vídeo da Mía prioriza narrativa visual animada com mínimo de texto e legendas CC opcionais (2026-11-24)

**Decisão:** evoluir o roteiro de `POST /explain` (`lessonVer: 2`) e o palco `.vid-board` de `index.html` para exibir o mínimo de texto em tela (títulos de 2–4 palavras e rótulos curtos), priorizando ilustrações SVG temáticas animadas (`plants`, `animals`, `earth`, `math`, `words`, `stars`), fluxos visuais, comparações `❌ → ✅` e blocos matemáticos, com legendas (`CC`) ocultas por padrão e alternáveis no player.
**Motivo:** a criança já ouve a explicação completa pela voz da Mía; telas carregadas de texto cansam a leitura e reduzem a atenção aos 8 anos.
**Consequência:** `validate_lesson` normaliza o bloco `visual` por cena e `index.html` invalida roteiros antigos (`lessonVer !== 2`) em cache local.


## DEC-009 · Episódio cartoon unificado com cenários animados, analogias infantis e beats sincronizados (2026-11-24)

**Decisão:** evoluir `POST /explain` para `lessonVer: 3` usando `EXPLAIN_MODEL = "google/gemini-2.5-flash"` (com fallback para `openai/gpt-4o-mini`), estruturando 4 cenas (`intro` → `analogy` infantil → `apply` → `outro`) com `visual.beats` e `quiz` obrigatório; no `index.html`, substituir o palco dividido por um cinema cartoon unificado (`.vid-cinema`) com cenários SVG panorâmicos animados nos 6 temas, Mía + Gatuno no mesmo cenário, stickers sincronizados ao áudio (`normalizeBeat`, corrigindo `[object Object]`) e SFX leves em Web Audio API.
**Motivo:** telas divididas e escuras com texto escolar não prendiam a atenção da criança de 8 anos; analogias do cotidiano infantil + desenho animado contínuo tornam a revisão envolvente.
**Consequência:** roteiros antigos (`lessonVer !== 3`) são automaticamente regenerados e `test_explain_video.py` cobre o schema v3 e o fallback de modelo.

## DEC-010 · Chat/IA com Gemini Free principal + backup automático Vertex AI limitado a €3/mês (2026-12-06)

**Decisão:** substituir o OpenRouter (créditos esgotados e chave próxima do vencimento) pelo Gemini API Free Tier (`gemini-3.5-flash-lite` / `gemini-3.1-flash-lite`) como provedor principal em `backend/app.py`, com fallback automático para Vertex AI (`global`, `app-educacional-480001`) sujeito a trava rígida mensal de €3,00 persistida no GCS (`_budget/vertex-spend-YYYY-MM.json`), `--max-instances=2` no Cloud Run e orçamento GCP de €3/mês; atualizar `index.html` para não mascarar HTTP 429/5xx como falta de internet.
**Motivo:** manter custo zero no uso normal sem deixar o chat da Maitê fora do ar se a cota gratuita oscilar, garantindo proteção real contra gastos inesperados no Vertex AI.
**Consequência:** `estudo-exames` segue sem depender de VM nem de créditos pré-pagos do OpenRouter; `DEC-009` permanece histórico e `backend/app.py` passa a usar `MODEL` / `EXPLAIN_MODEL` no Gemini por padrão.

## DEC-011 · Sincronização na nuvem por código da família no bucket GCS existente (2026-12-10)

**Decisão:** implementar sincronização opcional na nuvem em `backend/app.py` reaproveitando o bucket GCS privado existente `estudo-tts-cache-514315` sob o prefixo `_sync/fam-<sha256>.json` (derivado do código da família `FAM-XXXX-XXXX`), com endpoints `POST /sync/push` e `POST /sync/pull`, proteção contra conflito via HTTP `409`, modo **somente leitura** quando aberto pelos pais (`?familia=...` / dispositivo dos pais) e `localStorage` mantido como fonte/cache offline no cliente.
**Motivo:** permitir que pais sem tempo acompanhem à distância o progresso e o diário de estudo da criança sem criar conta/login nem provisionar banco de dados pago adicional, evitando risco de sobrescrever dados da criança.
**Consequência:** `PAI-02` usa zero infraestrutura nova (apenas o bucket já montado/acessível pelo Cloud Run), o código bruto da família não vira nome de objeto no GCS (vai com hash SHA-256), pais visualizam os dados sem alterar o estado salvo e o app continua funcionando normalmente offline. Ver `PLANO-TUTORA-PAIS.md`.

## DEC-012 · Diário de sessões, relatório semanal e PIN local integrados ao sync familiar (2026-12-10)

**Decisão:** registrar o histórico de estudo em `sessionLog` (teto de 30 sessões, com tempo ativo calculado com teto de 5 min por pausa entre interações) e o boletim semanal integrados ao payload sincronizado pelo `PAI-02`, mantendo o PIN de acesso da aba Papás (`estudo_pin_v1`) armazenado exclusivamente no cliente (local no aparelho da criança), enquanto o modo `"parent"` remoto segue livre (sem exigir o PIN) e estritamente somente leitura.
**Motivo:** permitir que os pais consultem o tempo ativo real, os acertos/erros detalhados e o resumo semanal tanto no aparelho da criança quanto à distância via código da família, sem vazar ou sincronizar o PIN nem bloquear o link remoto somente leitura.
**Consequência:** `sessionLog` trafega e persiste normalmente no sync (`index.html` e `backend/app.py`), protegendo a aba Papás localmente contra edição acidental pela criança via `estudo_pin_v1` e mantendo a visualização remota dos pais desimpedida e segura. Ver `PLANO-TUTORA-PAIS.md`.

## DEC-013 · PWA auto-atualizável com ícone da Mía e links diretos ?crianca= / ?familia= (2026-12-10)

**Decisão:** transformar o app em uma PWA instalável (`manifest.json` + ícones `assets/icon-192.png` e `assets/icon-512.png` da Mía + registro em `index.html` com `updateViaCache: "none"`), usando `sw.js` em estratégia **network-first** com `cache: "no-cache"` que ignora requisições não-GET e chamadas cross-origin ao Cloud Run, além de suportar links de onboarding automático `?crianca=` (`mode: "child"`) e `?familia=` (`mode: "parent"`).
**Motivo:** permitir instalação direta na tela inicial de celulares/tablets da criança e dos pais com identidade da Mía, garantindo que publicações no GitHub Pages atualizem o app automaticamente sem prender versão antiga em cache nem interferir nas APIs/TTS no Cloud Run, e simplificando a vinculação do código familiar em 1 clique.
**Consequência:** ao abrir pelo link `?crianca=FAM-...` ou `?familia=FAM-...`, o app configura e sincroniza o respectivo modo (`child` ou `parent` somente leitura) limpando o parâmetro da URL, enquanto `sw.js` serve o conteúdo fresco da rede com fallback offline do `CacheStorage`.

## DEC-014 · Ocultação e bloqueio automático da aba Papás no modo criança vinculado (2026-12-10)

**Decisão:** quando o aparelho está vinculado via `?crianca=` (`mode: "child"`), o botão da aba Papás no `#nav` é ocultado automaticamente (`syncParentNavVisibility`), a aba passa a exigir PIN local ou desafio de adulto (`A × B`) em `#card-pa-lock` quando acessada, um atalho discreto de 5 toques em `#levelLine` permite abertura para manutenção pelos pais no aparelho da criança, e o modo `?familia=` (`mode: "parent"`) mantém a aba visível e livre.
**Motivo:** evitar que a criança explore, altere ou acione configurações e controles da área dos pais no próprio tablet/celular após a vinculação via `?crianca=`, sem impedir que os pais façam manutenção local quando necessário nem restringir o acesso remoto em `?familia=`.
**Consequência:** o `#nav` da criança fica limpo sem o botão Papás, qualquer acesso à aba no modo `child` exige autenticação via PIN ou multiplicação de adulto em `#card-pa-lock`, e os pais mantêm acesso discreto no aparelho da criança pelos 5 toques em `#levelLine` ou acesso direto pelo link `?familia=`.

## DEC-015 · Modo Dever de Casa ao Vivo com foto no chat e pistas progressivas nos exercícios (2026-12-10)

**Decisão:** evoluir `POST /chat` em `backend/app.py` para suportar `mode="homework"` (entrada multimodal com foto do dever de casa comprimida no cliente até 1,8 MB / limite de corpo de 2 MB no servidor) e `mode="hint"` (até 3 pistas progressivas faladas pela Mía via botão **"Me ajuda"** nos exercícios em `index.html`, sem nunca enviar o gabarito `curEx.a` no payload), contando ainda com fallback local determinístico por tipo de exercício caso a rede ou a IA falhem.
**Motivo:** permitir que a criança tire foto de uma tarefa do caderno/livro para receber orientação passo a passo no chat e obtenha ajuda contextual falada dentro dos exercícios sem entregar a resposta pronta nem depender de conexão contínua para pistas básicas.
**Consequência:** `TUT-01` reutiliza o endpoint `POST /chat` existente e o TTS da Mía sem criar infraestrutura nova, preserva a integridade pedagógica ao omitir `curEx.a` das requisições de pista e mantém o cache offline consistente via atualização em `sw.js`. Ver `PLANO-TUTORA-PAIS.md`.

## DEC-016 · Plano tranquilo até o exame com múltiplos exames, SRS e sync pai→filha (2026-12-11)

**Decisão:** implementar o planejador de múltiplos exames (`EXM-01`) em `index.html` e `backend/app.py` com teto diário fixo de 8 questões (~10–15 min de estudo), agenda de repetição espaçada nos intervalos `1/3/7/21` dias armazenada em `examSrs` com priorização automática de questões erradas e da prova com data mais próxima, e endpoint dedicado `POST /sync/plans` para sincronização no sentido pai→filha.
**Motivo:** separar `POST /sync/plans` de `POST /sync/push` garante que os pais possam cadastrar, editar ou remover exames remotamente sem risco de sobrescrever `state`, moedas ou `exDone` no dispositivo da criança, enquanto o teto de 8 questões e o SRS `1/3/7/21` mantêm o preparo constante e sem sobrecarga até o dia da prova.
**Consequência:** o dispositivo da criança baixa automaticamente a lista de exames planejada pelos pais preservando integralmente seu progresso local, os erros entram com prioridade na fila diária de estudo alinhada a `NIV-03`, e `test_sync.py` (9/9) + `test_exam_planner.js` (5/5) validam o contrato entre backend, sync e interface. Ver `PLANO-TUTORA-PAIS.md`.

## DEC-017 · Proxy de cache TTS no `estudo-exames` + Modal L4 (GPU snapshot) + pré-geração em lote no Colab (2026-12-14)

**Decisão:** evoluir `DEC-006` (`TTS-02`) colocando `estudo-exames` (`backend/app.py`) como proxy/cache central de `/tts` em 3 camadas (RAM `_tts_cache` → bucket GCS privado `gs://estudo-tts-cache-514315/mp3/<sha1>.mp3` → upstream GPU via `TTS_UPSTREAM_URL` apenas em cache miss), adotar o **Modal** (`backend-tts/modal_app.py`, GPU L4 com `scaledown_window=60` e `enable_gpu_snapshot=True`) como Opção A de upstream sob demanda, pré-gerar frases estáticas no **Google Colab** (`tools/colab-tts-batch/pregenerate_tts_colab.ipynb`) e manter documentadas as rotas alternativas de Plano B (RunPod Serverless, Fish Audio API, Cloud Run L4 apenas em miss e Gemini TTS).
**Motivo:** a medição real de 01–14/12/2026 no Cloud Run GPU L4 (`estudo-tts`) mostrou 20,6 min reais de áudio contra 559 min cobrados (**96,3% de ociosidade paga** pela janela de espera de ~15 min por ativação), tornando inviável manter a GPU acordada para frases repetidas e misses isolados.
**Consequência:** `index.html` passa a consumir `/tts` com cache hit imediato no GCS sem acordar GPU, a identidade vocal da Mía (`OmniVoice` + `mia_amostra2`) permanece preservada entre Colab, GCS e Modal, e o Plano B fica pronto em `docs/OTIMIZACAO-CUSTOS-TTS.md` caso seja necessário trocar o provedor de upstream sem alterar o frontend.

## DEC-018 · Versão de teste isolada Buddy Lab (LAB-01, 2026-12-17)

**Decisão:** criar um modo de laboratório isolado e reversível (`LAB-01`) ativado exclusivamente via `teste-buddy.html` ou `?lab=buddy` / `#lab=buddy`, carregando `lab/buddy-lab.css` e `lab/buddy-lab.js` sob demanda sem alterar `backend/app.py` nem modificar o comportamento padrão de `index.html` (ancorado na tag `pre-buddy-lab-20261217`), com `sw.js` atualizado para `estudo-pwa-v13` ignorando `/lab/` e `/teste-buddy.html`.
**Motivo:** validar em dispositivo real os 5 ajustes inspirados no Buddy.ai (`antiStall`, `clozeOpts`, `energyBar`, `gatunoTrio` e `highFiveBridge`) com risco zero de regressão para a versão em produção da Maitê e possibilidade de desligar ou isolar cada ajuste pelas 5 chaves liga/desliga (`localStorage["buddy_lab_flags_v1"]`, `?off=` / `?only=`).
**Consequência:** a versão padrão de `index.html` permanece integralmente preservada quando `lab=buddy` não está presente, cada um dos 5 módulos pode ser testado ou desativado individualmente na barra `#buddyLabBar`, e `test_buddy_lab.js` + `test_pwa.js` validam sintaxe, isolamento e os 5 comportamentos.

## DEC-019 · Escolha do Plano A (Godot 4) para versão em motor de videogame, agendada após renovação de cota (2026-12-17)

**Decisão:** adotar o **Godot 4** (licença MIT gratuita, APK ~20–35 MB) como motor de videogame (Plano A) para uma nova experiência de estudo ao vivo de **Mía + Gatuno** inspirada no Buddy.ai em modo `clean-room` (zero cópia de arte ou texto), tendo `docs/design/plano-a-motor-jogo.jpg` como referência visual, em pasta isolada `godot-app/` com início agendado para **segunda-feira, 21/12/2026 às 10:00 (`Europe/Madrid`)**, após a renovação integral da cota semanal (20/12 às 11:10).
**Motivo:** entregar cenário 3D/2.5D de castelo, animações cartoon com mola, lip-sync por amplitude de áudio e interação nativa por voz/toque sem custos de licença nem risco de regressão no PWA em produção.
**Consequência:** `index.html`, `sw.js` e `backend/app.py` permanecem 100% intactos em `main` até validação real no Xiaomi com a Maitê; o cliente Godot reutiliza todas as rotas de `estudo-exames` (`/health`, `/chat`, `/tts`, `/ocr`, `/exam`, `/generate`, `/explain`, `/sync/*`), os 29 MP3s locais em `content/audio/fx/` e os bancos `content/*.json`, mantendo a área dos pais na Web (`?familia=...`). Ver `PLANO-MOTOR-JOGO.md`.
