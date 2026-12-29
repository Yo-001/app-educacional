"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const os = require("os");
const vm = require("vm");
const { execFileSync } = require("child_process");

const INDEX_PATH = path.join(__dirname, "index.html");
const html = fs.readFileSync(INDEX_PATH, "utf8");

// 1. Validar sintaxe dos blocos <script> com `node --check`
const scriptBlocks = [...html.matchAll(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m => m[1]);
assert(scriptBlocks.length >= 1, "Nenhum bloco <script> encontrado em index.html");

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "app-edu-hw-check-"));
try {
  scriptBlocks.forEach((code, idx) => {
    const tmpFile = path.join(tmpDir, `script_${idx}.js`);
    fs.writeFileSync(tmpFile, code, "utf8");
    execFileSync(process.execPath, ["--check", tmpFile], { stdio: "pipe" });
  });
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

// 2. Validar presença dos novos IDs no HTML e posicionamento esperado
const requiredIds = [
  "btnExHint",
  "exHintBox",
  "chatPhotoBar",
  "chatPhotoPrev",
  "btnChatPhotoClear",
  "homeworkModeBar",
  "btnHomeworkDone",
  "chatPhotoIn",
  "btnChatPhoto"
];
for (const id of requiredIds) {
  assert(html.includes(`id="${id}"`), `#${id} ausente em index.html`);
}
assert(html.includes("Toca 🎤 para hablar o 📷 para mostrar tu deber a Mía."), "#chatHint não atualizado");
assert(html.indexOf('id="exFb"') < html.indexOf('id="btnExHint"'), "#btnExHint deve ficar após #exFb");
assert(html.indexOf('id="exHintBox"') < html.indexOf('id="btnNextEx"'), "#exHintBox deve ficar antes de #btnNextEx");

function sliceBetween(src, startMarker, endMarker) {
  const s = src.indexOf(startMarker);
  assert(s !== -1, `Marcador inicial não encontrado: ${startMarker}`);
  const e = src.indexOf(endMarker, s);
  assert(e !== -1, `Marcador final não encontrado: ${endMarker}`);
  return src.slice(s, e);
}

const mainScript = scriptBlocks[0];
const speechAndTabCode = sliceBetween(
  mainScript,
  "let speechPlaying=0;",
  "function syncTutor(){"
);
const chatAndMicCode = sliceBetween(
  mainScript,
  "let chatHist=[], chatBusy=false, chatStarted=false;",
  "/* ============== INFORME ============== */"
);
const homeworkCode = sliceBetween(
  mainScript,
  "/* ============== DEVER DE CASA AO VIVO (TUT-01) ============== */",
  "/* ======= 🎓 Generación con IA (backend Cloud Run + fallback offline) ======= */"
);

function createHarness(opts = {}) {
  const elements = new Map();
  function makeEl(id = "", tag = "DIV") {
    return {
      id,
      tagName: tag,
      style: {},
      dataset: {},
      textContent: "",
      value: "",
      src: "",
      alt: "",
      title: "",
      disabled: false,
      className: "",
      children: [],
      scrollTop: 0,
      scrollHeight: 100,
      classList: {
        toggle() {},
        add() {},
        remove() {},
        contains() { return false; }
      },
      appendChild(c) { this.children.push(c); return c; },
      addEventListener() {},
      focus() {},
      click() {},
      onclick: null,
      onchange: null
    };
  }
  const $ = id => {
    if (!elements.has(id)) elements.set(id, makeEl(id));
    return elements.get(id);
  };
  [
    "speech", "chatLog", "chatIn", "chatTyping", "btnChatSend", "chatName",
    "nameRow", "btnEditName", "btnMic", "chatHint", "chatPhotoBar",
    "chatPhotoPrev", "btnChatPhotoClear", "homeworkModeBar", "btnHomeworkDone",
    "chatPhotoIn", "btnChatPhoto", "btnExHint", "exHintBox"
  ].forEach($);

  const chatCalls = [];
  const speakCalls = [];
  let offline = !!opts.offline;

  async function fetchFake(url, req = {}) {
    if (offline) throw new Error("Network error");
    const body = JSON.parse(req.body || "{}");
    chatCalls.push({ url, body });
    if (body.mode === "hint") {
      return {
        ok: true,
        status: 200,
        json: async () => ({ text: `Pista ${body.exercise.hintStep}: piensa paso a paso.` })
      };
    }
    return {
      ok: true,
      status: 200,
      json: async () => ({ text: "¡Vamos a verlo juntas! ¿Qué ves primero?" })
    };
  }

  const ctx = vm.createContext({
    Date,
    Math,
    Promise,
    Set,
    Map,
    Error,
    String,
    Number,
    Array,
    JSON,
    Object,
    setTimeout,
    clearTimeout,
    setInterval,
    clearInterval,
    requestAnimationFrame: cb => cb(),
    fetch: fetchFake,
    AbortController,
    document: {
      body: { dataset: {} },
      getElementById: $,
      createElement: tag => makeEl("", String(tag || "div").toUpperCase()),
      querySelectorAll: () => []
    },
    window: { scrollTo: () => {} },
    Mia: { talk() {}, avoidText() {}, tutor() {} },
    SUBJECTS: { mat: { nm: "Matemáticas" } },
    curSubj: "mat",
    deckLabel: "",
    curEx: { q: "¿Cuánto es 6 x 7?", a: "42", tipo: "mcq", tema: "Multiplicación", opts: ["36", "42", "48", "49"] },
    exAnswered: false,
    state: { name: "Maitê" },
    BACKEND_URL: "https://mock.local",
    _spSeq: 0,
    _spStop: null,
    _spResolve: null,
    _aud: null,
    _audioOK: true,
    _pendingGreet: null,
    speechTimer: 0,
    stripEmoji: s => String(s || "").trim(),
    matchExactFx: () => null,
    matchFxFallback: () => null,
    stopAudio: () => {},
    ttsURL: async () => "blob:tts/mock",
    prefetchTTS: () => {},
    initChat: () => {},
    warmCloudTTS: () => {},
    syncTutor: () => {},
    save: () => {},
    toast: () => {},
    fotoComprimida: async () => "data:image/jpeg;base64,AAA",
    __setOffline(v) { offline = !!v; }
  });

  vm.runInContext(
    speechAndTabCode + "\n" + chatAndMicCode + "\n" + homeworkCode,
    ctx,
    { filename: "index_homework_slice.js" }
  );

  // Espionar speak e speakChat mantendo comportamento real/seguro
  ctx.speak = async function(text) {
    speakCalls.push(text);
  };
  const origSpeakChat = ctx.speakChat;
  const speakChatCalls = [];
  ctx.speakChat = async function(reply) {
    speakChatCalls.push(reply);
    return origSpeakChat.call(this, reply);
  };

  return { ctx, $, chatCalls, speakCalls, speakChatCalls };
}

async function runTests() {
  // Teste 1: sendChat("") com pendingChatPhoto envia mode:"homework" + image, ativa modo deberes, limpa foto e chama speakChat
  {
    const h = createHarness();
    const { ctx, $, chatCalls, speakChatCalls } = h;
    ctx.pendingChatPhoto = "data:image/jpeg;base64,FOTO123";
    $("chatPhotoPrev").src = ctx.pendingChatPhoto;
    $("chatPhotoBar").style.display = "flex";

    await ctx.sendChat("");

    assert.strictEqual(chatCalls.length, 1, "Deve enviar 1 requisição /chat");
    assert.strictEqual(chatCalls[0].body.mode, "homework", "Payload deve incluir mode:'homework'");
    assert.strictEqual(chatCalls[0].body.image, "data:image/jpeg;base64,FOTO123", "Payload deve incluir image");
    assert.strictEqual(ctx.chatHomeworkMode, true, "chatHomeworkMode deve ficar ativo");
    assert.strictEqual($("homeworkModeBar").style.display, "flex", "#homeworkModeBar deve ficar visível");
    assert.strictEqual(ctx.pendingChatPhoto, "", "pendingChatPhoto deve ser limpo após envio");
    assert.strictEqual($("chatPhotoBar").style.display, "none", "#chatPhotoBar deve ser ocultado após envio");
    assert.strictEqual(speakChatCalls.length, 1, "speakChat deve ser chamado com a resposta");

    // Miniatura inserida na bolha da criança
    const kidMsg = $("chatLog").children[0];
    const thumb = kidMsg.children[0].children.find(c => c.tagName === "IMG");
    assert(thumb && thumb.src === "data:image/jpeg;base64,FOTO123", "Bolha deve conter miniatura <img> da foto");

    // Próxima mensagem mantém mode:"homework" até terminar deber
    await ctx.sendChat("¿Cómo sigo?");
    assert.strictEqual(chatCalls.length, 2);
    assert.strictEqual(chatCalls[1].body.mode, "homework", "Modo deberes contínuo deve enviar mode:'homework'");

    $("btnHomeworkDone").onclick();
    assert.strictEqual(ctx.chatHomeworkMode, false, "Botão Terminar deber deve desativar chatHomeworkMode");
    assert.strictEqual($("homeworkModeBar").style.display, "none", "#homeworkModeBar deve ocultar ao terminar");
  }

  // Teste 2: requestExerciseHint() avança 1 -> 2 -> 3, não envia curEx.a, escreve #exHintBox, fala, bloqueia no 4º e reseta
  {
    const h = createHarness();
    const { ctx, $, chatCalls, speakCalls } = h;

    await ctx.requestExerciseHint();
    assert.strictEqual(chatCalls.length, 1);
    assert.strictEqual(chatCalls[0].body.mode, "hint");
    assert.strictEqual(chatCalls[0].body.exercise.hintStep, 1);
    assert.strictEqual("a" in chatCalls[0].body.exercise, false, "NUNCA deve enviar curEx.a no payload de hint");
    assert.strictEqual(chatCalls[0].body.exercise.a, undefined, "curEx.a deve ser undefined no payload de hint");
    assert.strictEqual($("exHintBox").style.display, "block");
    assert.strictEqual($("exHintBox").textContent, "Pista 1: piensa paso a paso.");
    assert.strictEqual($("btnExHint").textContent, "💡 Otra pista (1/3)");
    assert.strictEqual(speakCalls.length, 1);

    await ctx.requestExerciseHint();
    assert.strictEqual(chatCalls[1].body.exercise.hintStep, 2);
    assert.strictEqual($("exHintBox").textContent, "Pista 2: piensa paso a paso.");
    assert.strictEqual($("btnExHint").textContent, "💡 Otra pista (2/3)");

    await ctx.requestExerciseHint();
    assert.strictEqual(chatCalls[2].body.exercise.hintStep, 3);
    assert.strictEqual($("exHintBox").textContent, "Pista 3: piensa paso a paso.");
    assert.strictEqual($("btnExHint").disabled, true);
    assert.strictEqual(speakCalls.length, 3);

    // 4º clique bloqueado
    await ctx.requestExerciseHint();
    assert.strictEqual(chatCalls.length, 3, "4º pedido de pista deve ser bloqueado");

    // Reset
    ctx.resetExerciseHint();
    assert.strictEqual(ctx.exHintStep, 0);
    assert.strictEqual($("exHintBox").textContent, "");
    assert.strictEqual($("exHintBox").style.display, "none");
    assert.strictEqual($("btnExHint").disabled, false);
    assert.strictEqual($("btnExHint").textContent, "💡 Me ayuda, Mía");
  }

  // Teste 3: fallback offline em requestExerciseHint() funciona sem lançar erro
  {
    const h = createHarness({ offline: true });
    const { ctx, $, speakCalls } = h;

    await ctx.requestExerciseHint();
    assert.strictEqual($("exHintBox").style.display, "block");
    assert($("exHintBox").textContent.length > 10, "Fallback offline deve exibir pista amigável");
    assert.strictEqual($("exHintBox").textContent.includes("42"), false, "Fallback offline não pode vazar resposta");
    assert.strictEqual(speakCalls.length, 1, "Fallback offline deve falar a pista");
  }

  console.log("ALL HOMEWORK FRONTEND TESTS PASSED (3/3)");
}

runTests().catch(err => {
  console.error(err);
  process.exit(1);
});
