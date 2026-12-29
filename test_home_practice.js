"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const ROOT = __dirname;
const html = fs.readFileSync(path.join(ROOT, "index.html"), "utf8");
const libro = JSON.parse(fs.readFileSync(path.join(ROOT, "content", "ejercicios-libro.json"), "utf8"));
const reviews = JSON.parse(fs.readFileSync(path.join(ROOT, "content", "revisoes-provas.json"), "utf8"));

const scriptMatch = html.match(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/i);
assert(scriptMatch, "Bloco <script> principal não encontrado em index.html");
const script = scriptMatch[1];

// 1. Extrair answersMatch de index.html e validar content/ejercicios-libro.json
const normStart = script.indexOf("const NUMW=");
const normEnd = script.indexOf("function showAnswerCard(");
assert(normStart !== -1 && normEnd !== -1, "answersMatch não encontrado em index.html");
const normCtx = {};
vm.runInNewContext(script.slice(normStart, normEnd), normCtx);

const RECENT_SUBJS = ["mat", "gal", "cast", "nat", "soc"];
for (const subj of RECENT_SUBJS) {
  assert(Array.isArray(libro[subj]), `${subj} ausente em ejercicios-libro.json`);
  const recent = libro[subj].filter(e => e && e.recente === true);
  assert(recent.length >= 12, `${subj} precisa de >= 12 itens recentes (tem ${recent.length})`);
  for (const ex of recent) {
    assert.notStrictEqual(ex.tipo, "papel", `${subj} não pode ter tipo 'papel' em recentes`);
    assert.strictEqual(ex.tema, subj, `${subj} recente deve ter tema === '${subj}'`);
    assert([1, 2, 3].includes(Number(ex.dif)), `${subj} recente deve ter dif em [1,2,3]: ${ex.q}`);
    const tipo = ex.tipo || "mc";
    if (tipo === "opt" || tipo === "mc" || tipo === "vf") {
      assert(Array.isArray(ex.opts) && ex.opts.length >= 2, `opts inválidas em ${subj}: ${ex.q}`);
      assert(ex.opts.includes(ex.a), `Resposta '${ex.a}' ausente em opts em ${subj}: ${ex.q}`);
      assert.strictEqual(new Set(ex.opts).size, ex.opts.length, `opts duplicadas em ${subj}: ${ex.q}`);
      assert(ex.opts.every(o => String(o).length <= 55), `opts > 55 chars em ${subj}: ${ex.q}`);
      if (subj === "cast") {
        assert(
          ex.a !== "Verdadeiro" && ex.opts.every(o => o !== "Verdadeiro"),
          `cast não pode usar 'Verdadeiro': ${ex.q}`
        );
      }
    } else if (tipo === "ordenar") {
      assert(Array.isArray(ex.pasos) && ex.pasos.length >= 3, `ordenar precisa pasos >= 3 em ${subj}: ${ex.q}`);
    } else if (tipo === "parejas") {
      assert(Array.isArray(ex.pares) && ex.pares.length >= 3, `parejas precisa pares >= 3 em ${subj}: ${ex.q}`);
    } else if (tipo === "escri") {
      assert.strictEqual(
        normCtx.answersMatch(ex.a, ex.a),
        true,
        `escri recente falhou answersMatch(a, a) em ${subj}: ${ex.a}`
      );
    }
  }
}

// 2. Validar UI (#btnPractice) e comportamento em vm com blocos reais de index.html
assert(
  /<button[^>]*id="btnPractice"[^>]*>[\s\S]*?Práctica<b>últimos temas · 24<\/b>/.test(html),
  '#btnPractice deve mostrar "últimos temas · 24"'
);

function sliceBetween(src, startMarker, endMarker) {
  const s = src.indexOf(startMarker);
  assert(s !== -1, `Marcador inicial não encontrado: ${startMarker}`);
  const e = src.indexOf(endMarker, s);
  assert(e !== -1, `Marcador final não encontrado: ${endMarker}`);
  return src.slice(s, e);
}

const fotoCode = sliceBetween(script, "const FOTO_EX=[", "const FOTO_EXTRA=[");
const bookCode = sliceBetween(script, "const PRACTICE_N=24;", 'fetch("content/ejercicios-libro.json');
const pracCode = sliceBetween(script, "function buildPractice(){", "/* regla de recompensa:");
const blitzCode = sliceBetween(script, "function buildBlitzPool(){", '$("btnBlitz").onclick=');

function createHomeCtx(libroData) {
  const ctx = vm.createContext({
    state: { curDif: 1, custom: [] },
    curEx: null,
    SUBJECTS: { mat: {}, gal: {}, cast: {}, nat: {}, soc: {}, ingles: {} },
    Math: Object.create(Math)
  });
  vm.runInContext([fotoCode, bookCode, pracCode, blitzCode].join("\n"), ctx);
  if (libroData) {
    vm.runInContext("d => Object.assign(BOOK, d)", ctx)(libroData);
  }
  ctx.setExamRevInteractive = list => vm.runInContext("l => { EXAM_REV_INTERACTIVE = l; }", ctx)(list);
  ctx.getFotoEx = () => vm.runInContext("FOTO_EX", ctx);
  return ctx;
}

