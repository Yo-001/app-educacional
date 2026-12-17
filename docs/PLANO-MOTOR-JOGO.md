# PLANO MOTOR DE JOGO (Plano A) — Godot 4 (Mía + Gatuno)

> **Status:** Planejado · **Decisão:** `DEC-019`
> **Início agendado:** Segunda-feira, **21/12/2026 às 10:00 (`Europe/Madrid`)**, após renovação integral da cota semanal (20/12 às 11:10).
> **Escopo isolado:** Nova pasta `godot-app/` no repositório; **PWA atual (`index.html`, `sw.js`) e backend (`backend/app.py`) permanecem 100% intactos em `main` até validação real com a Maitê.**

---

## 1. Objetivo & Decisão (`DEC-019`)

Construir a versão nativa em motor de videogame (**Godot 4**, licença MIT gratuita, sem royalties, APK estimado em ~20–35 MB) da experiência de estudo ao vivo com **Mía + Gatuno**, inspirada na fluidez e presença cênica do **Buddy.ai** em desenvolvimento **clean-room** (zero cópia de arte, áudio, nomes ou texto).

- **Por que Godot 4 (Plano A):** entrega física de botões cartoon (mola/escala), câmera 3D/2.5D no castelo, lip-sync por amplitude de áudio e integração nativa de voz/toque sem peso de engine proprietária nem risco de quebra do PWA atual.
- **Convivência segura:** o PWA (`index.html`) segue em produção no GitHub Pages como canal oficial da Maitê e dos pais até o APK em Godot 4 passar por teste real no Xiaomi.

---

## 2. Referência Visual

- **Conceito aprovado:** [`docs/design/plano-a-motor-jogo.jpg`](design/plano-a-motor-jogo.jpg)
- **Elementos-chave da cena:**
  - Palco de **castelo 3D/2.5D** acolhedor e iluminado, sem poluição visual.
  - **Mía** como tutora principal em primeiro plano com **Gatuno** ao lado como mascote reativo.
  - **HUD cartoon superior:** barra de **estrelas** (progresso da sessão), contador de **moedas** e **bateria visual de energia** (6 blocos).
  - **Zona inferior de interação:** botão grande de **microfone ciano** ao centro, **legenda sincronizada** legível e **2 cartões grandes** (toque ou resposta por voz) para completar frases e escolhas rápidas.

---

## 3. Reuso 100% do Backend & Assets Existentes

Zero infraestrutura nova na nuvem: o cliente Godot 4 consome exatamente os mesmos endpoints de `estudo-exames` (Cloud Run `europe-west1`) e empacota/consome os conteúdos já versionados no repositório:

| Recurso | Origem | Uso no Godot 4 |
|---|---|---|
| Saúde do serviço | `GET /health` | Warm-up inicial e verificação de conectividade |
| Tutora IA / Pistas / Dever | `POST /chat` | `mode`: `""` (conversa), `"homework"` (foto do dever), `"hint"` (pistas sem gabarito); `context <= 200` caracteres |
| Voz da Mía | `GET /tts?text=...` | Voz fixa `mia_amostra2` via cache GCS + proxy em `estudo-exames` |
| Leitura e Provas IA | `POST /ocr`, `POST /exam`, `POST /generate`, `POST /explain` | Digitalização de folha/caderno, geração de questões e explicações |
| Sincronização Familiar | `POST /sync/pull`, `POST /sync/push`, `POST /sync/plans` | Estado, moedas, diário e planos de prova via código `FAM-XXXX-XXXX` |
| Efeitos e falas locais | `content/audio/fx/*.mp3` (29 arquivos) | Feedback instantâneo e falas-ponte em cache local (custo zero) |
| Bancos de conteúdo | `content/ejercicios-libro.json`, `content/revisoes-provas.json`, `content/proximos-temas.json` | Questões reais do livro e revisões de prova |

---

## 4. Pré-requisitos Dia 0 (`GOD-00`)

Antes de abrir o primeiro commit de código Godot em 21/12/2026:

1. Instalar **Godot 4.x Standard** (versão estável atual, GDScript) no Windows.
2. Instalar **Godot Export Templates** compatíveis com a versão escolhida (para exportação Android).
3. Configurar **Android SDK + JDK 17** nas preferências de exportação do Godot, reaproveitando o ADB já presente em `C:\platform-tools\adb.exe`.
4. Confirmar dispositivo Xiaomi conectado via `adb devices` para deploy direto por USB.

---

## 5. Fases & Critérios de Aceite Verificáveis

### `GOD-00` — Setup & Esqueleto (21/12/2026)
- **Escopo:** criar projeto isolado em `godot-app/` mantendo `index.html`, `sw.js` e `backend/app.py` intocados.
- **Entregas:**
  - Cena raiz com viewport **16:9 responsivo** (stretch `canvas_items` / `expand`) adaptado a telas mobile/tablet.
  - Autoload HTTP (`ApiClient`) conectado a `estudo-exames` (`/health`, `/chat`, `/tts`).
  - Reprodutor MP3 funcional tocando arquivos locais de `content/audio/fx/*.mp3` e stream MP3 retornado por `/tts`.
