"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const reviews = JSON.parse(
  fs.readFileSync(path.join(__dirname, "content", "revisoes-provas.json"), "utf8")
);
assert(Array.isArray(reviews) && reviews.length === 5, "revisoes-provas.json deve ter 5 matérias");

for (const rev of reviews) {
  assert.strictEqual(rev.exercicios.length, 12, `${rev.id} deve ter 12 exercícios`);
  const vfs = rev.exercicios.filter(e => e.tipo === "vf");
  assert(vfs.some(e => e.a !== "Falso") && vfs.some(e => e.a === "Falso"), `${rev.id} precisa de VF verdadeiro e falso`);
  if (rev.id === "cast") {
    assert(vfs.every(e => !e.opts.includes("Verdadeiro") && e.a !== "Verdadeiro"), "cast não pode usar Verdadeiro em galego");
  }
  for (const ex of rev.exercicios) {
    if (Array.isArray(ex.opts)) {
      assert(ex.opts.includes(ex.a), `Resposta ausente em opts: ${ex.q}`);
    }
    if (ex.ditado) {
      assert(!ex.q.includes(ex.ditado), `Ditado vazou no enunciado: ${ex.q}`);
    }
  }
}

const galRev = reviews.find(r => r.id === "gal");
assert(!galRev.exercicios[9].q.includes("(ca-ma-ri-ña)"), "gal #10 não pode dar spoiler da separação silábica");
const castRev = reviews.find(r => r.id === "cast");
assert(!castRev.exercicios[6].q.includes("después de llover"), "cast #7 não pode dar spoiler da dedução");

const html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
const revStart = html.indexOf('id="card-rev"');
const tiendaStart = html.indexOf("<!-- TIENDA -->");
const examRevPos = html.indexOf('id="examReviews"');
assert(revStart !== -1 && tiendaStart !== -1 && examRevPos !== -1, "Seções card-rev / examReviews não encontradas");
assert(examRevPos > revStart && examRevPos < tiendaStart, "examReviews deve estar dentro de #card-rev e não em #card-ex");
for (const oldId of ["btnRev1", "btnRev2", "revHint", "rev2Hint"]) {
  assert(!html.includes(oldId), `${oldId} não deve existir mais em index.html`);
}
const script = html.match(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/i)[1];
const start = script.indexOf("function paintPapel(");
const end = script.indexOf("function startDeck(");
assert(start !== -1 && end !== -1, "Funções não encontradas em index.html");
const snippet = script.slice(start, end);

function makeEl(tag) {
  const el = {
    tagName: tag.toUpperCase(),
    className: "",
    textContent: "",
    innerHTML: "",
    style: {},
    hidden: false,
    children: [],
    dataset: {},
    appendChild(c) { this.children.push(c); return c; },
    append(...cs) { cs.forEach(c => this.appendChild(c)); },
    onclick: null
  };
  return el;
}

const spoken = [];
const els = { exFb: makeEl("div"), exQ: makeEl("div") };
const ctx = {
  exAnswered: false,
  speak(t) { spoken.push(t); },
  discFinish() {},
  $: id => els[id] || (els[id] = makeEl("div")),
  document: { createElement: makeEl }
};
vm.runInNewContext(snippet, ctx);

const gal = reviews.find(r => r.id === "gal");
const out = ctx.interleaveDis(gal.exercicios);
assert.strictEqual(out[5].opts.length, 4, "Galega #6 perdeu opções");
assert.strictEqual(out[11].opts.length, 4, "Galega #12 perdeu opções");

const normalSample = [
  { q: "1", a: "a", opts: ["a", "b"] },
  { q: "2", a: "b", opts: ["a", "b"] },
  { q: "Capital de Galicia?", a: "Santiago", opts: ["Santiago", "Vigo"] }
];
assert.strictEqual(ctx.interleaveDis(normalSample)[2].tipo, "dis", "Pergunta factual curta deve virar dis");

const box = makeEl("div");
const ditadoEx = gal.exercicios[4];
ctx.paintPapel(ditadoEx, box);
assert(spoken.every(s => !s.includes(ditadoEx.ditado)), "speak() não pode falar a frase do ditado");
assert.strictEqual(box.children[0].className, "ditado-card", "Primeiro elemento deve ser .ditado-card");
assert(box.children[0].innerHTML.includes("<svg"), ".ditado-card deve conter imagem SVG");
const btn = box.children[1];
const texto = box.children[2];
assert.strictEqual(texto.hidden, true, "Frase do ditado deve iniciar oculta");
btn.onclick();
assert.strictEqual(texto.hidden, false, "Clique deve revelar a frase do ditado");
assert.strictEqual(texto.children[1].textContent, ditadoEx.ditado, "Texto revelado deve ser a frase do ditado");
btn.onclick();
assert.strictEqual(texto.hidden, true, "Segundo clique deve ocultar novamente");

const normStart = script.indexOf("const NUMW=");
const normEnd = script.indexOf("function showAnswerCard(");
assert(normStart !== -1 && normEnd !== -1, "answersMatch não encontrado em index.html");
vm.runInNewContext(script.slice(normStart, normEnd), ctx);
assert.strictEqual(ctx.answersMatch("2647", "2.647"), true, "Deve aceitar ponto de milhar em mat #6");
assert.strictEqual(ctx.answersMatch("4", "catro"), true, "Deve aceitar 'catro' em gal #10");
for (const rev of reviews) {
  for (const ex of rev.exercicios.filter(e => e.tipo === "escri")) {
    assert.strictEqual(ctx.answersMatch(ex.a, ex.a), true, `escri deve aceitar própria resposta: ${ex.a}`);
  }
}

const revStartFn = script.indexOf("function renderExamReviews(");
const revEndFn = script.indexOf("fetch(\"content/revisoes-provas.json");
assert(revStartFn !== -1 && revEndFn !== -1, "renderExamReviews não encontrado em index.html");
const deckCalls = [];
const revEls = { examReviews: makeEl("div") };
const revCtx = {
  $: id => revEls[id] || (revEls[id] = makeEl("div")),
  document: { createElement: makeEl },
  startDeck(list, label, bonus, timer, keepTypes) {
    deckCalls.push({ list, label, bonus, timer, keepTypes });
  }
};
vm.runInNewContext(script.slice(revStartFn, revEndFn), revCtx);
revCtx.renderExamReviews(reviews);
const grid = revEls.examReviews.children[0];
assert(grid && grid.children.length === 5, "Devem ser renderizados 5 cards de matéria");
grid.children.forEach((card, i) => {
  assert.strictEqual(card.className, "exam-rev-card");
  const partsBox = card.children[1];
  assert.strictEqual(partsBox.children.length, 2, `${reviews[i].id} deve ter 2 partes`);
  partsBox.children[0].onclick();
  partsBox.children[1].onclick();
  const c1 = deckCalls[deckCalls.length - 2];
  const c2 = deckCalls[deckCalls.length - 1];
  assert.strictEqual(c1.list.length, 6, `${reviews[i].id} Parte 1 deve ter 6 exercícios`);
  assert.strictEqual(c2.list.length, 6, `${reviews[i].id} Parte 2 deve ter 6 exercícios`);
  assert.strictEqual(c1.keepTypes, true);
  assert.strictEqual(c2.keepTypes, true);
  assert(c1.label.includes("Parte 1") && c2.label.includes("Parte 2"));
  assert.deepStrictEqual(c1.list.concat(c2.list), reviews[i].exercicios, `${reviews[i].id} partes devem cobrir todos os 12 exercícios`);
});

console.log("OK");
