"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const os = require("os");
const vm = require("vm");
const { execFileSync } = require("child_process");

const INDEX_PATH = path.join(__dirname, "index.html");
const html = fs.readFileSync(INDEX_PATH, "utf8");

// 1. Validar sintaxe de todos os blocos <script> com `node --check`
const scriptBlocks = [...html.matchAll(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m => m[1]);
assert(scriptBlocks.length >= 1, "Nenhum bloco <script> encontrado em index.html");

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "app-edu-diary-check-"));
try {
  scriptBlocks.forEach((code, idx) => {
    const tmpFile = path.join(tmpDir, `script_${idx}.js`);
    fs.writeFileSync(tmpFile, code, "utf8");
    execFileSync(process.execPath, ["--check", tmpFile], { stdio: "pipe" });
  });
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

// 2. Verificar IDs e estrutura no HTML
const papasIdx = html.indexOf("<!-- PAPÁS -->");
const lockIdx = html.indexOf('id="card-pa-lock"');
assert(papasIdx !== -1 && lockIdx !== -1 && lockIdx > papasIdx, "#card-pa-lock deve estar logo após <!-- PAPÁS -->");
const lockTag = html.slice(lockIdx - 30, lockIdx + 80);
assert(!/data-tab="pa"/.test(lockTag), "#card-pa-lock não deve ter data-tab='pa'");

for (const id of [
  "repWeekSummary",
  "repSessions",
  "pinConfigBox",
  "pinNewIn",
  "btnPinSet",
  "btnPinRemove",
  "card-pa-lock",
  "pinUnlockIn",
  "btnPinUnlock",
  "pinUnlockErr",
  "btnPinForgot",
  "pinRecoverBox",
  "pinRecoverIn",
  "btnPinRecoverOk"
]) {
  assert(html.includes(`id="${id}"`), `#${id} ausente em index.html`);
}

const reportHtml = html.slice(html.indexOf('id="card-report"'), html.indexOf("<!-- MÍA:"));
assert(reportHtml.indexOf('id="badges"') < reportHtml.indexOf('id="repWeekSummary"'), "#repWeekSummary deve ficar após #badges");
assert(reportHtml.indexOf('id="repSubjBody"') < reportHtml.indexOf('id="repSessions"'), "#repSessions deve ficar após #repSubjBody");
assert(reportHtml.indexOf('id="pinConfigBox"') < reportHtml.indexOf('id="btnReset"'), "#pinConfigBox deve ficar acima de #btnReset");

const navCssMatches = [...html.matchAll(/#nav\{([^}]*)\}/g)].map(m => m[1]);
assert(navCssMatches.length >= 1, "Regra CSS #nav{...} não encontrada em index.html");
assert(navCssMatches.some(r => r.includes("grid-auto-flow:column;grid-auto-columns:1fr")), "#nav deve usar grid-auto-flow:column;grid-auto-columns:1fr");
assert(navCssMatches.every(r => !r.includes("grid-template-columns:repeat(5,1fr)")), "#nav não deve usar grid-template-columns:repeat(5,1fr)");

function sliceBetween(src, startMarker, endMarker) {
  const s = src.indexOf(startMarker);
  assert(s !== -1, `Marcador inicial não encontrado: ${startMarker}`);
  const e = src.indexOf(endMarker, s);
  assert(e !== -1, `Marcador final não encontrado: ${endMarker}`);
  return src.slice(s, e);
}

const mainScript = scriptBlocks[0];
const stateCode = sliceBetween(
  mainScript,
  "/* ============== ESTADO ============== */",
  "/* helpers — invariantes de la economía */"
);
const tabCode = sliceBetween(
  mainScript,
  "/* ============== ABAS DE NAVEGACIÓN ============== */",
  "function syncTutor(){"
);
const sessionCode = sliceBetween(
  mainScript,
  "const SESSION_IDLE_CAP_MS=300000;",
  "function registerResult(ok,say,meta){"
);
const informeCode = sliceBetween(
  mainScript,
  "/* ============== INFORME ============== */",
  "/* ============== SINCRONIZACIÓN FAMILIAR ============== */"
);
const syncCode = sliceBetween(
  mainScript,
  "/* ============== SINCRONIZACIÓN FAMILIAR ============== */",
  "/* ======= CÁMARA: foto → texto → ejercicios ======= */"
);
const revisitCode = sliceBetween(
  mainScript,
  "function promoteRevisitVideo(){",
  "function buildQuizFromErrors(errors){"
);

function createHarness() {
  let now = 1_750_000_000_000;
  const storage = new Map();
  const elements = new Map();
  const toasts = [];

  function makeEl(id = "", extra = {}) {
    return Object.assign({
      id,
      style: {},
      dataset: {},
      textContent: "",
      innerHTML: "",
      value: "",
      classList: { toggle() {}, add() {}, remove() {}, contains() { return false; } },
      onclick: null
    }, extra);
  }
  const $ = id => {
    if (!elements.has(id)) elements.set(id, makeEl(id));
    return elements.get(id);
  };

  const paCards = [
    makeEl("card-cam", { dataset: { tab: "pa" } }),
    makeEl("card-examen", { dataset: { tab: "pa" } }),
    makeEl("card-sync", { dataset: { tab: "pa" } }),
    makeEl("card-report", { dataset: { tab: "pa" } })
  ];
  const exCard = makeEl("card-ex", { dataset: { tab: "ex" } });
  const lockCard = makeEl("card-pa-lock", { style: { display: "none" } });
  elements.set("card-pa-lock", lockCard);
  const allCards = [lockCard, ...paCards, exCard];

  const paNavBtn = makeEl("", { dataset: { tab: "pa" } });
  const navBtns = [
    makeEl("", { dataset: { tab: "ex" } }),
    paNavBtn
  ];

  const ctx = {
    BACKEND_URL: "https://backend.test",
    Date: class extends Date {
      constructor(...args) {
        super(...(args.length ? args : [now]));
      }
      static now() { return now; }
    },
    Math,
    JSON,
    Number,
    String,
    Array,
    Object,
    Set,
    URLSearchParams,
    crypto: require("crypto").webcrypto,
    setTimeout: () => 1,
    clearTimeout: () => {},
    requestAnimationFrame: cb => cb(),
    fetch: async () => ({ ok: true, status: 200, async json() { return { ok: true, updatedAt: now }; } }),
    localStorage: {
      getItem: k => (storage.has(k) ? storage.get(k) : null),
      setItem: (k, v) => storage.set(k, String(v)),
      removeItem: k => storage.delete(k)
    },
    location: { protocol: "https:", origin: "https://x.test", pathname: "/", search: "", hash: "", href: "https://x.test/" },
    history: { replaceState() {} },
    navigator: {},
    document: {
      body: { dataset: {} },
      visibilityState: "visible",
      hidden: false,
      addEventListener() {},
      querySelector(sel) {
        if (sel === '#nav button[data-tab="pa"]') return paNavBtn;
        return null;
      },
      querySelectorAll(sel) {
        if (sel === "#nav button") return navBtns;
        if (sel === ".card") return allCards;
        if (sel === '.card[data-tab="pa"]') return paCards;
        return [];
      }
    },
    window: { scrollTo() {} },
    Mia: { talk() {}, avoidText() {}, tutor() {} },
    SHOP: [{ id: "hat1", rare: true, hat: true }],
    SUBJECTS: {
      mat: { em: "➕", nm: "Matemáticas" },
      ingles: { em: "🟦", nm: "Inglés" },
      nat: { em: "🌿", nm: "Naturales" }
    },
    curSubj: "mat",
    curEx: { q: "2+2?", a: "4", opts: ["3", "4", "5", "6"] },
    deckLabel: "Matemáticas",
    fmt: n => String(n),
    toast: msg => toasts.push(msg),
    confirm: () => true,
    syncTutor() {},
    stopChatMic() {},
    initChat() {},
    warmCloudTTS() {},
    renderWallet() {},
    renderShop() {},
    renderAvatar() {},
    updateExamUI() {},
    renderBoard() {},
    renderBoardBar() {},
    $
  };

  vm.createContext(ctx);
  vm.runInContext(
    [stateCode, tabCode, sessionCode, informeCode, syncCode, revisitCode].join("\n"),
    ctx
  );
  const evalIn = code => vm.runInContext(code, ctx);
  return {
    ctx,
    evalIn,
    $,
    storage,
    paCards,
    paNavBtn,
    exCard,
    lockCard,
    toasts,
    advanceNow(ms) { now += ms; },
    getNow: () => now
  };
}

// Teste 1: recordSessionResult com teto de 5 min, contadores e truncamento de items
{
  const h = createHarness();
  const { ctx, evalIn } = h;
  ctx.curSubj = "mat";
  ctx.curEx = { q: "Q".repeat(150), a: "A".repeat(120), opts: ["1", "2"] };
  ctx.recordSessionResult(true, { given: "G".repeat(120) });

  // Avança 10 min (> teto de 5 min = 300000ms)
  h.advanceNow(10 * 60 * 1000);
  ctx.curSubj = "ingles";
  ctx.curEx = { q: "Cat?", a: "Gato", opts: ["Gato", "Perro"] };
  ctx.recordSessionResult(false, { given: "Perro" });

  const ses = evalIn("state.activeSession");
  assert.strictEqual(ses.total, 2);
  assert.strictEqual(ses.right, 1);
  assert.strictEqual(ses.activeMs, 300000, "Tempo ocioso deve respeitar teto de 5 min");
  assert.deepStrictEqual(JSON.parse(JSON.stringify(ses.subjects)), {
    mat: { total: 1, right: 1 },
    ingles: { total: 1, right: 0 }
  });
  assert.strictEqual(ses.items.length, 2);
  assert.strictEqual(ses.items[0].q.length, 110, "q deve truncar em 110");
  assert.strictEqual(ses.items[0].expected.length, 90, "expected deve truncar em 90");
  assert.strictEqual(ses.items[0].given.length, 90, "given deve truncar em 90");
  assert.strictEqual(ses.errors.length, 1, "errors intacto para VID-01");

  // Máximo 20 items
  for (let i = 0; i < 25; i++) {
    ctx.curEx = { q: "P" + i, a: "R" + i, opts: ["R" + i] };
    ctx.recordSessionResult(true, { given: "R" + i });
  }
  assert.strictEqual(ses.items.length, 20, "items deve manter no máximo 20 registros");
}

// Teste 2: promoteRevisitVideo arquiva activeSession em sessionLog (deduplicado e máx 30)
{
  const h = createHarness();
  const { ctx, evalIn } = h;
  const oldId = "s_old_1";
  evalIn(`state.activeSession = ${JSON.stringify({
    id: oldId,
    startedAt: h.getNow() - 120000,
    lastAt: h.getNow(),
    activeMs: 120000,
    total: 4,
    right: 3,
    subjects: { mat: { total: 4, right: 3 } },
    errors: [{ q: "2+3?", expected: "5", given: "4", subj: "mat" }],
    items: [{ q: "2+3?", expected: "5", given: "4", ok: false, subj: "mat" }]
  })}`);
  const promoted = ctx.promoteRevisitVideo();
  assert.strictEqual(promoted, true);
  assert.strictEqual(evalIn("state.activeSession"), null);
  assert.strictEqual(evalIn("state.sessionLog.length"), 1);
  assert.strictEqual(evalIn("state.sessionLog[0].id"), oldId);
  assert.strictEqual(evalIn("state.sessionLog[0].activeSec"), 120);

  // Deduplicação por id + máximo 30
  for (let i = 0; i < 35; i++) {
    ctx.archiveSession({ id: "s_" + i, startedAt: h.getNow(), lastAt: h.getNow(), activeMs: 60000, total: 1, right: 1 });
  }
  assert.strictEqual(evalIn("state.sessionLog.length"), 30, "sessionLog deve limitar a 30");
  ctx.archiveSession({ id: "s_34", startedAt: h.getNow(), lastAt: h.getNow(), activeMs: 180000, total: 2, right: 2 });
  assert.strictEqual(evalIn('state.sessionLog.filter(s => s.id === "s_34").length'), 1, "archiveSession deve deduplicar por id");
  assert.strictEqual(evalIn("state.sessionLog[0].id"), "s_34", "Sessão atualizada deve ficar no topo");
}

// Teste 3: renderReport (resumo 7d + escHtml contra XSS + 🟢 Agora)
{
  const h = createHarness();
  const { ctx, evalIn, $ } = h;
  const now = h.getNow();
  const DAY = 24 * 60 * 60 * 1000;
  evalIn(`
    state.exDone = 5;
    state.exRight = 3;
    state.activeSession = {
      id: APP_SESSION_ID,
      startedAt: ${now - 60000},
      lastAt: ${now},
      activeMs: 60000,
      total: 2,
      right: 1,
      subjects: { ingles: { total: 2, right: 1 } },
      errors: [],
      items: [
        { q: '<img src=x onerror="alert(1)">', expected: "<b>dog</b>", given: "<script>bad<\\/script>", ok: false, subjEm: "🟦" },
        { q: "Blue?", expected: "Azul", given: "Azul", ok: true, subjEm: "🟦" }
      ]
    };
    state.sessionLog = [
      {
        id: "s_recent",
        startedAt: ${now - 2 * DAY},
        endedAt: ${now - 2 * DAY},
        activeSec: 180,
        total: 4,
        right: 4,
        subjects: { mat: { total: 4, right: 4 } },
        errors: [],
        items: []
      },
      {
        id: "s_old_10d",
        startedAt: ${now - 10 * DAY},
        endedAt: ${now - 10 * DAY},
        activeSec: 600,
        total: 10,
        right: 1,
        subjects: { nat: { total: 10, right: 1 } },
        errors: [],
        items: []
      }
    ];
  `);

  ctx.renderReport();
  const weekHtml = $("repWeekSummary").innerHTML;
  assert(weekHtml.includes("4 min"), "Resumo 7d deve somar 60s + 180s = 4 min (ignorando 10d)");
  assert(weekHtml.includes(">6<"), "Resumo 7d deve somar 2 + 4 = 6 exercícios");
  assert(weekHtml.includes("83%"), "Resumo 7d deve calcular 5/6 = 83%");
  assert(weekHtml.includes(">2<"), "Resumo 7d deve contar 2 sessões nos últimos 7 dias");
  assert(weekHtml.includes("Inglés"), "Resumo 7d deve apontar Inglés como matéria a reforçar");

  const sesHtml = $("repSessions").innerHTML;
  assert(sesHtml.includes("🟢 Agora"), "Sessão ativa deve exibir '🟢 Agora'");
  assert(!sesHtml.includes("<img src=x"), "escHtml deve escapar tags HTML em q");
  assert(!sesHtml.includes("<script>bad"), "escHtml deve escapar tags HTML em given");
  assert(sesHtml.includes("&lt;img src=x onerror=&quot;alert(1)&quot;&gt;"), "Payload escapado deve estar presente");
}

// Teste 4: buildSyncPayload / applySyncedState com sessionLog (e PIN não sincronizado)
{
  const h = createHarness();
  const { ctx, evalIn } = h;
  const syncKeys = evalIn("SYNC_KEYS");
  assert(syncKeys.includes("sessionLog"), "SYNC_KEYS deve incluir sessionLog");
  assert(!syncKeys.includes("pin") && !syncKeys.includes("pinHash"), "PIN nunca deve entrar em SYNC_KEYS");

  evalIn(`state.sessionLog = [
    { id: "s_sync_1", startedAt: 1000, endedAt: 2000, activeSec: 90, total: 3, right: 2, subjects: {}, errors: [], items: [] }
  ];`);
  const payload = ctx.buildSyncPayload();
  assert.strictEqual(payload.sessionLog.length, 1);
  assert.strictEqual(payload.sessionLog[0].id, "s_sync_1");

  const h2 = createHarness();
  const ok = h2.ctx.applySyncedState(payload, h2.getNow());
  assert.strictEqual(ok, true);
  assert.strictEqual(h2.evalIn("state.sessionLog.length"), 1);
  assert.strictEqual(h2.evalIn("state.sessionLog[0].id"), "s_sync_1");
}

// Teste 5: Fluxo completo do PIN (bloqueio, desbloqueio, saída da aba, modo parent livre, recuperação matemática)
{
  const h = createHarness();
  const { ctx, evalIn, $, paCards, lockCard } = h;

  // Definir PIN inválido é rejeitado
  $("pinNewIn").value = "12ab";
  $("btnPinSet").onclick();
  assert.strictEqual(ctx.isParentLocked(), false);

  // Definir PIN válido 4321
  $("pinNewIn").value = "4321";
  $("btnPinSet").onclick();
  assert.strictEqual($("pinStatusTxt").textContent, "PIN ativo 🔒");
  assert.strictEqual(ctx.hashPin("4321").length, 16);

  // Sair da aba trava automaticamente; entrar em "pa" mostra #card-pa-lock e oculta cards data-tab="pa"
  ctx.setTab("ex");
  ctx.setTab("pa");
  assert.strictEqual(ctx.isParentLocked(), true);
  assert.strictEqual(lockCard.style.display, "");
  assert(paCards.every(c => c.style.display === "none"), "Cards de Papás devem ficar ocultos enquanto bloqueado");

  // PIN errado não desbloqueia
  $("pinUnlockIn").value = "0000";
  $("btnPinUnlock").onclick();
  assert.strictEqual(ctx.isParentLocked(), true);
  assert($("pinUnlockErr").textContent.length > 0);

  // PIN correto desbloqueia
  $("pinUnlockIn").value = "4321";
  $("btnPinUnlock").onclick();
  assert.strictEqual(ctx.isParentLocked(), false);
  assert.strictEqual(lockCard.style.display, "none");
  assert(paCards.every(c => c.style.display === ""), "Cards de Papás devem aparecer após desbloqueio");

  // Sair de "pa" trava novamente
  ctx.setTab("ex");
  assert.strictEqual(ctx.isParentLocked(), true);

  // Modo "parent" fica livre mesmo com PIN salvo e oculta #pinConfigBox
  evalIn('syncCfg.mode = "parent"');
  ctx.setTab("pa");
  assert.strictEqual(ctx.isParentLocked(), false);
  assert.strictEqual(lockCard.style.display, "none");
  ctx.renderPinConfig();
  assert.strictEqual($("pinConfigBox").style.display, "none");

  // Volta para modo child e testa recuperação matemática
  evalIn('syncCfg.mode = "child"');
  ctx.setTab("ex");
  ctx.setTab("pa");
  assert.strictEqual(ctx.isParentLocked(), true);

  $("btnPinForgot").onclick();
  assert.strictEqual($("pinRecoverBox").style.display, "");
  const m = $("pinRecoverQ").textContent.match(/(\d+)\s*×\s*(\d+)/);
  assert(m, "Recuperação deve exibir multiplicação A × B");
  const expectedAns = Number(m[1]) * Number(m[2]);

  // Resposta errada mantém bloqueado
  $("pinRecoverIn").value = String(expectedAns + 1);
  $("btnPinRecoverOk").onclick();
  assert.strictEqual(ctx.isParentLocked(), true);

  // Resposta certa remove PIN e libera acesso
  $("pinRecoverIn").value = String(expectedAns);
  $("btnPinRecoverOk").onclick();
  assert.strictEqual(ctx.isParentLocked(), false);
  assert.strictEqual(lockCard.style.display, "none");
  assert(paCards.every(c => c.style.display === ""));
  assert.strictEqual(h.storage.get(evalIn("PIN_LS_KEY")) || "", "");
}

// Teste 6: Ocultação e bloqueio automático da aba Papás no modo criança vinculado vs modo pais
{
  const h = createHarness();
  const { ctx, evalIn, $, paCards, paNavBtn, lockCard } = h;

  // Cenário criança vinculada sem PIN
  evalIn('syncCfg = { code: "FAM-7K2M-9P4Q", mode: "child", updatedAt: 0, lastSyncOkAt: 0, lastError: "" }');
  ctx.syncParentNavVisibility();
  assert.strictEqual(paNavBtn.style.display, "none");
  assert.strictEqual(ctx.isParentLocked(), true);

  ctx.setTab("pa");
  assert(paCards.every(c => c.style.display === "none"), "Cards de Papás devem ficar ocultos no modo criança vinculado");
  assert.strictEqual(lockCard.style.display, "");
  assert.strictEqual($("pinUnlockRow").style.display, "none");
  assert.strictEqual($("btnPinForgot").style.display, "none");
  assert.strictEqual($("pinRecoverBox").style.display, "");

  const m = $("pinRecoverQ").textContent.match(/(\d+)\s*×\s*(\d+)/);
  assert(m, "Recuperação deve exibir multiplicação A × B");
  $("pinRecoverIn").value = String(Number(m[1]) * Number(m[2]));
  $("btnPinRecoverOk").onclick();
  assert.strictEqual(ctx.isParentLocked(), false);
  assert(paCards.every(c => c.style.display === ""), "Cards de Papás devem ficar visíveis após conta de adulto");

  ctx.setTab("ex");
  assert.strictEqual(ctx.isParentLocked(), true);
  assert.strictEqual(paNavBtn.style.display, "none");

  // Cenário pais vinculados
  evalIn('syncCfg.mode = "parent"');
  ctx.syncParentNavVisibility();
  assert.strictEqual(paNavBtn.style.display, "");
  assert.strictEqual(ctx.isParentLocked(), false);

  ctx.setTab("pa");
  assert(paCards.every(c => c.style.display === ""), "Cards de Papás devem aparecer no modo pais");
  assert.strictEqual(lockCard.style.display, "none");
}

console.log("ALL PARENT DIARY & PIN TESTS PASSED");
