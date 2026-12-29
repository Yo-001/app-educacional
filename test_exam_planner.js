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

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "app-edu-exm-check-"));
try {
  scriptBlocks.forEach((code, idx) => {
    const tmpFile = path.join(tmpDir, `script_${idx}.js`);
    fs.writeFileSync(tmpFile, code, "utf8");
    execFileSync(process.execPath, ["--check", tmpFile], { stdio: "pipe" });
  });
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

// 2. Validar HTML: novos IDs e ausência dos proibidos
for (const id of [
  "dailyExamPlan", "inExamenTitulo", "inExamenFecha", "examPlansList",
  "examModeBar", "btnExamModeAmbos", "btnExamModeFotos", "btnExamModeTemas",
  "examStepFotos", "examStepTemas", "btnExamenCamera", "fileExamenCam",
  "btnExamenLimparFotos", "examenOcrDetails", "examReadyHint"
]) {
  assert(html.includes(`id="${id}"`), `#${id} ausente em index.html`);
}
const fileCamMatch = html.match(/<input[^>]*id="fileExamenCam"[^>]*>/i);
assert(fileCamMatch && /capture="environment"/i.test(fileCamMatch[0]),
  '#fileExamenCam deve possuir capture="environment"');
for (const oldId of ["btnRev1", "btnRev2", "revHint", "rev2Hint"]) {
  assert(!html.includes(oldId), `ID proibido encontrado em index.html: ${oldId}`);
}
const revStart = html.indexOf('id="card-rev"');
const dailyPos = html.indexOf('id="dailyExamPlan"');
const examRevPos = html.indexOf('id="examReviews"');
const tiendaPos = html.indexOf("<!-- TIENDA -->");
assert(revStart !== -1 && dailyPos > revStart && dailyPos < examRevPos && examRevPos < tiendaPos,
  "#dailyExamPlan deve ficar em #card-rev logo acima de #examReviews e antes de <!-- TIENDA -->");

const examenCardStart = html.indexOf('id="card-examen"');
const genBtnPos = html.indexOf('id="btnGenExamen"');
const tituloPos = html.indexOf('id="inExamenTitulo"');
const fechaPos = html.indexOf('id="inExamenFecha"');
const plansListPos = html.indexOf('id="examPlansList"');
assert(tituloPos > examenCardStart && fechaPos > examenCardStart && tituloPos < genBtnPos && fechaPos < genBtnPos,
  "#inExamenTitulo e #inExamenFecha devem ficar em #card-examen acima de #btnGenExamen");
assert(plansListPos > genBtnPos, "#examPlansList deve ficar ao final de #card-examen");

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
const escHtmlCode = sliceBetween(
  mainScript,
  "function escHtml(s){",
  "const PIN_LS_KEY="
);
const plannerCode = sliceBetween(
  mainScript,
  "/* ============== PLANO DE EXAMENES + SRS (EXM-01) ============== */",
  "/* ======= MÍA STUDIO: promoción de repaso, aviso, banner, reproductor y mini-quiz ======= */"
);
const examInputCode = sliceBetween(
  mainScript,
  "/* ======= 🎓 Generación con IA (backend Cloud Run + fallback offline) ======= */",
  'if($("btnExamModeAmbos"))'
);

function createHarness(opts = {}) {
  let now = opts.now || Date.UTC(2026, 11, 11, 12, 0, 0);
  const storage = new Map();
  const fetches = [];
  const elements = new Map();
  const decksStarted = [];

  if (opts.syncCfg) storage.set("estudo_sync_v1", JSON.stringify(opts.syncCfg));

  function makeEl(id = "") {
    return {
      id,
      style: {},
      textContent: "",
      innerHTML: "",
      value: "",
      dataset: {},
      onclick: null,
      querySelectorAll() { return []; }
    };
  }
  const $ = id => {
    if (!elements.has(id)) elements.set(id, makeEl(id));
    return elements.get(id);
  };

  const ctx = {
    BACKEND_URL: "https://backend.test",
    Date: class extends Date {
      constructor(...args) { super(...(args.length ? args : [now])); }
      static now() { return now; }
      static parse(s) { return Date.parse(s); }
    },
    Math,
    Number,
    String,
    Array,
    Object,
    JSON,
    Set,
    URLSearchParams,
    crypto: require("crypto").webcrypto,
    AbortController: global.AbortController,
    setTimeout,
    clearTimeout,
    SUBJECTS: {},
    _examPhotoCount: 0,
    localStorage: {
      getItem: k => (storage.has(k) ? storage.get(k) : null),
      setItem: (k, v) => storage.set(k, String(v))
    },
    location: { protocol: "https:", origin: "https://example.test", pathname: "/", search: "", hash: "", href: "https://example.test/" },
    history: { replaceState() {} },
    navigator: {},
    document: { visibilityState: "visible", hidden: false, addEventListener() {}, body: { dataset: {} } },
    fetch: async (url, reqOpts) => {
      fetches.push({ url, opts: reqOpts });
      if (opts.onFetch) return opts.onFetch(url, reqOpts);
      return { ok: true, status: 200, async json() { return { ok: true, plansUpdatedAt: now }; } };
    },
    $,
    setTab() {},
    toast() {},
    renderWallet() {},
    renderShop() {},
    renderReport() {},
    renderAvatar() {},
    updateExamUI() {},
    renderBoard() {},
    renderBoardBar() {},
    examSubjectBadgeText(m) { return m || "Todas"; },
    startDeck(list, label, bonus) { decksStarted.push({ list, label, bonus }); }
  };

  vm.createContext(ctx);
  vm.runInContext(stateCode + "\n" + escHtmlCode + "\n" + syncCode + "\n" + plannerCode + "\n" + examInputCode, ctx);
  return {
    ctx,
    $,
    fetches,
    decksStarted,
    setNow(t) { now = t; },
    evalIn: code => vm.runInContext(code, ctx)
  };
}

async function runTests() {
  // Teste 1: addExamPlan / removeExamPlan múltiplos exames sem apagar anteriores
  {
    const h = createHarness();
    const p1 = h.ctx.addExamPlan({
      id: "p_mat",
      title: "Matemáticas T5",
      date: "2026-12-15",
      subject: "mat",
      exercises: [{ q: "¿2+2?", a: "4", opts: ["3", "4"] }]
    });
    const p2 = h.ctx.addExamPlan({
      id: "p_soc",
      title: "Sociales T4",
      date: "2026-12-13",
      subject: "soc",
      exercises: [{ q: "¿Capital de España?", a: "Madrid", opts: ["Madrid", "Vigo"] }]
    });
    assert(p1 && p2, "Ambos exames devem ser adicionados");
    let plans = h.evalIn("state.examPlans");
    assert.strictEqual(plans.length, 2, "addExamPlan não deve apagar exames anteriores");
    assert(h.fetches.some(f => f.url.endsWith("/sync/plans") === false) === false);

    // Remover um exame mantém o outro
    const removed = h.ctx.removeExamPlan("p_mat");
    assert.strictEqual(removed, true);
    plans = h.evalIn("state.examPlans");
    assert.strictEqual(plans.length, 1);
    assert.strictEqual(plans[0].id, "p_soc");

    // Teto máximo de 8 exames
    for (let i = 0; i < 10; i++) {
      h.ctx.addExamPlan({
        id: "extra_" + i,
        title: "Exame " + i,
        date: "2026-12-20",
        exercises: [{ q: "Q" + i, a: "A", opts: ["A", "B"] }]
      });
    }
    assert.strictEqual(h.evalIn("state.examPlans").length, 8, "Máximo de 8 exames deve ser respeitado");
  }

  // Teste 2: updateExamSrs 1d erro e 3->7->21d acertos + recordExamSrsResult
  {
    const h = createHarness();
    const t0 = Date.UTC(2026, 11, 11, 12, 0, 0);
    const DAY = 86400000;
    const key = "p1:abc";

    const eErr = h.ctx.updateExamSrs(key, false, t0);
    assert.strictEqual(eErr.intervalDays, 1, "Erro deve agendar revisão para 1 dia");
    assert.strictEqual(eErr.dueAt, t0 + 1 * DAY);
    assert.strictEqual(eErr.lastOk, false);

    const e1 = h.ctx.updateExamSrs(key, true, t0 + 1 * DAY);
    assert.strictEqual(e1.intervalDays, 3, "1º acerto deve agendar para 3 dias");
    assert.strictEqual(e1.dueAt, t0 + 4 * DAY);

    const e2 = h.ctx.updateExamSrs(key, true, t0 + 4 * DAY);
    assert.strictEqual(e2.intervalDays, 7, "2º acerto deve agendar para 7 dias");
    assert.strictEqual(e2.dueAt, t0 + 11 * DAY);

    const e3 = h.ctx.updateExamSrs(key, true, t0 + 11 * DAY);
    assert.strictEqual(e3.intervalDays, 21, "3º acerto deve agendar para 21 dias");
    assert.strictEqual(e3.dueAt, t0 + 32 * DAY);

    h.ctx.recordExamSrsResult("p1:daily", true, t0);
    h.ctx.recordExamSrsResult("p1:daily2", false, t0);
    const dailyDone = h.evalIn("state.examDailyDone");
    assert.strictEqual(dailyDone.date, "2026-12-11");
    assert.strictEqual(dailyDone.count, 2);
  }

  // Teste 3: buildDailyExamPlan prioriza erros/vencidos e exame mais próximo, teto <=8 e <=15 min
  {
    const h = createHarness();
    const now = Date.UTC(2026, 11, 11, 12, 0, 0);
    const exNear = Array.from({ length: 6 }, (_, i) => ({ q: `Near ${i}`, a: "A", opts: ["A", "B"] }));
    const exFar = Array.from({ length: 6 }, (_, i) => ({ q: `Far ${i}`, a: "A", opts: ["A", "B"] }));
    const plans = [
      { id: "far", title: "Longe", date: "2026-12-22", subject: "soc", exercises: exFar },
      { id: "near", title: "Perto", date: "2026-12-13", subject: "mat", exercises: exNear }
    ];
    const errKey = h.ctx.examCardKey("far", exFar[4]);
    const okFutureKey = h.ctx.examCardKey("near", exNear[0]);
    const srs = {
      [errKey]: { box: 0, lastOk: false, dueAt: now + 86400000 },
      [okFutureKey]: { box: 1, lastOk: true, dueAt: now + 3 * 86400000 }
    };

    const daily = h.ctx.buildDailyExamPlan(plans, srs, now);
    assert(daily.queue.length <= 8 && daily.queue.length > 0, "Fila diária deve respeitar teto <= 8");
    assert(daily.estMinutes <= 15 && daily.estMinutes >= 5, "Tempo estimado deve ficar entre 5 e 15 min");
    assert.strictEqual(daily.queue[0]._srsKey, errKey, "Erro anterior deve vir antes das novas mesmo sendo de exame mais distante");
    assert.strictEqual(daily.queue[1]._planId, "near", "Questões novas devem priorizar exame mais próximo");
    assert(!daily.queue.some(q => q._srsKey === okFutureKey), "Questão já acertada e não vencida não deve entrar");
    assert(daily.queue.every(q => q.exam === true && typeof q._planId === "string" && typeof q._srsKey === "string"),
      "Itens da fila devem estar marcados com exam:true, _planId e _srsKey");
  }

  // Teste 4: renderExamPlansUI escapa <script>
  {
    const h = createHarness();
    h.ctx.addExamPlan({
      id: "xss_<script>alert(1)</script>",
      title: '<script>alert("xss")</script>Matemáticas',
      date: "2026-12-16",
      subject: "mat",
      exercises: [{ q: "1+1?", a: "2", opts: ["1", "2"] }]
    });
    h.ctx.renderExamPlansUI();
    const dailyHtml = h.$("dailyExamPlan").innerHTML;
    const listHtml = h.$("examPlansList").innerHTML;
    assert(dailyHtml.includes("&lt;script&gt;"), "Título deve ser escapado em #dailyExamPlan");
    assert(!dailyHtml.includes("<script>"), "<script> cru não pode aparecer em #dailyExamPlan");
    assert(listHtml.includes("&lt;script&gt;"), "Título/ID devem ser escapados em #examPlansList");
    assert(!listHtml.includes("<script>"), "<script> cru não pode aparecer em #examPlansList");
  }

  // Teste 5: pullCloudState em mode==="child" importa examPlans sem apagar exDone/examSrs
  {
    const remotePlans = [
      { id: "cloud_p1", title: "Inglés T3", date: "2026-12-18", subject: "ingles", exercises: [{ q: "Cat?", a: "Gato", opts: ["Gato", "Perro"] }] }
    ];
    const h = createHarness({
      syncCfg: { code: "FAM-7K2M-9P4Q", mode: "child", updatedAt: 5000, plansUpdatedAt: 1000, lastSyncOkAt: 5000, lastError: "" },
      onFetch: async () => ({
        ok: true,
        status: 200,
        async json() {
          return {
            ok: true,
            updatedAt: 4000,
            plansUpdatedAt: 9000,
            examPlans: remotePlans,
            state: { v: 1, exDone: 2, exRight: 1, examSrs: {} }
          };
        }
      })
    });
    h.evalIn(`
      state.exDone = 25;
      state.exRight = 22;
      state.examSrs = { "k1": { box: 2, lastOk: true, dueAt: 9999999999999 } };
    `);

    const ok = await h.ctx.pullCloudState({ silent: true });
    assert.strictEqual(ok, true);
    const st = h.evalIn("state");
    const cfg = h.evalIn("syncCfg");
    assert.strictEqual(st.examPlans.length, 1, "examPlans remoto deve ser importado");
    assert.strictEqual(st.examPlans[0].id, "cloud_p1");
    assert.strictEqual(cfg.plansUpdatedAt, 9000);
    assert.strictEqual(st.exDone, 25, "exDone local não pode ser apagado ao importar examPlans");
    assert.strictEqual(st.examSrs.k1.box, 2, "examSrs local não pode ser apagado ao importar examPlans");
  }

  // Teste 6: EXM-02 modos flexíveis, validação flexível e generarIA com foto curta
  {
    const h = createHarness({
      onFetch: async (url, reqOpts) => {
        if (url.endsWith("/generate")) {
          return {
            ok: true,
            status: 200,
            async json() {
              return { ejercicios: [{ q: "¿24+15?", a: "39", opts: ["38", "39"] }] };
            }
          };
        }
        return { ok: true, status: 200, async json() { return { ok: true }; } };
      }
    });

    h.$("txtExamen").value = "Tabuada do 7";
    h.$("txtExamenOCR").value = "Sumas 24 + 15";

    h.ctx.setExamInputMode("fotos");
    assert.strictEqual(h.$("examStepTemas").style.display, "none", 'modo "fotos" deve ocultar #examStepTemas');
    assert.strictEqual(h.$("examStepFotos").style.display, "", 'modo "fotos" deve exibir #examStepFotos');

    h.ctx.setExamInputMode("temas");
    assert.strictEqual(h.$("examStepFotos").style.display, "none", 'modo "temas" deve ocultar #examStepFotos');
    assert.strictEqual(h.$("examStepTemas").style.display, "", 'modo "temas" deve exibir #examStepTemas');

    h.ctx.setExamInputMode("ambos");
    assert.strictEqual(h.$("examStepFotos").style.display, "", 'modo "ambos" deve exibir #examStepFotos');
    assert.strictEqual(h.$("examStepTemas").style.display, "", 'modo "ambos" deve exibir #examStepTemas');
    assert.strictEqual(h.$("txtExamen").value, "Tabuada do 7", "#txtExamen deve ser preservado ao alternar modos");
    assert.strictEqual(h.$("txtExamenOCR").value, "Sumas 24 + 15", "#txtExamenOCR deve ser preservado ao alternar modos");

    assert.strictEqual(h.ctx.validateExamInput({ ocr: "", top: "", mat: "" }), false);
    assert.strictEqual(h.ctx.validateExamInput({ ocr: "Sumas", top: "", mat: "" }), true);
    assert.strictEqual(h.ctx.validateExamInput({ ocr: "", top: "Multiplicaciones", mat: "" }), true);
    assert.strictEqual(h.ctx.validateExamInput({ ocr: "", top: "", mat: "mat" }), true);
    assert.strictEqual(h.ctx.validateExamInput({ ocr: "foto", top: "tema", mat: "nat" }), true);

    const exs = await h.ctx.generarIA("Sumas 24 + 15", "", "");
    assert(Array.isArray(exs) && exs.length === 1, "generarIA deve retornar exercícios válidos");
    const genCall = h.fetches.find(f => f.url.endsWith("/generate"));
    assert(genCall, "generarIA deve chamar /generate");
    const sentBody = JSON.parse(genCall.opts.body);
    assert(typeof sentBody.topics === "string" && sentBody.topics.trim().length > 0,
      "generarIA deve enviar topics preenchido para fotos curtas");
    assert.strictEqual(sentBody.topics, "Sumas 24 + 15");
  }

  console.log("ALL EXAM PLANNER TESTS PASSED (6/6)");
}

runTests().catch(err => {
  console.error(err);
  process.exit(1);
});
