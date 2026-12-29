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

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "app-edu-sync-check-"));
try {
  scriptBlocks.forEach((code, idx) => {
    const tmpFile = path.join(tmpDir, `script_${idx}.js`);
    fs.writeFileSync(tmpFile, code, "utf8");
    execFileSync(process.execPath, ["--check", tmpFile], { stdio: "pipe" });
  });
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

// 2. Verificar presença dos elementos de sync e relatório na aba Papás (data-tab="pa")
const syncPos = html.indexOf('id="card-sync"');
const reportPos = html.indexOf('id="card-report"');
assert(syncPos !== -1 && reportPos !== -1, "#card-sync e #card-report devem existir em index.html");
assert(syncPos < reportPos, "#card-sync deve aparecer antes de #card-report");
const syncCardHtml = html.slice(syncPos, reportPos);
assert(/data-tab="pa"/.test(syncCardHtml.slice(0, 80)), "#card-sync deve pertencer a data-tab='pa'");
assert(/<div[^>]*id="card-report"[^>]*data-tab="pa"/.test(html), "#card-report deve pertencer a data-tab='pa'");
for (const id of [
  "parentModeBanner",
  "syncDisconnected",
  "btnSyncCreate",
  "syncCodeIn",
  "btnSyncConnect",
  "syncConnected",
  "syncCodeOut",
  "syncModeOut",
  "syncStatusOut",
  "btnSyncCopyLink",
  "btnSyncNow",
  "btnSyncDisconnect"
]) {
  assert(syncCardHtml.includes(`id="${id}"`), `#${id} ausente em #card-sync`);
}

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
const syncCode = sliceBetween(
  mainScript,
  "/* ============== SINCRONIZACIÓN FAMILIAR ============== */",
  "/* ======= CÁMARA: foto → texto → ejercicios ======= */"
);

function createHarness(opts = {}) {
  let now = 1_700_000_000_000;
  let nextTimerId = 1;
  const timers = new Map();
  const storage = new Map();
  const fetches = [];
  const tabs = [];
  const replaceCalls = [];
  const elements = new Map();
  const renderCounts = { wallet: 0, shop: 0, report: 0, avatar: 0 };

  if (opts.syncCfg) storage.set("estudo_sync_v1", JSON.stringify(opts.syncCfg));

  function makeEl(id = "") {
    return {
      id,
      style: {},
      textContent: "",
      value: "",
      onclick: null
    };
  }
  const $ = id => {
    if (!elements.has(id)) elements.set(id, makeEl(id));
    return elements.get(id);
  };

  function setTimeoutFake(fn, ms = 0) {
    const id = nextTimerId++;
    timers.set(id, { id, fn, at: now + Math.max(0, ms | 0) });
    return id;
  }
  function clearTimeoutFake(id) {
    timers.delete(id);
  }
  async function flushMicrotasks() {
    for (let i = 0; i < 12; i++) await Promise.resolve();
  }
  async function advance(ms) {
    const target = now + ms;
    while (true) {
      let next = null;
      for (const t of timers.values()) {
        if (t.at <= target && (!next || t.at < next.at)) next = t;
      }
      if (!next) break;
      now = Math.max(now, next.at);
      timers.delete(next.id);
      next.fn();
      await flushMicrotasks();
    }
    now = target;
    await flushMicrotasks();
  }

  const locationObj = {
    protocol: "https:",
    origin: "https://example.test",
    pathname: "/app-educacional/",
    search: opts.search || "",
    hash: opts.hash || "",
    href: "https://example.test/app-educacional/" + (opts.search || "") + (opts.hash || "")
  };

  const ctx = {
    BACKEND_URL: "https://backend.test",
    Date: class extends Date {
      constructor(...args) {
        super(...(args.length ? args : [now]));
      }
      static now() {
        return now;
      }
    },
    URLSearchParams,
    localStorage: {
      getItem: k => (storage.has(k) ? storage.get(k) : null),
      setItem: (k, v) => storage.set(k, String(v))
    },
    location: locationObj,
    history: {
      replaceState(_st, _title, url) {
        replaceCalls.push(url);
        const qIdx = url.indexOf("?");
        locationObj.search = qIdx >= 0 ? url.slice(qIdx).split("#")[0] : "";
      }
    },
    navigator: {},
    document: {
      visibilityState: "visible",
      hidden: false,
      addEventListener() {}
    },
    crypto: require("crypto").webcrypto,
    setTimeout: setTimeoutFake,
    clearTimeout: clearTimeoutFake,
    fetch: async (url, reqOpts) => {
      fetches.push({ url, opts: reqOpts });
      if (opts.onFetch) return opts.onFetch(url, reqOpts);
      return { ok: true, status: 200, async json() { return { ok: true, updatedAt: now }; } };
    },
    $: $,
    setTab(tab) { tabs.push(tab); },
    toast() {},
    renderWallet() { renderCounts.wallet++; },
    renderShop() { renderCounts.shop++; },
    renderReport() { renderCounts.report++; },
    renderAvatar() { renderCounts.avatar++; }
  };

  vm.createContext(ctx);
  vm.runInContext(stateCode + "\n" + syncCode, ctx);
  const evalIn = code => vm.runInContext(code, ctx);
  return { ctx, evalIn, timers, storage, fetches, tabs, replaceCalls, renderCounts, advance, flushMicrotasks, $ };
}

(async () => {
  // (1) generateFamilyCode() formato FAM-XXXX-XXXX sem 0/O/1/I
  {
    const h = createHarness();
    for (let i = 0; i < 40; i++) {
      const code = h.ctx.generateFamilyCode();
      assert(/^FAM-[A-HJ-NP-Z2-9]{4}-[A-HJ-NP-Z2-9]{4}$/.test(code), `Código inválido: ${code}`);
      assert(!/[0O1I]/.test(code.slice(4)), `Caractere ambíguo no código: ${code}`);
    }
  }

  // (2) save() no modo "parent" NÃO agenda nem dispara push
  {
    const h = createHarness({
      syncCfg: { code: "FAM-7K2M-9P4Q", mode: "parent", updatedAt: 100, lastSyncOkAt: 100, lastError: "" }
    });
    h.evalIn("state.exDone = 5");
    h.ctx.save();
    assert.strictEqual(h.timers.size, 0, "Modo parent não deve agendar push");
    await h.advance(5000);
    assert.strictEqual(h.fetches.length, 0, "Modo parent não deve disparar /sync/push");
  }

  // (3) save() no modo "child" agenda push enxuto (sem pendingVideo.lesson e sem duplicar FOTO_EX)
  {
    const h = createHarness({
      syncCfg: { code: "FAM-7K2M-9P4Q", mode: "child", updatedAt: 100, lastSyncOkAt: 0, lastError: "" }
    });
    const customItem = { q: "Pregunta nova da foto?", a: "Resposta", opts: ["Resposta", "Outra"], tema: "da foto 📷" };
    h.evalIn(`
      state.exDone = 7;
      state.pendingVideo = {
        id: "vid1",
        errors: [{ q: "x", expected: "y", given: "z" }],
        lesson: { title: "Segredo grande", audioBase64: "${"AAAA".repeat(20)}" }
      };
      state.custom.push(${JSON.stringify(customItem)});
    `);
    h.ctx.save();
    assert.strictEqual(h.timers.size, 1, "Modo child deve agendar push com debounce");
    await h.advance(2500);

    const pushCalls = h.fetches.filter(f => f.url.endsWith("/sync/push"));
    assert.strictEqual(pushCalls.length, 1, "Deve disparar exatamente 1 POST /sync/push após debounce");
    const sent = JSON.parse(pushCalls[0].opts.body);
    assert.strictEqual(sent.code, "FAM-7K2M-9P4Q");
    assert.strictEqual(sent.state.exDone, 7);
    assert.strictEqual("pendingVideo" in sent.state, false, "Payload nunca deve incluir pendingVideo / pendingVideo.lesson");
    assert.strictEqual(sent.state.customExtra.length, 1, "customExtra deve conter apenas itens extras");
    assert.strictEqual(sent.state.customExtra[0].q, customItem.q);
  }

  // (4) applySyncedState() restaura dados e preserva FOTO_EX sem acionar push
  {
    const h = createHarness({
      syncCfg: { code: "FAM-7K2M-9P4Q", mode: "parent", updatedAt: 100, lastSyncOkAt: 0, lastError: "" }
    });
    const extra = { q: "Exercicio extra da nuvem?", a: "Sim", opts: ["Sim", "Não"], tema: "da foto 📷" };
    const ok = h.ctx.applySyncedState({
      v: 1,
      name: "Maitê",
      coins: 42,
      exDone: 11,
      exRight: 9,
      customExtra: [extra]
    }, 999_000);
    assert.strictEqual(ok, true);
    const st = h.evalIn("state");
    const cfg = h.evalIn("syncCfg");
    assert.strictEqual(st.coins, 42);
    assert.strictEqual(st.exDone, 11);
    assert.strictEqual(cfg.updatedAt, 999_000);
    assert(st.custom.some(e => e.q === extra.q), "customExtra deve ser re-injetado em state.custom");
    assert(st.custom.some(e => e.q === "Que seres están formados por células?"), "FOTO_EX deve ser preservado");
    assert.strictEqual(h.timers.size, 0, "applySyncedState não deve acionar push");
    assert.strictEqual(h.fetches.length, 0);
    assert(h.renderCounts.wallet >= 1 && h.renderCounts.report >= 1, "applySyncedState deve atualizar UI");
  }

  // (5) initSync() com ?familia=FAM-7K2M-9P4Q ativa "parent", chama /sync/pull e limpa query string
  {
    const h = createHarness({
      search: "?familia=FAM-7K2M-9P4Q&keep=1",
      onFetch: async () => ({
        ok: true,
        status: 200,
        async json() {
          return {
            ok: true,
            updatedAt: 555_000,
            state: { v: 1, name: "Maitê", coins: 80, exDone: 15, exRight: 14, customExtra: [] }
          };
        }
      })
    });
    h.ctx.initSync();
    await h.flushMicrotasks();
    const cfg = h.evalIn("syncCfg");
    const st = h.evalIn("state");
    assert.strictEqual(cfg.code, "FAM-7K2M-9P4Q");
    assert.strictEqual(cfg.mode, "parent");
    assert.deepStrictEqual(h.tabs, ["pa"], "initSync com ?familia deve abrir aba 'pa'");
    assert.strictEqual(h.replaceCalls.length, 1);
    assert(!h.replaceCalls[0].includes("familia="), "Query param ?familia deve ser removida da URL");
    assert(h.replaceCalls[0].includes("keep=1"), "Outros query params devem ser preservados");
    const pullCalls = h.fetches.filter(f => f.url.endsWith("/sync/pull"));
    assert.strictEqual(pullCalls.length, 1, "initSync deve chamar POST /sync/pull");
    assert.strictEqual(st.exDone, 15, "Estado remoto deve ser aplicado após pull");
    assert.strictEqual(h.$("parentModeBanner").style.display, "");
  }

  console.log("OK");
})().catch(err => {
  console.error(err);
  process.exit(1);
});
