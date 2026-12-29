"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const INDEX_PATH = path.join(__dirname, "index.html");
const html = fs.readFileSync(INDEX_PATH, "utf8");

// 1. Extrair blocos <script> e validar sintaxe com new Function(...)
const scriptBlocks = [...html.matchAll(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(
  (m) => m[1]
);
assert(scriptBlocks.length >= 1, "Nenhum bloco <script> encontrado em index.html");
scriptBlocks.forEach((code, idx) => {
  new Function(code);
  assert(code.trim().length > 0, `Bloco <script> #${idx} vazio`);
});

const mainScript = scriptBlocks[0];

function extractFunctionSource(src, fnName) {
  const sig = `function ${fnName}(`;
  const start = src.indexOf(sig);
  assert(start !== -1, `Função não encontrada: ${fnName}`);
  const braceStart = src.indexOf("{", start);
  assert(braceStart !== -1, `Corpo da função não encontrado: ${fnName}`);
  let depth = 0;
  let quote = null;
  let escaped = false;
  for (let i = braceStart; i < src.length; i++) {
    const ch = src[i];
    if (escaped) {
      escaped = false;
      continue;
    }
    if (quote) {
      if (ch === "\\") escaped = true;
      else if (ch === quote) quote = null;
      continue;
    }
    if (ch === "'" || ch === '"' || ch === "`") {
      quote = ch;
      continue;
    }
    if (ch === "{") depth++;
    else if (ch === "}") {
      depth--;
      if (depth === 0) return src.slice(start, i + 1);
    }
  }
  throw new Error(`Chave não fechada em ${fnName}`);
}

// 2. Verificar ttsURL usa BACKEND_URL + "/tts?text=" (e não CLOUD_TTS_URL direto)
const ttsUrlSrc = extractFunctionSource(mainScript, "ttsURL");
assert(ttsUrlSrc.includes('"/tts?text="'), "ttsURL deve montar /tts?text=");
assert(ttsUrlSrc.includes("BACKEND_URL+q"), "ttsURL deve usar BACKEND_URL");
assert(!ttsUrlSrc.includes("CLOUD_TTS_URL"), "ttsURL não deve usar CLOUD_TTS_URL direto");
assert(!ttsUrlSrc.includes("TTS_BACKEND_URL"), "ttsURL não deve usar TTS_BACKEND_URL direto");

(async () => {
  const fetchedUrls = [];
  const ctx = {
    BACKEND_URL: "https://backend.example.com",
    CLOUD_TTS_URL: "https://tts.direct.example.com",
    LOCAL_BACKEND_URL: "http://127.0.0.1:8765",
    location: { protocol: "https:", hostname: "yo-001.github.io" },
    URL: {
      createObjectURL: () => "blob:mock-tts-url",
      revokeObjectURL: () => {},
    },
    AbortController: undefined,
    setTimeout,
    clearTimeout,
    fetch: async (url) => {
      fetchedUrls.push(url);
      return { ok: true, blob: async () => ({ size: 12 }) };
    },
    matchExactFx: () => null,
    cleanForTTS: (s) => String(s || "").trim(),
    encodeURIComponent,
    Promise,
    Error,
    Map,
  };
  vm.runInNewContext(
    `const _ttsCache=new Map(); const TTS_CACHE_MAX=80;\n${ttsUrlSrc}`,
    ctx
  );
  const u = await ctx.ttsURL("Hola mundo");
  assert.strictEqual(u, "blob:mock-tts-url");
  assert.strictEqual(fetchedUrls.length, 1);
  assert.strictEqual(
    fetchedUrls[0],
    "https://backend.example.com/tts?text=Hola%20mundo"
  );
  assert(!fetchedUrls[0].includes("tts.direct.example.com"));

  // 3. setTab("chat") não chama warmCloudTTS()
  const setTabSrc = extractFunctionSource(mainScript, "setTab");
  const initChatSrc = extractFunctionSource(mainScript, "initChat");
  assert(!setTabSrc.includes("warmCloudTTS"), "setTab não deve chamar warmCloudTTS()");
  assert(!initChatSrc.includes("warmCloudTTS"), "initChat não deve chamar warmCloudTTS()");

  // 4. maybeShowPendingVideoNotice chama prefetchPendingLesson(false)
  const noticeSrc = extractFunctionSource(mainScript, "maybeShowPendingVideoNotice");
  assert(
    noticeSrc.includes("prefetchPendingLesson(false)"),
    "maybeShowPendingVideoNotice deve chamar prefetchPendingLesson(false)"
  );

  // 5. paintExercise, paintDis e paintEscri não chamam prefetchTTS("La respuesta correcta es: ...")
  for (const fnName of ["paintExercise", "paintDis", "paintEscri"]) {
    const fnSrc = extractFunctionSource(mainScript, fnName);
    assert(
      !fnSrc.includes("prefetchTTS"),
      `${fnName} não deve chamar prefetchTTS`
    );
    assert(
      !/prefetchTTS\s*\(\s*["']La respuesta correcta es:/i.test(fnSrc),
      `${fnName} não deve chamar prefetchTTS("La respuesta correcta es: ...")`
    );
  }

  // 6. SPEC_MS >= 600
  const specMatch = mainScript.match(/\bconst\s+SPEC_MS\s*=\s*(\d+)\s*;/);
  assert(specMatch, "Constante SPEC_MS não encontrada em index.html");
  const specMs = Number(specMatch[1]);
  assert(Number.isFinite(specMs) && specMs >= 600, `SPEC_MS deve ser >= 600, encontrado ${specMs}`);

  // 7. prefetchDeckAudio, startDeck e nextInDeck
  const prefetchDeckSrc = extractFunctionSource(mainScript, "prefetchDeckAudio");
  const startDeckSrc = extractFunctionSource(mainScript, "startDeck");
  const nextInDeckSrc = extractFunctionSource(mainScript, "nextInDeck");
  assert(startDeckSrc.includes("prefetchDeckAudio(deckQ)"), "startDeck deve chamar prefetchDeckAudio(deckQ)");
  assert(!startDeckSrc.includes("warmCloudTTS"), "startDeck não deve chamar warmCloudTTS()");

  const scheduledTimers = [];
  const deckFetched = [];
  let activeTts = 0;
  let maxConcurrentTts = 0;
  const pendingResolvers = [];

  const deckCtx = {
    Array,
    String,
    Math,
    Promise,
    setTimeout: (fn, ms) => {
      scheduledTimers.push({ fn, ms });
      return scheduledTimers.length;
    },
    ttsURL: (txt) => {
      activeTts++;
      maxConcurrentTts = Math.max(maxConcurrentTts, activeTts);
      deckFetched.push(txt);
      return new Promise((resolve) => {
        pendingResolvers.push(() => {
          activeTts--;
          resolve("blob:" + txt);
        });
      });
    },
    withDif: (e) => e,
    interleaveDis: (l) => l,
    setTab: () => {},
    $: () => ({ style: {}, scrollIntoView: () => {}, textContent: "" }),
    document: { getElementById: () => ({ style: {} }) },
    paintExercise: () => {},
    showNext: () => {},
    exDeckHead: () => "",
    earn: () => {},
    speakFX: () => {},
    confetti: () => {},
    renderSubjects: () => {},
    syncTutor: () => {},
    curSubj: null,
    deckQ: [],
    deckN: 0,
    deckLabel: "",
    deckBonus: 0,
    deckTimer: 0,
  };
  vm.runInNewContext(
    `let _deckPrefetchTok=0;\n${prefetchDeckSrc}\n${startDeckSrc}\n${nextInDeckSrc}`,
    deckCtx
  );

  const longAviso = "a".repeat(200);
  const sampleDeck = [
    { q: "idx-0-skip" },
    { tipo: "papel", ditado: true, adultoAviso: "Aviso curto", q: "Q ignorada" },
    { tipo: "papel", ditado: true, q: "Ditado sem aviso" },
    { tipo: "papel", ditado: false, adultoAviso: "Aviso nao usado", q: "Papel normal" },
    { tipo: "papel", ditado: true, adultoAviso: longAviso, q: "Curta" },
    ...Array.from({ length: 15 }, (_, k) => ({ q: `ex-${k + 5}` })), // indices 5..19
  ];

  deckCtx.startDeck(sampleDeck, "Teste", 10, 0, true);
  assert.strictEqual(scheduledTimers.length, 1, "startDeck deve agendar prefetchDeckAudio");
  assert.strictEqual(scheduledTimers[0].ms, 150, "prefetchDeckAudio deve usar delay de 150ms");

  // Dispara o timer do prefetch e drena sequencialmente
  const loopPromise = scheduledTimers[0].fn();
  const expectedPrefetch = [
    "Aviso curto",
    "Ditado sem aviso",
    "Papel normal",
    "ex-5", "ex-6", "ex-7", "ex-8", "ex-9", "ex-10", "ex-11", "ex-12", "ex-13", "ex-14",
  ];
  for (let step = 0; step < expectedPrefetch.length; step++) {
    for (let t = 0; t < 4 && pendingResolvers.length < step + 1; t++) await Promise.resolve();
    assert.strictEqual(
      pendingResolvers.length,
      step + 1,
      `prefetchDeckAudio deve disparar sequencialmente (passo ${step})`
    );
    assert.strictEqual(maxConcurrentTts, 1, "prefetchDeckAudio não deve disparar ttsURL em paralelo");
    pendingResolvers[step]();
  }
  await loopPromise;
  assert.deepStrictEqual(deckFetched, expectedPrefetch, "Índices 1..14 e regras de papel devem bater");

  // Cancelamento por _deckPrefetchTok (via novo prefetchDeckAudio e via nextInDeck no fim do deck)
  deckFetched.length = 0;
  pendingResolvers.length = 0;
  scheduledTimers.length = 0;
  deckCtx.prefetchDeckAudio([{ q: "x0" }, { q: "x1" }, { q: "x2" }, { q: "x3" }]);
  const cancelLoop1 = scheduledTimers[0].fn();
  await Promise.resolve();
  assert.strictEqual(deckFetched.length, 1);
  deckCtx.deckQ = [];
  deckCtx.nextInDeck(); // fim do deck deve incrementar _deckPrefetchTok
  pendingResolvers.shift()();
  await Promise.resolve();
  await cancelLoop1;
  assert.deepStrictEqual(deckFetched, ["x1"], "nextInDeck ao terminar deck deve cancelar prefetch restante");

  // 8. _prepAudio, speak, fallbackSpeak e stopAudio com e sem _sharedAud
  const prepAudioSrc = extractFunctionSource(mainScript, "_prepAudio");
  const speakSrc = extractFunctionSource(mainScript, "speak");
  const fallbackSpeakSrc = extractFunctionSource(mainScript, "fallbackSpeak");
  const stopAudioSrc = extractFunctionSource(mainScript, "stopAudio");

  let audioCtorCalls = [];
  class MockAudio {
    constructor(src) {
      this.src = src || "";
      this.volume = 1;
      this.paused = false;
      this.duration = 2;
      this.onplaying = null;
      this.onended = null;
      this.onerror = null;
      this.onloadedmetadata = null;
      this.pauseCalls = 0;
      this.playCalls = 0;
      audioCtorCalls.push(this);
    }
    pause() { this.paused = true; this.pauseCalls++; }
    play() { this.paused = false; this.playCalls++; return Promise.resolve(); }
  }

  const audioCtx = {
    Audio: MockAudio,
    Promise,
    Date,
    Math,
    Number,
    String,
    setTimeout: () => 1,
    clearTimeout: () => {},
    requestAnimationFrame: () => {},
    $: () => ({ textContent: "", style: {} }),
    stripEmoji: (s) => String(s || ""),
    ttsURL: async () => "blob:tts",
    matchExactFx: () => null,
    matchFxFallback: () => "fx/fallback.mp3",
    Mia: { talk: () => {}, avoidText: () => {} },
    Gato: null,
    window: {},
    onMiaBusy: null,
  };
  vm.runInNewContext(
    `var _aud=null, _sharedAud=null, _spSeq=0, _spResolve=null, _spStop=null, _audioOK=true, _pendingGreet=null, speechTimer=null, speechPlaying=0, catQuietUntil=0, lastMiaSpeechEnd=0;\n` +
      `${stopAudioSrc}\n${prepAudioSrc}\n${speakSrc}\n${fallbackSpeakSrc}`,
    audioCtx
  );

  // (b.1) Com _sharedAud ativo: _prepAudio limpa handlers antigos, pausa, força volume=1 e troca src
  const sharedInst = new MockAudio("blob:silence");
  const oldHandler = () => {};
  sharedInst.onplaying = oldHandler;
  sharedInst.onended = oldHandler;
  sharedInst.onerror = oldHandler;
  sharedInst.onloadedmetadata = oldHandler;
  sharedInst.volume = 0;
  audioCtorCalls = [];
  audioCtx._sharedAud = sharedInst;

  const prepped = audioCtx._prepAudio("https://example.com/a.mp3");
  assert.strictEqual(prepped, sharedInst);
  assert.strictEqual(audioCtorCalls.length, 0);
  assert.strictEqual(sharedInst.onplaying, null);
  assert.strictEqual(sharedInst.onended, null);
  assert.strictEqual(sharedInst.onerror, null);
  assert.strictEqual(sharedInst.onloadedmetadata, null);
  assert.strictEqual(sharedInst.pauseCalls, 1);
  assert.strictEqual(sharedInst.volume, 1);
  assert.strictEqual(sharedInst.src, "https://example.com/a.mp3");

  // speak() reutiliza _sharedAud e stopAudio() não zera _sharedAud
  sharedInst.volume = 0;
  audioCtx.speak("Hola", "https://example.com/b.mp3");
  await Promise.resolve();
  assert.strictEqual(audioCtorCalls.length, 0, "speak() não deve instanciar new Audio quando _sharedAud existe");
  assert.strictEqual(sharedInst.src, "https://example.com/b.mp3");
  assert.strictEqual(sharedInst.volume, 1);
  assert.strictEqual(sharedInst.playCalls, 1);
  audioCtx.stopAudio();
  assert.strictEqual(audioCtx._aud, null);
  assert.strictEqual(audioCtx._sharedAud, sharedInst, "stopAudio() não deve alterar _sharedAud");

  // fallbackSpeak() reutiliza _sharedAud
  sharedInst.volume = 0;
  const seqNow = audioCtx._spSeq;
  audioCtx.fallbackSpeak("Hola", () => {}, seqNow, false);
  assert.strictEqual(audioCtorCalls.length, 0, "fallbackSpeak() não deve instanciar new Audio quando _sharedAud existe");
  assert.strictEqual(sharedInst.src, "fx/fallback.mp3");
  assert.strictEqual(sharedInst.volume, 1);
  assert.strictEqual(sharedInst.playCalls, 2);

  // (b.2) Sem _sharedAud (_sharedAud = null): fallback para new Audio(audioSrc)
  audioCtx._sharedAud = null;
  audioCtorCalls = [];
  audioCtx.speak("Hola", "https://example.com/c.mp3");
  await Promise.resolve();
  assert.strictEqual(audioCtorCalls.length, 1, "speak() deve usar new Audio quando _sharedAud é null");
  assert.strictEqual(audioCtorCalls[0].src, "https://example.com/c.mp3");

  audioCtx.fallbackSpeak("Hola", () => {}, audioCtx._spSeq, false);
  assert.strictEqual(audioCtorCalls.length, 2, "fallbackSpeak() deve usar new Audio quando _sharedAud é null");
  assert.strictEqual(audioCtorCalls[1].src, "fx/fallback.mp3");

  console.log("test_tts_front.js: all checks passed (SPEC_MS=" + specMs + ")");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
