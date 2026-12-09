"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const reviews = JSON.parse(
  fs.readFileSync(path.join(__dirname, "content", "revisoes-provas.json"), "utf8")
);
assert(Array.isArray(reviews) && reviews.length >= 4, "revisoes-provas.json inválido");

for (const rev of reviews) {
  for (const ex of rev.exercicios) {
    if (Array.isArray(ex.opts)) {
      assert(ex.opts.includes(ex.a), `Resposta ausente em opts: ${ex.q}`);
    }
    if (ex.ditado) {
      assert(!ex.q.includes(ex.ditado), `Ditado vazou no enunciado: ${ex.q}`);
    }
  }
}

const html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
const script = html.match(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/i)[1];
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

console.log("OK");