// 2a. Testar bookPick("nat", 1) e bookPick("ingles", 1)
const ctx = createHomeCtx(libro);
for (let i = 1; i <= 12; i++) {
  const prevQ = ctx.curEx ? ctx.curEx.q : null;
  const ex = ctx.bookPick("nat", 1);
  assert(ex && ex.q, `bookPick("nat", 1) retornou nulo na chamada ${i}`);
  if (prevQ) {
    assert.notStrictEqual(ex.q, prevQ, `bookPick("nat", 1) repetiu curEx.q na chamada ${i}`);
  }
  if (i % 4 !== 0) {
    assert.strictEqual(ex.recente, true, `bookPick("nat", 1) deve retornar recente na chamada ${i}`);
  }
  ctx.curEx = ex;
}

// Confirmar que na 4a chamada o banco completo é permitido (não restringe apenas a recent)
const ctxFullBank = createHomeCtx({
  nat: [
    { q: "recent_q", a: "1", opts: ["1", "2"], dif: 1, tema: "nat", recente: true },
    { q: "legacy_q", a: "1", opts: ["1", "2"], dif: 1, tema: "nat" }
  ],
  ingles: libro.ingles
});
ctxFullBank.Math.random = () => 0.99; // escolhe o último item quando ambos estão no pool
for (let i = 1; i <= 3; i++) {
  const ex = ctxFullBank.bookPick("nat", 1);
  assert.strictEqual(ex.q, "recent_q", `Chamada ${i} deve usar apenas pool recent`);
}
const fourth = ctxFullBank.bookPick("nat", 1);
assert.strictEqual(fourth.q, "legacy_q", "4a chamada deve permitir o banco completo");

const ingEx = ctx.bookPick("ingles", 1);
assert(ingEx && ingEx.q && [1, 2, 3].includes(Number(ingEx.dif)), 'bookPick("ingles", 1) deve funcionar normalmente');

// 2b. Testar buildPractice() com libro carregado
const practice = ctx.buildPractice();
assert.strictEqual(practice.length, 24, "buildPractice() deve retornar 24 itens");
const practiceQs = new Set();
const practiceTemas = new Set();
for (const ex of practice) {
  assert.strictEqual(ex.recente, true, `Item em buildPractice() deve ser recente: ${ex.q}`);
  assert.notStrictEqual(ex.tipo, "papel", `Item em buildPractice() não pode ser 'papel': ${ex.q}`);
  assert(!practiceQs.has(ex.q), `Duplicata em buildPractice(): ${ex.q}`);
  practiceQs.add(ex.q);
  practiceTemas.add(ex.tema);
}
for (const subj of RECENT_SUBJS) {
  assert(practiceTemas.has(subj), `buildPractice() deve cobrir a matéria '${subj}'`);
}

// 2c. Testar buildBlitzPool() com libro carregado
const blitz = ctx.buildBlitzPool();
assert(blitz.length >= 12, `buildBlitzPool() deve retornar >= 12 itens (retornou ${blitz.length})`);
for (const ex of blitz) {
  assert(!ex.tipo || ex.tipo === "mc" || ex.tipo === "vf", `Tipo inválido no blitz: ${ex.tipo}`);
  assert(Array.isArray(ex.opts) && ex.opts.length >= 2, `Blitz requer opts: ${ex.q}`);
  assert(ex.opts.every(o => String(o).length <= 60), `Opção > 60 chars no blitz: ${ex.q}`);
}

// 2d. Testar fallback com BOOK vazio -> FOTO_EX
const ctxEmpty = createHomeCtx(null);
const fotoQs = new Set(ctxEmpty.getFotoEx().map(e => e.q));
const fbPractice = ctxEmpty.buildPractice();
assert.strictEqual(fbPractice.length, 24, "Fallback buildPractice() deve retornar 24 itens");
assert(fbPractice.every(e => fotoQs.has(e.q)), "Fallback buildPractice() deve usar FOTO_EX");

const fbBlitz = ctxEmpty.buildBlitzPool();
assert(fbBlitz.length >= 12, "Fallback buildBlitzPool() deve retornar >= 12 itens");
assert(fbBlitz.every(e => fotoQs.has(e.q)), "Fallback buildBlitzPool() deve usar FOTO_EX");

// 2e. Testar fallback com BOOK vazio e EXAM_REV_INTERACTIVE preenchido via revisoes-provas.json
const ctxRev = createHomeCtx(null);
const revInteractive = [];
reviews.forEach(m => {
  (m.exercicios || []).forEach(e => {
    if (e && e.tipo !== "papel") {
      revInteractive.push(Object.assign({}, e, { tema: m.id || e.tema || "", recente: true }));
    }
  });
});
ctxRev.setExamRevInteractive(revInteractive);

const revPractice = ctxRev.buildPractice();
assert.strictEqual(revPractice.length, 24, "Fallback EXAM_REV_INTERACTIVE buildPractice() deve retornar 24 itens");
assert(revPractice.every(e => e.recente === true && e.tipo !== "papel"), "Fallback EXAM_REV_INTERACTIVE deve excluir papel");

const revBlitz = ctxRev.buildBlitzPool();
assert(revBlitz.length >= 12, "Fallback EXAM_REV_INTERACTIVE buildBlitzPool() deve retornar >= 12 itens");
assert(
  revBlitz.every(e => !e.tipo || e.tipo === "mc" || e.tipo === "vf"),
  "Fallback EXAM_REV_INTERACTIVE buildBlitzPool() só pode conter mc/vf"
);

console.log("OK");
