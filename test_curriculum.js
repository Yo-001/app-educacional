"use strict";

const assert = require("assert");
const fs = require("fs");
const os = require("os");
const path = require("path");
const vm = require("vm");
const { execFileSync } = require("child_process");

const Curriculum = require("./js/curriculum.js");
const { validateCurriculum } = require("./scripts/validar-curriculum.js");

const DAY_MS = 86400000;
const validatorScript = path.join(__dirname, "scripts", "validar-curriculum.js");
const curriculumPath = path.join(__dirname, "content", "curriculum.json");
const curriculum = JSON.parse(fs.readFileSync(curriculumPath, "utf8"));

// 1. Validador em content/curriculum.json (passa) e em JSON quebrado (falha)
{
  const out = execFileSync(process.execPath, [validatorScript, curriculumPath], { encoding: "utf8" });
  assert(out.includes("OK:"), "Validador deve aprovar curriculum.json");
  assert.strictEqual(curriculum.v, 1);
  assert.strictEqual(curriculum.courses.length, 3);

  const tmpBad = path.join(os.tmpdir(), `bad-curriculum-${Date.now()}.json`);
  fs.writeFileSync(tmpBad, JSON.stringify({ v: 2, courses: [] }), "utf8");
  let failed = false;
  try {
    execFileSync(process.execPath, [validatorScript, tmpBad], { stdio: "pipe" });
  } catch (err) {
    failed = err.status !== 0;
  } finally {
    fs.unlinkSync(tmpBad);
  }
  assert(failed, "Validador deve falhar com exit != 0 em JSON quebrado");

  const dupRes = validateCurriculum({
    v: 1,
    courses: [
      {
        id: "c1",
        units: [
          {
            id: "u1",
            lessons: [
              { id: "l1", exercises: [{ id: "e1", q: "", a: "x" }] }
            ]
          }
        ]
      }
    ]
  });
  assert.strictEqual(dupRes.valid, false, "Lição com <4 exercícios e q vazio deve falhar");
}

// 2. UMD no browser (window.Curriculum)
{
  const code = fs.readFileSync(path.join(__dirname, "js", "curriculum.js"), "utf8");
  const win = {};
  vm.runInNewContext(code, { window: win, self: win });
  assert(win.Curriculum && typeof win.Curriculum.init === "function", "UMD deve expor window.Curriculum");
}

// 3. Migração de log vazio / legado e append-only recordAnswer / recordLessonClose
{
  assert.deepStrictEqual(Curriculum.normalizeLog(null), { v: 1, eventos: [] });
  assert.deepStrictEqual(Curriculum.normalizeLog(undefined), { v: 1, eventos: [] });
  assert.deepStrictEqual(Curriculum.normalizeLog({ v: 2, coins: 99, name: "Maitê" }), { v: 1, eventos: [] });
  assert.deepStrictEqual(Curriculum.normalizeLog([]), { v: 1, eventos: [] });

  const log = Curriculum.normalizeLog({});
  Curriculum.recordAnswer(log, "mat-u1-l1", true, 1, "escri", "2026-01-01T10:00:00.000Z");
  Curriculum.recordAnswer(log, "mat-u1-l1", false, 2, "mc", "2026-01-01T10:01:00.000Z");
  assert.strictEqual(log.eventos.length, 2);
  assert.strictEqual(log.eventos[0].type, "answer");
  assert.strictEqual(log.eventos[1].ok, false);
}

