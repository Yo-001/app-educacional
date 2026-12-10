# PLANO — Tutora & Pais (`PAI` · `TUT` · `EXM`)

Plano para ajudar pais sem tempo a acompanhar o estudo diário dos filhos com tutora IA em tempo real (dever de casa), preparação tranquila para exames e registro completo de atividade e desenvolvimento.

## 1. Itens priorizados e escopo enxuto

| ID | Item | Pri | Estado | Escopo enxuto |
|---|---|---|---|---|
| `PAI-01` | **Item 1 · Diário de Sessões e Relatório dos Pais com PIN** | P0 | `planejado` | Histórico local de sessões (data, minutos ativos, matéria, acertos/erros detalhados por questão), proteção por PIN na aba **Papás** e boletim semanal consolidado (absorve `OSA-03`). |
| `PAI-02` | **Item 2 · Acompanhamento à Distância (Sincronização na Nuvem)** | P0 | `em processo` | Código da família (`FAM-XXXX-XXXX`), link direto `?familia=...`, persistência no bucket GCS privado `estudo-tts-cache-514315` (`DEC-011`), modo criança (envio automático) vs. modo pais (somente leitura) com `localStorage` como cache offline. |
| `TUT-01` | **Item 3 · Modo "Dever de Casa ao Vivo" com a Mía** | P1 | `planejado` | Foto do dever de casa direto no chat + botão **"Me ajuda"** nos exercícios para a Mía dar pistas progressivas por voz/texto sem entregar a resposta pronta. |
| `EXM-01` | **Item 4 · Plano Tranquilo até o Exame** | P1 | `planejado` | Cadastro de vários exames com matéria e data, distribuição automática em metas diárias curtas (10–15 min) e repetição espaçada priorizando os erros, alinhado a `NIV-03`. |

## 2. Critérios de aceite por item

- **`PAI-01` (Diário + PIN + Boletim):**
  - Toda sessão de exercício/chat registra entrada no diário com data/hora, minutos ativos e lista de acertos/erros.
  - Aba **Papás** exige PIN numérico antes de exibir o diário e o boletim semanal (resumo de dias ativos, tempo total, taxa de acerto e pontos de atenção).
- **`PAI-02` (Sincronização na Nuvem):**
  - Dispositivo da criança gera/usa código `FAM-XXXX-XXXX` e envia o estado automaticamente via `POST /sync/push`.
  - Dispositivo dos pais abre via código ou `?familia=FAM-XXXX-XXXX`, consulta `POST /sync/pull` em modo **somente leitura** e nunca sobrescreve o progresso da criança.
  - Conflitos de versão/escrita são bloqueados com HTTP `409`; o app continua utilizável offline usando `localStorage`.
- **`TUT-01` (Dever de Casa ao Vivo):**
  - Criança envia foto do caderno/livro no chat e a Mía guia passo a passo sem dar a resposta final no primeiro pedido.
  - Botão **"Me ajuda"** dentro do exercício dispara pista contextual falada pela Mía (`estudo-tts`) mantendo a validação final da resposta na mão da criança.
- **`EXM-01` (Plano Tranquilo até o Exame):**
  - Pais cadastram 1 ou mais exames com data-alvo; o app calcula a carga diária de 10–15 min até a prova.
  - Questões erradas entram com prioridade na fila diária de revisão seguindo intervalos de repetição espaçada compatíveis com `NIV-03`.

## 3. Riscos e mitigações

| Risco | Efeito | Mitigação |
|---|---|---|
| Criança esquecer ou descobrir o PIN da aba Papás | Alteração acidental de configs ou bypass do controle | PIN simples de 4 dígitos com opção de reset pelos pais e modo pais remoto somente leitura (`PAI-02`). |
| Sobrescrita de progresso entre celular dos pais e tablet da criança | Perda de moedas, histórico ou sessões recentes | Modo pais estritamente somente leitura + trava de versão (`409` no `POST /sync/push`, `DEC-011`). |
| Foto do dever ilegível ou tutora entregar resposta direta | Frustração da criança ou cola sem aprendizado | Prompt restritivo para pistas socráticas curtas e fallback para digitar o enunciado quando o OCR falhar. |
| Exame cadastrado muito próximo da data ou vários exames simultâneos | Meta diária exceder 10–15 min e gerar ansiedade | Limitar meta diária ao teto de 15 min e priorizar erros recentes + matéria do exame mais próximo. |
