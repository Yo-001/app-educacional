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

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "app-edu-check-"));
try {
  scriptBlocks.forEach((code, idx) => {
    const tmpFile = path.join(tmpDir, `script_${idx}.js`);
    fs.writeFileSync(tmpFile, code, "utf8");
    execFileSync(process.execPath, ["--check", tmpFile], { stdio: "pipe" });
  });
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

// Extrair os trechos reais de produção de index.html
function sliceBetween(src, startMarker, endMarker, includeEnd = false) {
  const s = src.indexOf(startMarker);
  assert(s !== -1, `Marcador inicial não encontrado: ${startMarker}`);
  const e = src.indexOf(endMarker, s);
  assert(e !== -1, `Marcador final não encontrado: ${endMarker}`);
  return src.slice(s, includeEnd ? e + endMarker.length : e);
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

function createHarness() {
  let now = 1_000_000;
  let nextTimerId = 1;
  const timers = new Map();

  function setTimeoutFake(fn, ms = 0) {
    const id = nextTimerId++;
    timers.set(id, { id, fn, at: now + Math.max(0, ms | 0), interval: null });
    return id;
  }
  function clearTimeoutFake(id) {
    timers.delete(id);
  }
  function setIntervalFake(fn, ms = 0) {
    const id = nextTimerId++;
    const step = Math.max(1, ms | 0);
    timers.set(id, { id, fn, at: now + step, interval: step });
    return id;
  }
  function clearIntervalFake(id) {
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
      if (next.interval != null) {
        next.at = now + next.interval;
      } else {
        timers.delete(next.id);
      }
      next.fn();
      await flushMicrotasks();
    }
    now = target;
    await flushMicrotasks();
  }

  // DOM mínimo
  const elements = new Map();
  function makeEl(id = "") {
    const el = {
      id,
      style: {},
      dataset: {},
      textContent: "",
      value: "",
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
      onclick: null
    };
    return el;
  }
  const $ = id => {
    if (!elements.has(id)) elements.set(id, makeEl(id));
    return elements.get(id);
  };
  ["speech", "chatLog", "chatIn", "chatTyping", "btnChatSend", "chatName", "nameRow", "btnEditName", "btnMic", "chatHint"].forEach($);
  $("chatLog").scrollHeight = 100;

  // SpeechRecognition fake
  const srInstances = [];
  class FakeSpeechRecognition {
    constructor() {
      this.lang = "";
      this.interimResults = false;
      this.maxAlternatives = 1;
      this.continuous = false;
      this.started = false;
      this.aborted = false;
      this.stopped = false;
      this.onstart = null;
      this.onresult = null;
      this.onerror = null;
      this.onend = null;
      srInstances.push(this);
    }
    start() {
      this.started = true;
      if (this.onstart) this.onstart();
    }
    abort() {
      this.aborted = true;
      if (this.onend) this.onend();
    }
    stop() {
      this.stopped = true;
      if (this.onend) this.onend();
    }
    emitResult(transcript, isFinal = true) {
      if (!this.onresult) return;
      this.onresult({
        resultIndex: 0,
        results: [{ isFinal, 0: { transcript } }]
      });
    }
  }

  // Audio fake controlado pelo teste (simula gaps entre frases)
  const audioInstances = [];
  class FakeAudio {
    constructor(src) {
      this.src = src;
      this.duration = 0.5;
      this.paused = false;
      this.onloadedmetadata = null;
      this.onplaying = null;
      this.onended = null;
      this.onerror = null;
      audioInstances.push(this);
    }
    play() {
      this.paused = false;
      return Promise.resolve();
    }
    pause() {
      this.paused = true;
    }
    finish() {
      this.paused = true;
      if (this.onended) this.onended();
    }
  }

  // Fetch / TTS controláveis
  const chatCalls = [];
  let pendingChatResolvers = [];
  let ttsDelayMs = 0;

  function fetchFake(url, opts = {}) {
    if (String(url).endsWith("/chat")) {
      const body = JSON.parse(opts.body || "{}");
      const entry = { url, body, aborted: false };
      chatCalls.push(entry);
      if (opts.signal) {
        opts.signal.addEventListener("abort", () => { entry.aborted = true; });
      }
      return new Promise((resolve, reject) => {
        if (opts.signal) {
          opts.signal.addEventListener("abort", () => {
            const err = new Error("Aborted");
            err.name = "AbortError";
            reject(err);
          });
        }
        pendingChatResolvers.push(replyText => {
          resolve({
            ok: true,
            status: 200,
            json: async () => ({ text: replyText })
          });
        });
      });
    }
    return Promise.resolve({ ok: true, status: 200, blob: async () => ({}) });
  }

  function ttsURLFake(line) {
    if (ttsDelayMs > 0) {
      return new Promise(resolve => {
        setTimeoutFake(() => resolve("blob:tts/" + encodeURIComponent(line)), ttsDelayMs);
      });
    }
    return Promise.resolve("blob:tts/" + encodeURIComponent(line));
  }

  const FakeDate = class extends Date {
    static now() { return now; }
  };

  const ctx = vm.createContext({
    Date: FakeDate,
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
    encodeURIComponent,
    setTimeout: setTimeoutFake,
    clearTimeout: clearTimeoutFake,
    setInterval: setIntervalFake,
    clearInterval: clearIntervalFake,
    requestAnimationFrame: cb => cb(),
    Audio: FakeAudio,
    fetch: fetchFake,
    AbortController,
    document: {
      body: { dataset: {} },
      getElementById: $,
      createElement: () => makeEl(),
      querySelectorAll: () => []
    },
    window: {
      SpeechRecognition: FakeSpeechRecognition,
      scrollTo: () => {}
    },
    SpeechRecognition: FakeSpeechRecognition,
    Gato: null,
    Mia: { talk() {}, avoidText() {}, tutor() {} },
    SUBJECTS: {},
    curSubj: null,
    deckLabel: "",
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
    ttsURL: ttsURLFake,
    prefetchTTS: () => {},
    initChat: () => {},
    warmCloudTTS: () => {},
    syncTutor: () => {},
    save: () => {},
    __setTtsDelay(ms) { ttsDelayMs = ms; },
    __resolveNextChat(text) {
      const fn = pendingChatResolvers.shift();
      assert(fn, "Nenhuma chamada /chat pendente para resolver");
      fn(text);
    }
  });

  vm.runInContext(speechAndTabCode + "\n" + chatAndMicCode, ctx, { filename: "index_voice_slice.js" });

  return {
    ctx,
    $,
    srInstances,
    audioInstances,
    chatCalls,
    advance,
    flushMicrotasks,
    getNow: () => now
  };
}

async function runTests() {
  // Teste 2: sendChat + speakChat (2 frases com gap entre elas) aborta rec e mantém silêncio até fim + 1200ms
  {
    const h = createHarness();
    const { ctx, $, srInstances, audioInstances, chatCalls } = h;
    ctx.__setTtsDelay(150); // cria gap real entre speakChat(parts[0]) e speakChat(parts[1])

    $("btnMic").onclick(); // liga microfone
    assert.strictEqual(srInstances.length, 1, "Deve iniciar 1 SpeechRecognition ao ligar o micro");
    const rec1 = srInstances[0];
    assert.strictEqual(rec1.started, true);

    // Simula a criança falando e o reconhecimento finalizando
    rec1.emitResult("Hola Mía", true);
    await h.advance(900); // > GAP_FINAL (800ms) -> flush() -> abortRec() + sendChat()

    assert.strictEqual(rec1.aborted, true, "rec1 deve ser abortado imediatamente ao enviar para Mía");
    assert.strictEqual(srInstances.length, 1, "Nenhuma nova instância SR enquanto chatBusy=true");
    assert.strictEqual(chatCalls.length, 1, "Deve ter chamado /chat 1 vez");
    assert.strictEqual(chatCalls[0].body.text, "Hola Mía");

    // Resolve /chat com 2 frases
    ctx.__resolveNextChat("¡Qué bien! Vamos a jugar juntas.");
    await h.flushMicrotasks();

    // Durante TTS da 1ª frase (antes do Audio tocar e durante a reprodução)
    await h.advance(100);
    assert.strictEqual(srInstances.length, 1, "Não cria SR enquanto ttsURL da 1ª frase carrega");
    await h.advance(100); // ttsURL resolve aos 150ms -> Audio[0] criado
    assert.strictEqual(audioInstances.length, 1, "1ª frase começou a tocar");
    assert.strictEqual(srInstances.length, 1, "Não cria SR enquanto 1ª frase toca");

    // Termina 1ª frase -> entra no gap antes da 2ª frase (ttsDelayMs = 150ms)
    audioInstances[0].finish();
    await h.flushMicrotasks();
    await h.advance(100); // ainda dentro do gap entre frases (miaSpeaking > 0, speechPlaying === 0)
    assert.strictEqual(srInstances.length, 1, "Não cria SR no gap entre a 1ª e a 2ª frase");

    await h.advance(100); // ttsURL da 2ª frase resolve -> Audio[1] criado
    assert.strictEqual(audioInstances.length, 2, "2ª frase começou a tocar");
    audioInstances[1].finish();
    await h.flushMicrotasks();

    // Logo após terminar a 2ª frase: cauda de eco de 1200ms deve bloquear novo SR
    await h.advance(1000);
    assert.strictEqual(srInstances.length, 1, "Não cria SR durante a cauda de eco de 1200ms");

    // Passando os 1200ms (mais poll de 120ms), volta a ouvir
    await h.advance(350);
    assert.strictEqual(srInstances.length, 2, "Deve reiniciar SpeechRecognition após os 1200ms de cauda");
  }

  // Teste 3: onresult atrasado em instância rec já abortada é ignorado (recGen inválido) e não chama /chat
  {
    const h = createHarness();
    const { ctx, $, srInstances, chatCalls } = h;

    $("btnMic").onclick();
    const recOld = srInstances[0];
    const staleOnResult = recOld.onresult;

    // Dispara sendChat manualmente (ex.: botão enviar) para pausar/abortar o micro
    ctx.sendChat("Pregunta");
    await h.flushMicrotasks();
    assert.strictEqual(recOld.aborted, true, "recOld deve ter sido abortado");
    assert.strictEqual(recOld.onresult, null, "abortRec deve desconectar onresult");

    const prevCalls = chatCalls.length;
    ctx.__resolveNextChat("Respuesta corta.");
    await h.flushMicrotasks();
    h.audioInstances[0].finish();
    await h.advance(1400);

    assert.strictEqual(srInstances.length, 2, "Nova instância SR criada após acalmar");
    // Simula callback atrasado já enfileirado antes do abort (deve ser ignorado por recGen)
    staleOnResult({ resultIndex: 0, results: [{ isFinal: true, 0: { transcript: "Texto fantasma atrasado" } }] });
    await h.advance(1000);
    assert.strictEqual(chatCalls.length, prevCalls, "Callback atrasado em recOld não pode chamar /chat");
  }

  // Teste 4: filtro conservador de eco atrasado vs resposta curta da criança
  {
    const h = createHarness();
    const { ctx, $, srInstances, audioInstances, chatCalls } = h;

    $("btnMic").onclick();
    ctx.sendChat("Hola");
    await h.flushMicrotasks();
    ctx.__resolveNextChat("Me encanta jugar contigo en el jardín hoy.");
    await h.flushMicrotasks();
    audioInstances[0].finish();
    await h.advance(1400); // já passou 1200ms de cauda, mas ainda dentro dos 3000ms de eco atrasado

    const rec2 = srInstances[srInstances.length - 1];
    // Eco atrasado (>= 3 palavras, >= 65% de sobreposição)
    rec2.emitResult("jugar contigo en el jardín hoy", true);
    await h.advance(900);
    assert.strictEqual(chatCalls.length, 1, "Eco atrasado deve ser descartado sem chamar /chat");

    // Resposta curta da criança (< 3 palavras, ex. "Un gato" ou "Sí") passa normalmente!
    rec2.emitResult("Un gato", true);
    await h.advance(900);
    assert.strictEqual(chatCalls.length, 2, "Resposta curta 'Un gato' deve passar normalmente para /chat");
    assert.strictEqual(chatCalls[1].body.text, "Un gato");

    ctx.__resolveNextChat("¡Qué bonito!");
    await h.flushMicrotasks();
    audioInstances[1].finish();
    await h.advance(1400);

    const rec3 = srInstances[srInstances.length - 1];
    rec3.emitResult("Sí", true);
    await h.advance(900);
    assert.strictEqual(chatCalls.length, 3, "Resposta curta 'Sí' deve passar normalmente para /chat");
    assert.strictEqual(chatCalls[2].body.text, "Sí");
  }

  // Teste 5: trocar de aba (setTab("ex")) com microfone ativo desliga microfone sem disparar novo /chat
  {
    const h = createHarness();
    const { ctx, $, srInstances, chatCalls } = h;

    $("btnMic").onclick();
    const rec1 = srInstances[0];
    // Simula texto parcial/pendente antes da troca de aba
    rec1.emitResult("Hola estoy diciendo algo", false);
    await h.advance(100);

    ctx.setTab("ex");
    await h.advance(1000);

    assert.strictEqual(rec1.aborted, true, "Trocar para aba 'ex' deve abortar o SpeechRecognition ativo");
    assert.strictEqual($("btnMic").textContent, "🎤", "Botão do micro deve voltar para 🎤");
    assert.strictEqual(chatCalls.length, 0, "Trocar de aba não pode disparar novo /chat");
    assert.strictEqual(srInstances.length, 1, "Trocar de aba não pode reabrir SpeechRecognition");
  }

  console.log("ALL VOICE ECHO TESTS PASSED (5/5)");
}

runTests().catch(err => {
  console.error(err);
  process.exit(1);
});