// 4. Desbloqueio sequencial e trava de 79% vs 80% entre unidades
{
  const mockCurr = {
    v: 1,
    courses: [
      {
        id: "c1",
        title: "Curso",
        units: [
          {
            id: "u1",
            title: "Unidade 1",
            lessons: [
              { id: "u1-l1", title: "L1", exercises: [] },
              { id: "u1-l2", title: "L2", exercises: [] }
            ]
          },
          {
            id: "u2",
            title: "Unidade 2",
            lessons: [
              { id: "u2-l1", title: "L3", exercises: [] }
            ]
          }
        ]
      }
    ]
  };
  Curriculum.init(mockCurr);
  const log = Curriculum.normalizeLog(null);

  // Inicialmente: u1-l1 aberta, u1-l2 bloqueada, u2-l1 bloqueada
  assert.strictEqual(Curriculum.isLessonUnlocked(mockCurr, log, "c1", "u1", "u1-l1"), true);
  assert.strictEqual(Curriculum.isLessonUnlocked(mockCurr, log, "c1", "u1", "u1-l2"), false);
  assert.strictEqual(Curriculum.isLessonUnlocked(mockCurr, log, "c1", "u2", "u2-l1"), false);

  // Fechar u1-l1 com 70% (<80%) não desbloqueia u1-l2
  Curriculum.recordLessonClose(log, "u1-l1", 7, 10, "2026-01-01T10:00:00.000Z");
  assert.strictEqual(Curriculum.isLessonUnlocked(mockCurr, log, "c1", "u1", "u1-l2"), false);

  // Fechar u1-l1 com 80% desbloqueia u1-l2, mas u2-l1 segue bloqueada (média u1 = 40%)
  Curriculum.recordLessonClose(log, "u1-l1", 80, 100, "2026-01-01T10:05:00.000Z");
  assert.strictEqual(Curriculum.isLessonUnlocked(mockCurr, log, "c1", "u1", "u1-l2"), true);
  assert.strictEqual(Curriculum.isLessonUnlocked(mockCurr, log, "c1", "u2", "u2-l1"), false);

  // Média 79% em u1 (80% e 78% => 79%) mantém u2 bloqueada
  Curriculum.recordLessonClose(log, "u1-l2", 78, 100, "2026-01-01T10:10:00.000Z");
  assert.strictEqual(Curriculum.isLessonUnlocked(mockCurr, log, "c1", "u2", "u2-l1"), false);

  // Sobe u1-l2 para 80% (média u1 = 80%) => desbloqueia u2-l1
  Curriculum.recordLessonClose(log, "u1-l2", 80, 100, "2026-01-01T10:15:00.000Z");
  assert.strictEqual(Curriculum.isLessonUnlocked(mockCurr, log, "c1", "u2", "u2-l1"), true);
}

// 5. Agendamento SRS (<80% -> +1d; acertos consecutivos -> +3d, +7d, +21d) e getDueLessons
{
  const log = Curriculum.normalizeLog(null);
  const t0 = Date.parse("2026-02-01T12:00:00.000Z");

  // <80% => +1 dia (srsStep 0)
  Curriculum.recordLessonClose(log, "mat-u1-l1", 3, 5, new Date(t0).toISOString());
  let st = Curriculum.getLessonStats(log, "mat-u1-l1");
  assert.strictEqual(st.attempts, 1);
  assert.strictEqual(st.lastPct, 60);
  assert.strictEqual(st.completed, false);
  assert.strictEqual(st.srsStep, 0);
  assert.strictEqual(st.dueAt, t0 + 1 * DAY_MS);

  // 1º acerto >=80% => +3 dias (srsStep 1)
  const t1 = t0 + 1 * DAY_MS;
  Curriculum.recordLessonClose(log, "mat-u1-l1", 4, 5, new Date(t1).toISOString());
  st = Curriculum.getLessonStats(log, "mat-u1-l1");
  assert.strictEqual(st.completed, true);
  assert.strictEqual(st.srsStep, 1);
  assert.strictEqual(st.dueAt, t1 + 3 * DAY_MS);

  // 2º acerto consecutivo >=80% => +7 dias (srsStep 2)
  const t2 = t1 + 3 * DAY_MS;
  Curriculum.recordLessonClose(log, "mat-u1-l1", 5, 5, new Date(t2).toISOString());
  st = Curriculum.getLessonStats(log, "mat-u1-l1");
  assert.strictEqual(st.srsStep, 2);
  assert.strictEqual(st.dueAt, t2 + 7 * DAY_MS);

  // 3º acerto consecutivo >=80% => +21 dias (srsStep 3)
  const t3 = t2 + 7 * DAY_MS;
  Curriculum.recordLessonClose(log, "mat-u1-l1", 5, 5, new Date(t3).toISOString());
  st = Curriculum.getLessonStats(log, "mat-u1-l1");
  assert.strictEqual(st.srsStep, 3);
  assert.strictEqual(st.dueAt, t3 + 21 * DAY_MS);

  // Nova falha (<80%) reinicia para +1 dia (srsStep 0), mantendo bestPct=100
  const t4 = t3 + 21 * DAY_MS;
  Curriculum.recordLessonClose(log, "mat-u1-l1", 2, 5, new Date(t4).toISOString());
  st = Curriculum.getLessonStats(log, "mat-u1-l1");
  assert.strictEqual(st.srsStep, 0);
  assert.strictEqual(st.bestPct, 100);
  assert.strictEqual(st.lastPct, 40);
  assert.strictEqual(st.dueAt, t4 + 1 * DAY_MS);

  // getDueLessons ordenado do vencimento mais antigo para o mais novo
  Curriculum.recordLessonClose(log, "mat-u1-l2", 4, 5, new Date(t4 - 5 * DAY_MS).toISOString());
  const due = Curriculum.getDueLessons(curriculum, log, t4 + 2 * DAY_MS);
  assert.strictEqual(due.length, 2);
  assert.strictEqual(due[0].lessonId, "mat-u1-l2");
  assert.strictEqual(due[1].lessonId, "mat-u1-l1");
  assert(due[0].dueAt < due[1].dueAt);
}

