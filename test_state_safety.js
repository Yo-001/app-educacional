"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
const scriptMatch = html.match(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/i);
assert(scriptMatch, "Bloco <script> principal não encontrado em index.html");
const mainScript = scriptMatch[1];

function sliceBetween(src, startMarker, endMarker) {
  const s = src.indexOf(startMarker);
  assert(s !== -1, `Marcador inicial não encontrado: ${startMarker}`);
  const e = src.indexOf(endMarker, s);
  assert(e !== -1, `Marcador final não encontrado: ${endMarker}`);
  return src.slice(s, e);
}

const stateCode = sliceBetween(
  mainScript,
  "/* ============== ESTADO ============== */",
  "/* helpers — invariantes de la economía */"
);
const withDifCode = sliceBetween(
  mainScript,
  "function curDifVal(){",
  "function bookPick("
);
const paintCode = sliceBetween(
  mainScript,
  "let curSubj=null, curEx=null, exId=0, exAnswered=false, exToken=0;",
  "function paintOrdenar("
);
const interleaveCode = sliceBetween(
  mainScript,
  "function interleaveDis(list){",
  "let _deckPrefetchTok=0;"
);
const registerCode = sliceBetween(
  mainScript,
  "function registerResult(ok,say,meta){",
  "function shopIconHtml("
);

function createHarness() {
  let now = 1_700_000_000_000;
  let nextTimerId = 1;
  const timers = new Map();
  const storage = new Map();
  const elements = new Map();

  function makeEl(id = "", tag = "div") {
    return {
      id,
      tagName: tag.toUpperCase(),
      className: "",
      style: {},
      textContent: "",
      title: "",
      value: "",
      disabled: false,
      children: [],
      onclick: null,
      appendChild(child) {
        this.children.push(child);
        return child;
      },
      set innerHTML(v) {
        if (v === "") this.children = [];
      },
      get innerHTML() {
        return "";
      }
    };
  }

  const getEl = id => {
    if (!elements.has(id)) elements.set(id, makeEl(id));
    return elements.get(id);
  };

  function setTimeoutFake(fn, ms = 0) {
    const id = nextTimerId++;
    timers.set(id, { id, fn, at: now + Math.max(0, ms | 0), interval: 0 });
    return id;
  }
  function setIntervalFake(fn, ms = 1000) {
    const id = nextTimerId++;
    const step = Math.max(1, ms | 0);
    timers.set(id, { id, fn, at: now + step, interval: step });
    return id;
  }
  function clearTimerFake(id) {
    timers.delete(id);
  }
  function advance(ms) {
    const target = now + ms;
    while (true) {
      let next = null;
      for (const t of timers.values()) {
        if (t.at <= target && (!next || t.at < next.at)) next = t;
      }
      if (!next) break;
      now = Math.max(now, next.at);
      if (next.interval > 0) {
        next.at = now + next.interval;
      } else {
        timers.delete(next.id);
      }
      next.fn();
    }
    now = target;
  }

  const ctx = vm.createContext({
    console,
    Math,
    Date,
    Number,
    String,
    Array,
    Object,
    Set,
    Map,
    JSON,
    Promise,
    localStorage: {
      getItem: k => (storage.has(k) ? storage.get(k) : null),
      setItem: (k, v) => storage.set(k, String(v)),
      removeItem: k => storage.delete(k)
    },
    document: {
      getElementById: getEl,
      createElement: tag => makeEl("", tag)
    },
    $: getEl,
    setTimeout: setTimeoutFake,
    clearTimeout: clearTimerFake,
    setInterval: setIntervalFake,
    clearInterval: clearTimerFake,
    requestAnimationFrame: fn => fn(),
    attempts: 0,
    deckLabel: "Práctica",
    deckN: 1,
    deckQ: [],
    deckTimer: 0,
    SUBJECTS: {
      mat: { em: "➕", nm: "Matemáticas" },
      gal: { em: "🟨", nm: "Gallego" }
    },
    LINES: { good: ["¡Muy bien!"], bad: "¡Casi!" },
    pick: arr => arr[0],
    Mia: { avoidText() {}, setState() {}, cheer() {} },
    catCheer() {},
    speak: () => Promise.resolve(),
    speakFX: () => Promise.resolve(),
    earn(n) {
      if (Number.isFinite(n) && n > 0) {
        vm.runInContext("n => { state.coins += n; state.totalEarned += n; }", ctx)(n);
      }
    },
    recordSessionResult() {},
    renderReport() {},
    resetExerciseHint() {}
  });

  vm.runInContext(
    [stateCode, withDifCode, paintCode, interleaveCode, registerCode].join("\n"),
    ctx
  );

  return { ctx, storage, getEl, advance };
}