- **Critério de aceite:** cena abre no editor e no Android (ou preview desktop), `GET /health` retorna `200`, 1 FX local e 1 resposta de `/tts?text=...` tocam sem travar a UI.

### `GOD-01` — Castelo + Mía & Gatuno + HUD Cartoon + Voz
- **Escopo:** montar o palco visual de `docs/design/plano-a-motor-jogo.jpg` e a presença viva das personagens.
- **Entregas:**
  - Cenário do **castelo 3D/2.5D** com iluminação suave.
  - Personagens **Mía + Gatuno** com máquina de estados explícita: `idle`, `talking`, `cheer`, `wait`.
  - **Lip-sync por amplitude de áudio** (bus de áudio / espectro do `AudioStreamPlayer` modulando boca/expressão da Mía durante `/tts` e FX).
  - **HUD cartoon** (estrelas, moedas, botões com animação elástica/mola e som local no toque).
- **Critério de aceite:** alternar `idle → talking → cheer → wait` sincronizado com áudio real; todos os botões respondem com mola + FX local e zero sobreposição de sprites em 16:9 e 20:9.

### `GOD-02` — Chat ao Vivo estilo Buddy.ai
- **Escopo:** portar e evoluir para motor nativo a experiência de fala contínua e os 5 padrões validados no Buddy Lab (`LAB-01`).
- **Entregas:**
  - Integração de **microfone / STT nativo Android** (com pausa automática durante fala da Mía para zero eco).
  - **Padrão 1 — Anti-trava:** recuperação gentil em silêncio prolongado ou erro de rede/STT com convite curto falado.
  - **Padrão 2 — Completar frases:** **2 cartões grandes** na base respondíveis por **toque ou voz** + **legenda sincronizada**.
  - **Padrão 3 — Bateria visual de energia:** barra de **6 blocos** que consome por turno e conduz ao **encerramento suave** celebrando as conquistas.
  - **Padrão 4 — Interação a 3 com Gatuno:** Gatuno reage visualmente e por FX curtos sem nunca sobrepor a voz da Mía.
  - **Padrão 5 — High Five + falas-ponte em cache:** toque de comemoração e respostas imediatas pré-cacheadas enquanto `/chat` + `/tts` carregam.
- **Critério de aceite:** sessão completa de 6 blocos no Xiaomi usando microfone ciano e cartões grandes, sem eco, sem travar em silêncio e sem sobreposição de áudio entre Mía e Gatuno.

### `GOD-03` — Exercícios, Provas e Deveres
- **Escopo:** conectar o núcleo pedagógico e de recompensas ao jogo.
- **Entregas:**
  - Carregamento de `content/ejercicios-libro.json` e `content/revisoes-provas.json` com fila de **repetição espaçada SRS (`1/3/7/21`)** priorizando erros.
  - Captura por **câmera/galeria Android** enviada para `POST /ocr`, `POST /exam` e `POST /chat` (`mode="homework"`), além do botão de pista (`mode="hint"`).
  - Atualização de **moedas e estrelas** com celebração animada de Mía e Gatuno.
- **Critério de aceite:** resolver uma sequência mista (livro + revisão), enviar 1 foto de dever/prova para o backend recebendo resposta falada e persistir moedas/progresso SRS localmente.

### `GOD-04` — Área dos Pais, Sync & APK no Xiaomi
- **Escopo:** fechamento de ciclo familiar e entrega instalável para teste com a criança.
- **Entregas:**
  - Integração com `POST /sync/pull`, `POST /sync/push` e `POST /sync/plans` usando código familiar `FAM-XXXX-XXXX`.
  - **Área dos pais mantida na Web (`?familia=...`)** com link/QR ou acesso direto — evitando portar formulários densos para telas de jogo.
  - Exportação de **APK assinado** (keystore de release/teste controlada) e instalação via `C:\platform-tools\adb.exe` no Xiaomi.
- **Critério de aceite:** APK instalado no Xiaomi sincroniza progresso e planos com `?familia=...` na Web, sem regressão no PWA atual, aprovado em sessão real com a Maitê.

---

## 6. Riscos & Mitigações

| Risco | Impacto | Mitigação |
|---|---|---|
| Plugins Android para microfone (STT) e câmera/galeria no Godot 4 | Atraso em `GOD-02` / `GOD-03` ou incompatibilidade de API Android | Validar plugin/bridge Android mínimo já no início de `GOD-02` e manter fallback de digitação/2 cartões e seletor de arquivo nativo do SO |
| Retrabalho de UI em formulários densos da área dos pais (público 50–60+) | Alto custo de layout em Godot sem ganho para a criança | **Recomendado:** manter a área dos pais 100% no PWA Web (`?familia=...`) consumindo o mesmo `/sync/*` |
| Regressão no app em uso diário pela Maitê | Perda da ferramenta atual em produção | Isolar tudo em `godot-app/` mantendo `index.html`, `sw.js` e `backend/app.py` intactos em `main` até aprovação final |
| Latência percebida entre fala da criança e resposta `/chat` + `/tts` | Quebra de ritmo infantil | Reusar falas-ponte locais em `content/audio/fx/*.mp3` e cache GCS do `/tts` com `context <= 200` |