// 6. getOverallLevel baseado em lições concluídas
{
  const log = Curriculum.normalizeLog(null);
  const lvl0 = Curriculum.getOverallLevel(curriculum, log);
  assert.strictEqual(lvl0.level, 1);
  assert.strictEqual(lvl0.completedLessons, 0);
  assert.strictEqual(lvl0.totalLessons, 40);
  assert.strictEqual(lvl0.pct, 0);
  assert.strictEqual(lvl0.currentUnitTitle, "Sumas, restas y propiedades");

  // Concluir as 4 lições da unidade 1 de mat
  for (const l of curriculum.courses[0].units[0].lessons) {
    Curriculum.recordLessonClose(log, l.id, 5, 5, "2026-03-01T10:00:00.000Z");
  }
  const lvl1 = Curriculum.getOverallLevel(curriculum, log);
  assert.strictEqual(lvl1.completedLessons, 4);
  assert.strictEqual(lvl1.level, 5);
  assert.strictEqual(lvl1.pct, 10);
  assert.strictEqual(lvl1.currentUnitTitle, "Números y descomposición");
}

// 7. Integração real em index.html (NIV-02 / NIV-03)
{
  const html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
  const swCode = fs.readFileSync(path.join(__dirname, "sw.js"), "utf8");
  assert(/CACHE_NAME\s*=\s*["']estudo-pwa-v15["']/.test(swCode), "sw.js deve usar estudo-pwa-v15");
  assert(
    html.includes('id="guidebookModal"') &&
      html.includes("function openGuidebook(") &&
      html.includes(".cur-gb-btn"),
    "index.html deve conter #guidebookModal, openGuidebook e .cur-gb-btn"
  );
  assert(
    html.indexOf('<script src="js/curriculum.js"></script>') !== -1 &&
      html.indexOf('<script src="js/curriculum.js"></script>') < html.indexOf("/* ============== ESTADO ============== */"),
    "index.html deve carregar js/curriculum.js antes do script principal"
  );

  const scriptMatch = html.match(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/i);
  assert(scriptMatch, "Script principal não encontrado");
  const mainScript = scriptMatch[1];
  const slice = (a, b) => {
    const i = mainScript.indexOf(a);
    const j = mainScript.indexOf(b, i);
    assert(i !== -1 && j !== -1, `Marcadores ausentes: ${a} .. ${b}`);
    return mainScript.slice(i, j);
  };

  const stateCode = slice("/* ============== ESTADO ============== */", "/* helpers — invariantes de la economía */");
  const walletCode = slice("function renderWallet(){", "function renderSubjects(){");
  const trailCode = slice("/* ============== TRILHA DE NIVELES + SRS", "/* ============== EXPLORAR PRÓXIMOS TEMAS");
  const deckCode = slice("function startDeck(list,label,bonus,timer,keepTypes){", "function buildPractice(){");
  const regCode = slice("function registerResult(ok,say,meta){", "function shopIconHtml(");

  const els = new Map();
  const makeEl = (tag = "div", id = "") => {
    const el = {
      id,
      tagName: tag.toUpperCase(),
      className: "",
      style: {},
      textContent: "",
      dataset: {},
      attrs: {},
      children: [],
      onclick: null,
      listeners: {},
      set innerHTML(v) {
        if (v === "") this.children = [];
      },
      get innerHTML() {
        return "";
      },
      setAttribute(k, v) { this.attrs[k] = String(v); },
      addEventListener(ev, fn) { (this.listeners[ev] = this.listeners[ev] || []).push(fn); },
      append(...nodes) { nodes.forEach((n) => this.children.push(n)); },
      appendChild(n) { this.children.push(n); return n; },
      scrollIntoView() {}
    };
    return el;
  };
  const $ = (id) => {
    if (!els.has(id)) els.set(id, makeEl("div", id));
    return els.get(id);
  };

  const storage = new Map();
  const toasts = [];
  const tabs = [];
  const painted = [];
  const currCode = fs.readFileSync(path.join(__dirname, "js", "curriculum.js"), "utf8");
  const ctx = vm.createContext({
    console, Math, Date, Number, String, Array, Object, Set, Map, JSON, Promise,
    setTimeout: () => 1,
    clearTimeout: () => {},
    localStorage: {
      getItem: (k) => (storage.has(k) ? storage.get(k) : null),
      setItem: (k, v) => storage.set(k, String(v))
    },
    document: {
      getElementById: $,
      createElement: (tag) => makeEl(tag)
    },
    $,
    fmt: (n) => String(n),
    toast: (m) => toasts.push(m),
    setTab: (t) => tabs.push(t),
    renderSubjects: () => {},
    renderShop: () => {},
    renderReport: () => {},
    syncTutor: () => {},
    prefetchDeckAudio: () => {},
    withDif: (e) => e,
    interleaveDis: (l) => l,
    paintExercise: (ex) => painted.push(ex),
    showNext: () => {},
    exDeckHead: () => "",
    earn: () => {},
    speakFX: () => Promise.resolve(),
    confetti: () => {},
    catCheer: () => {},
    Mia: { cheer() {} },
    LINES: { good: ["ok"], bad: "no" },
    pick: (a) => a[0],
    recordSessionResult: () => {},
    SUBJECTS: { mat: { em: "➕", nm: "Matemáticas" } },
    attempts: 0,
    curSubj: null,
    curEx: null,
    deckQ: [],
    deckN: 0,
    deckLabel: "",
    deckBonus: 0,
    deckTimer: 0,
    _deckPrefetchTok: 0,
    fetch: () => Promise.resolve({ ok: true, json: () => Promise.resolve(curriculum) })
  });
  ctx.window = ctx;
  ctx.self = ctx;

  vm.runInContext(
    [currCode, stateCode, walletCode, trailCode, deckCode, regCode].join("\n"),
    ctx
  );

  // Migração de save legado preservando coins/subjectStats
  const migrated = vm.runInContext(
    `normalizeState({ v: 1, coins: 350, totalEarned: 500, subjectStats: { mat: { done: 3, right: 3, grade: 10 } } })`,
    ctx
  );
  assert.strictEqual(migrated.coins, 350);
  assert.strictEqual(migrated.subjectStats.mat.done, 3);
  assert.deepStrictEqual(JSON.parse(JSON.stringify(migrated.curLog)), { v: 1, eventos: [] });

  // Carrega currículo, renderiza trilha e #levelLine real
  vm.runInContext(
    `CURRICULUM_DATA = Curriculum.init(${JSON.stringify(curriculum)}); renderWallet(); renderCurriculumTrail();`,
    ctx
  );
  assert.strictEqual($("levelLine").textContent, "Nivel 1 · 0/40 lecciones");

  // Clique em lição bloqueada da unidade 2 mostra aviso amigável sem abrir
  const unitsEl = $("curUnits");
  assert(unitsEl.children.length >= 2);
  const getLessonBtn = (node) => (node && node.className === "cur-lesson-row" ? node.children[0] : node);
  const unit2FirstLessonBtn = getLessonBtn(unitsEl.children[1].children[1].children[0]);
  unit2FirstLessonBtn.onclick();
  assert.strictEqual(toasts[0], "Completa la unidad anterior con 80% para abrir");
  assert.strictEqual(painted.length, 0, "Lição bloqueada não pode abrir");

  // Clique em lição 1 disponível abre via startDeck e registra answer + lesson_close em state.curLog
  const unit1FirstLessonBtn = getLessonBtn(unitsEl.children[0].children[1].children[0]);
  unit1FirstLessonBtn.onclick();
  assert.strictEqual(tabs[0], "ex");
  const totalEx = curriculum.courses[0].units[0].lessons[0].exercises.length;
  assert.strictEqual(painted.length, 1);
  for (let i = 0; i < totalEx; i++) {
    vm.runInContext(`curEx = painted[${i}] || curEx; registerResult(true); nextInDeck();`, Object.assign(ctx, { painted }));
  }
  const savedLog = JSON.parse(storage.get("estudo_v1")).curLog;
  assert.strictEqual(savedLog.eventos.filter((e) => e.type === "answer").length, totalEx);
  assert.strictEqual(savedLog.eventos.filter((e) => e.type === "lesson_close").length, 1);
  assert.strictEqual($("levelLine").textContent, "Nivel 2 · 1/40 lecciones");

  // Banner SRS aparece quando dueAt <= Date.now()
  vm.runInContext(
    `state.curLog = { v: 1, eventos: [{ type: "lesson_close", lessonId: "mat-u1-l1", correct: 5, total: 7, pct: 71, ts: "2020-01-01T00:00:00.000Z" }] }; renderSrsDueBanner();`,
    ctx
  );
  assert.strictEqual($("srsDueBanner").style.display, "");
  assert.strictEqual($("srsDueBannerRev").style.display, "");
  assert.strictEqual($("srsDueBanner").children[0].textContent, "🔁 Repaso de hoy (SRS)");
}

// 8. Guidebook por lição (OSA-02)
{
  let lessonCount = 0;
  for (const c of curriculum.courses) {
    for (const u of c.units) {
      for (const l of u.lessons) {
        lessonCount += 1;
        assert(l.guidebook && typeof l.guidebook === "object" && !Array.isArray(l.guidebook), `${l.id} sem guidebook`);
        assert(Array.isArray(l.guidebook.bullets) && l.guidebook.bullets.length === 3, `${l.id} deve ter 3 bullets`);
        assert(typeof l.guidebook.tip === "string" && l.guidebook.tip.trim().length > 0, `${l.id} sem tip`);
      }
    }
  }
  assert.strictEqual(lessonCount, 40);

  const makeLessonWithGb = (gb) => ({
    v: 1,
    courses: [
      {
        id: "c1",
        units: [
          {
            id: "u1",
            lessons: [
              Object.assign(
                {
                  id: "l1",
                  exercises: [
                    { id: "e1", q: "q1", a: "a1" },
                    { id: "e2", q: "q2", a: "a2" },
                    { id: "e3", q: "q3", a: "a3" },
                    { id: "e4", q: "q4", a: "a4" }
                  ]
                },
                gb === undefined ? {} : { guidebook: gb }
              )
            ]
          }
        ]
      }
    ]
  });

  const noGbRes = validateCurriculum(makeLessonWithGb(undefined));
  assert.strictEqual(noGbRes.valid, false, "validateCurriculum deve rejeitar lição sem guidebook");

  const emptyBulletsRes = validateCurriculum(makeLessonWithGb({ bullets: [], tip: "Dica" }));
  assert.strictEqual(emptyBulletsRes.valid, false, "validateCurriculum deve rejeitar bullets vazio");

  const gb = Curriculum.getGuidebook(curriculum, "mat-u1-l1");
  assert(gb && gb.lessonId === "mat-u1-l1" && gb.courseId === "mat" && gb.unitId === "mat-u1");
  assert(typeof gb.title === "string" && gb.title.length > 0);
  assert(Array.isArray(gb.bullets) && gb.bullets.length === 3);
  assert(typeof gb.tip === "string" && gb.tip.length > 0);

  assert.strictEqual(Curriculum.getGuidebook(curriculum, "id-inexistente"), null);
}

console.log("ALL CURRICULUM TESTS PASSED");