// 1. Round-trip save/restore + migração de save legado mínimo sem apagar coins/stats/name
{
  const { ctx, storage } = createHarness();
  vm.runInContext(
    `
    state = normalizeState({
      v: 1,
      coins: 420,
      totalEarned: 650,
      name: "Luna",
      owned: ["hat_crown"],
      curDif: 2,
      subjectStats: { mat: { done: 5, right: 4, grade: 8 } }
    });
    save({ skipSync: true });
    `,
    ctx
  );
  assert(storage.has("estudo_v1"), "save() deve persistir estudo_v1 em localStorage");
  const restored = vm.runInContext("load()", ctx);
  assert.strictEqual(restored.coins, 420);
  assert.strictEqual(restored.totalEarned, 650);
  assert.strictEqual(restored.name, "Luna");
  assert.strictEqual(restored.curDif, 2);
  assert.deepStrictEqual(restored.owned, ["hat_crown"]);
  assert.strictEqual(restored.subjectStats.mat.done, 5);
  assert.strictEqual(restored.subjectStats.mat.right, 4);

  // Migração de save legado mínimo (campos novos ausentes + wornHat legado + custom em castelhano)
  storage.set(
    "estudo_v1",
    JSON.stringify({
      v: 1,
      coins: 85,
      name: "Sofía",
      worn: null,
      wornHat: "hat_star",
      subjectStats: { gal: { done: 3, right: 3, grade: 10 } },
      custom: [{ q: "pregunta vieja", tema: "de la foto 📷" }]
    })
  );
  const migrated = vm.runInContext("load()", ctx);
  assert.strictEqual(migrated.coins, 85, "Migração não pode apagar coins");
  assert.strictEqual(migrated.name, "Sofía", "Migração não pode apagar name");
  assert.strictEqual(migrated.subjectStats.gal.done, 3, "Migração não pode apagar subjectStats");
  assert.strictEqual(migrated.worn.hat, "hat_star", "Migração deve converter wornHat para worn.hat");
  assert.strictEqual(migrated.migr, 1, "Migração deve marcar migr=1");
  assert(
    migrated.custom.every(e => e.tema !== "de la foto 📷"),
    "Migração deve remover exercícios antigos em castelhano"
  );
  assert(Array.isArray(migrated.examPlans) && Array.isArray(migrated.sessionLog), "Campos novos devem ser inicializados");

  // Nome lixo capturado do chat ("hola gatito") é reparado sem perder coins/stats
  storage.set(
    "estudo_v1",
    JSON.stringify({
      v: 1,
      coins: 33,
      name: "hola gatito",
      subjectStats: { mat: { done: 2, right: 1, grade: 5 } }
    })
  );
  const repaired = vm.runInContext("load()", ctx);
  assert.strictEqual(repaired.name, "Maitê");
  assert.strictEqual(repaired.coins, 33);
  assert.strictEqual(repaired.subjectStats.mat.done, 2);
}

// 2. Trava de double-click nas opções de resposta
{
  const { ctx, getEl } = createHarness();
  vm.runInContext(
    `
    state = normalizeState({
      v: 1,
      coins: 100,
      totalEarned: 100,
      exDone: 0,
      exRight: 0,
      subjectStats: { mat: { done: 0, right: 0, grade: 10 } }
    });
    curSubj = "mat";
    paintExercise({ q: "¿Cuánto es 2 + 2?", a: "4", opts: ["3", "4", "5"], dif: 1 }, () => showNext(() => {}));
    `,
    ctx
  );
  const optsBox = getEl("exOpts");
  const rightBtn = optsBox.children.find(b => b.textContent === "4");
  const wrongBtn = optsBox.children.find(b => b.textContent === "3");
  assert(rightBtn && wrongBtn, "Botões de opção devem ser renderizados");

  // Simula double-click rápido + clique em outra opção logo em seguida
  rightBtn.onclick();
  rightBtn.onclick();
  wrongBtn.onclick();

  const st2 = vm.runInContext("state", ctx);
  assert.strictEqual(st2.coins, 110, "Double-click não pode dar moedas em dobro");
  assert.strictEqual(st2.exDone, 1, "Double-click não pode contar exDone duas vezes");
  assert.strictEqual(st2.exRight, 1, "Double-click não pode contar exRight duas vezes");
  assert.strictEqual(st2.subjectStats.mat.done, 1, "subjectStats.done deve contar apenas 1 vez");
  assert.strictEqual(st2.subjectStats.mat.right, 1, "subjectStats.right deve contar apenas 1 vez");

  // Erro seguido de clique na resposta certa também não pode pontuar
  vm.runInContext(
    `paintExercise({ q: "¿Cuánto es 3 + 3?", a: "6", opts: ["5", "6", "7"], dif: 1 }, () => showNext(() => {}));`,
    ctx
  );
  const optsBox2 = getEl("exOpts");
  const w2 = optsBox2.children.find(b => b.textContent === "5");
  const r2 = optsBox2.children.find(b => b.textContent === "6");
  w2.onclick();
  r2.onclick();
  const st3 = vm.runInContext("state", ctx);
  assert.strictEqual(st3.coins, 110, "Clique após erro não pode dar moedas");
  assert.strictEqual(st3.exDone, 2, "exDone deve incrementar apenas 1 vez no segundo exercício");
  assert.strictEqual(st3.exRight, 1, "exRight não pode incrementar após erro");
}

// 3. interleaveDis: cada 3º elegível vira discursivo sem corromper itens sem `a` ou `ordenar`/`parejas`
{
  const { ctx } = createHarness();
  const input = [
    { q: "P1", a: "R1", opts: ["R1", "X"], tema: "mat" },
    { q: "P2", a: "R2", opts: ["R2", "X"], tema: "mat" },
    { q: "P3", a: "R3", opts: ["R3", "X"], tema: "nat" }, // 3º -> dis
    { q: "P4", a: "R4", opts: ["R4", "X"], tema: "mat" },
    { q: "P5", a: "R5", opts: ["R5", "X"], tema: "mat" },
    { q: "P6", a: "R6", opts: ["R6", "X"], tema: "soc" }, // 6º -> escri
    { q: "P7", a: "R7", opts: ["R7", "X"], tema: "mat" },
    { q: "P8", a: "R8", opts: ["R8", "X"], tema: "mat" },
    { q: "Ordenar 9", tipo: "ordenar", pasos: ["A", "B", "C"], a: "A → B → C", tema: "nat" }, // 9º protegido
    { q: "P10", a: "R10", opts: ["R10", "X"], tema: "mat" },
    { q: "P11", a: "R11", opts: ["R11", "X"], tema: "mat" },
    { q: "Parejas 12", tipo: "parejas", pares: [["A", "1"], ["B", "2"], ["C", "3"]], a: "A-B-C", tema: "nat" }, // 12º protegido
    { q: "P13", a: "R13", opts: ["R13", "X"], tema: "mat" },
    { q: "P14", a: "R14", opts: ["R14", "X"], tema: "mat" },
    { q: "Sin respuesta 15", opts: ["A", "B"], tema: "mat" } // 15º sem `a` protegido
  ];
  ctx.__in = input;
  const out = vm.runInContext("interleaveDis(__in)", ctx);
  assert.strictEqual(out.length, input.length);
  assert.strictEqual(out[2].tipo, "dis", "3º item elegível deve virar 'dis'");
  assert.strictEqual(out[5].tipo, "escri", "6º item elegível deve virar 'escri'");
  assert.strictEqual(out[8].tipo, "ordenar", "ordenar na 9ª posição não pode ser corrompido");
  assert.deepStrictEqual(out[8].pasos, ["A", "B", "C"]);
  assert.strictEqual(out[11].tipo, "parejas", "parejas na 12ª posição não pode ser corrompido");
  assert.deepStrictEqual(out[11].pares, [["A", "1"], ["B", "2"], ["C", "3"]]);
  assert.strictEqual(out[14].tipo, undefined, "Item sem `a` não pode virar discursivo");
  assert.strictEqual(out[14].a, undefined);
}

// 4. Invariante de avanço manual: showNext nunca avança sozinho
{
  const { ctx, getEl, advance } = createHarness();
  ctx.__autoCount = 0;
  vm.runInContext(
    `
    paintExercise(
      { q: "¿Capital de Galicia?", a: "Santiago", opts: ["Vigo", "Santiago"], dif: 1 },
      () => showNext(() => { __autoCount++; })
    );
    `,
    ctx
  );
  const btnNext = getEl("btnNextEx");
  assert.strictEqual(btnNext.style.display, "none", "btnNextEx começa oculto antes da resposta");

  const ansBtn = getEl("exOpts").children.find(b => b.textContent === "Santiago");
  ansBtn.onclick();

  assert.strictEqual(btnNext.style.display, "block", "btnNextEx deve aparecer após responder");
  assert.strictEqual(ctx.__autoCount, 0, "Responder não deve avançar imediatamente");
  advance(30000);
  assert.strictEqual(ctx.__autoCount, 0, "showNext nunca deve avançar sozinho com o tempo");

  vm.runInContext("if (typeof advGo === 'function') advGo();", ctx);
  assert.strictEqual(ctx.__autoCount, 1, "Avanço ocorre apenas quando acionado manualmente");
}

console.log("ALL STATE SAFETY TESTS PASSED (OSA-05)");
