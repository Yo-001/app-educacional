"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const html = fs.readFileSync(path.join(__dirname, "index.html"), "utf8");
const topics = JSON.parse(
  fs.readFileSync(path.join(__dirname, "content", "proximos-temas.json"), "utf8")
);

// 1. Validar content/proximos-temas.json
const vidThemesMatch = html.match(/const VID_THEMES\s*=\s*(\[[^\]]+\])/);
assert(vidThemesMatch, "VID_THEMES não encontrado em index.html");
const VID_THEMES = JSON.parse(vidThemesMatch[1]);

const expectedIds = ["soc-s3", "gal-u34", "cast-u34", "eng-u3", "mat-mult", "nat-vert"];
assert(Array.isArray(topics) && topics.length === 6, "proximos-temas.json deve ter 6 temas");
assert.deepStrictEqual(
  topics.map(t => t.id),
  expectedIds,
  "IDs esperados em proximos-temas.json: " + expectedIds.join(", ")
);

for (const t of topics) {
  assert(
    Array.isArray(t.conceitos) && t.conceitos.length >= 2 && t.conceitos.length <= 4,
    `${t.id}: conceitos deve ter entre 2 e 4 itens`
  );
  assert(t.lesson && t.lesson.lessonVer === 3, `${t.id}: lessonVer deve ser 3`);
  assert(
    Array.isArray(t.lesson.scenes) && t.lesson.scenes.length >= 5 && t.lesson.scenes.length <= 6,
    `${t.id}: scenes deve ter entre 5 e 6 cenas`
  );
  for (const sc of t.lesson.scenes) {
    assert(
      sc.visual && VID_THEMES.includes(sc.visual.theme),
      `${t.id}: theme inválido '${sc.visual && sc.visual.theme}'`
    );
    assert(
      typeof sc.narration === "string" && sc.narration.length <= 210,
      `${t.id}: narration deve ter <= 210 caracteres`
    );
    assert(
      !sc.narration.includes("..."),
      `${t.id}: narration não pode conter "..."`
    );
  }
  assert(
    Array.isArray(t.lesson.quiz) && t.lesson.quiz.length >= 3 && t.lesson.quiz.length <= 4,
    `${t.id}: quiz deve ter entre 3 e 4 perguntas`
  );
  for (const q of t.lesson.quiz) {
    assert(Array.isArray(q.opts) && q.opts.length >= 2, `${t.id}: opts inválidas`);
    assert.strictEqual(new Set(q.opts).size, q.opts.length, `${t.id}: opts repetidas em '${q.q}'`);
    assert(q.opts.includes(q.a), `${t.id}: resposta '${q.a}' ausente de opts em '${q.q}'`);
  }
}

const castTopic = topics.find(t => t.id === "cast-u34");
assert(
  !JSON.stringify(castTopic).includes("Verdadeiro"),
  "cast-u34 não pode conter 'Verdadeiro'"
);

// 2. Validar HTML em index.html
assert(html.includes('<symbol id="i-spark"'), "#i-spark ausente no sprite SVG de index.html");

const navMatch = html.match(/<nav id="nav"[\s\S]*?<\/nav>/);
assert(navMatch, "#nav não encontrado em index.html");
const navHtml = navMatch[0];
const posEx = navHtml.indexOf('data-tab="ex"');
const posNew = navHtml.indexOf('data-tab="new"');
const posRev = navHtml.indexOf('data-tab="rev"');
assert(posEx !== -1 && posNew !== -1 && posRev !== -1, "Botões ex/new/rev ausentes em #nav");
assert(posEx < posNew && posNew < posRev, '#nav deve ter data-tab="new" entre "ex" e "rev"');

const cardNewPos = html.indexOf('id="card-new"');
const revCommentPos = html.indexOf("<!-- REVISIÓN -->");
assert(cardNewPos !== -1 && revCommentPos !== -1, "#card-new ou <!-- REVISIÓN --> ausente");
assert(cardNewPos < revCommentPos, "#card-new deve ficar antes de <!-- REVISIÓN -->");
const cardNewTag = html.slice(cardNewPos - 30, cardNewPos + 120);
assert(/data-tab="new"/.test(cardNewTag), '#card-new deve ter data-tab="new"');
const listPos = html.indexOf('id="introTopicsList"');
assert(listPos > cardNewPos && listPos < revCommentPos, "#introTopicsList deve estar dentro de #card-new");

// 3. Executar em vm com trechos reais de index.html
const script = html.match(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/i)[1];

function sliceBetween(src, startMarker, endMarker) {
  const s = src.indexOf(startMarker);
  assert(s !== -1, `Marcador inicial não encontrado: ${startMarker}`);
  const e = src.indexOf(endMarker, s);
  assert(e !== -1, `Marcador final não encontrado: ${endMarker}`);
  return src.slice(s, e);
}

const introSnippet = sliceBetween(
  script,
  "/* ============== EXPLORAR PRÓXIMOS TEMAS",
  'fetch("content/proximos-temas.json'
);
const vidSnippet = sliceBetween(
  script,
  "const VID_THEMES=",
  "function closeVideoPlayer("
);
const prepAudioSnippet = sliceBetween(
  script,
  "function _prepAudio(",
  "function speak("
);
assert(
  /audio\.ontimeupdate\s*=\s*null/.test(prepAudioSnippet),
  "_prepAudio deve limpar audio.ontimeupdate"
);
assert(
  /audio\.playbackRate\s*=\s*1\b/.test(prepAudioSnippet),
  "_prepAudio deve resetar audio.playbackRate = 1"
);
const openIntroSnippet = sliceBetween(
  vidSnippet,
  "function openIntroVideo(",
  "\n}"
);
assert(
  /unlockAudio\s*\(\s*\)/.test(openIntroSnippet),
  "openIntroVideo deve chamar unlockAudio()"
);
assert(
  /stopAllSpeech\s*\(\s*\)/.test(openIntroSnippet),
  "openIntroVideo deve chamar stopAllSpeech()"
);

function makeClassList() {
  const set = new Set();
  return {
    add(...cls) { cls.forEach(c => set.add(c)); },
    remove(...cls) { cls.forEach(c => set.delete(c)); },
    toggle(c, force) {
      if (force === undefined) {
        if (set.has(c)) { set.delete(c); return false; }
        set.add(c); return true;
      }
      if (force) set.add(c); else set.delete(c);
      return !!force;
    },
    contains(c) { return set.has(c); }
  };
}

function makeEl(tag) {
  const el = {
    tagName: String(tag || "div").toUpperCase(),
    className: "",
    textContent: "",
    innerHTML: "",
    style: {},
    dataset: {},
    attrs: {},
    children: [],
    classList: makeClassList(),
    get firstChild() { return this.children[0] || null; },
    appendChild(c) { this.children.push(c); return c; },
    append(...cs) { cs.forEach(c => this.appendChild(c)); },
    replaceChildren(...cs) { this.children = []; cs.forEach(c => this.appendChild(c)); },
    setAttribute(k, v) { this.attrs[k] = String(v); },
    getAttribute(k) { return this.attrs[k] || null; },
    removeAttribute(k) { delete this.attrs[k]; },
    play() { return Promise.resolve(); },
    pause() {},
    load() {},
    querySelectorAll() { return []; },
    querySelector() { return null; },
    addEventListener() {},
    remove() {},
    cloneNode() { return makeEl(this.tagName); }
  };
  return el;
}

const els = {};
function getEl(id) {
  if (!els[id]) els[id] = makeEl("div");
  return els[id];
}

const modalEl = getEl("vidPlayerModal");
const modalCardEl = makeEl("div");
modalCardEl.className = "vid-player-card";
modalEl.querySelector = sel => (sel === ".vid-player-card" ? modalCardEl : null);
getEl("vidCast");
getEl("vidMiaVid");

const pendingSnap = {
  id: "vid_prev",
  createdAt: 1000,
  openedAt: null,
  watchedAt: null,
  rewarded: false,
  errors: [{ q: "2+2?", expected: "4", opts: ["3", "4"] }],
  lesson: null
};

const earnCalls = [];
let saveCalls = 0;
let fakeNow = 10000;
let unlockCalls = 0;
let stopSpeechCalls = 0;

const ctx = {
  Date: { now: () => fakeNow },
  document: {
    body: { classList: makeClassList(), dataset: {} },
    createElement: makeEl,
    createElementNS: (_ns, tag) => makeEl(tag),
    querySelectorAll: () => [],
    querySelector: () => null,
    getElementById: getEl
  },
  $: getEl,
  BACKEND_URL: "https://estudo-exames-gpk7iv2l7a-ew.a.run.app",
  matchMedia: () => ({ matches: true }),
  location: { protocol: "https:" },
  setTimeout: () => 0,
  clearTimeout: () => {},
  setInterval: () => 0,
  clearInterval: () => {},
  requestAnimationFrame: () => 0,
  confetti: () => {},
  getSfxCtx: () => null,
  unlockAudio: () => { unlockCalls++; },
  stopAllSpeech: () => { stopSpeechCalls++; },
  prefetchTTS: () => {},
  ttsURL: () => Promise.reject(new Error("offline")),
  renderVideoBanner: () => {},
  closeVideoPlayer: () => {},
  Mia: { avoidText: () => {} },
  save: () => { saveCalls++; },
  earn: (n, why, quiet) => {
    ctx.state.coins += n;
    ctx.state.totalEarned += n;
    earnCalls.push({ n, why, quiet });
  },
  state: {
    name: "Maitê",
    coins: 0,
    totalEarned: 0,
    introDone: {},
    pendingVideo: JSON.parse(JSON.stringify(pendingSnap))
  }
};

vm.runInNewContext(introSnippet + "\n" + vidSnippet, ctx);

// 3a. renderIntroLessons(topics) renderiza 6 cards
ctx.renderIntroLessons(topics);
const listBox = getEl("introTopicsList");
assert.strictEqual(listBox.children.length, 6, "renderIntroLessons deve renderizar 6 cards");
assert.strictEqual(listBox.children[0].dataset.id, "soc-s3", "Primeiro card deve ser soc-s3");

// 3b. openIntroVideo(topics[0]) abre modal com show-cc, cena 0 e _vidContext.kind === "intro"
ctx.openIntroVideo(topics[0]);
assert(unlockCalls >= 1, "openIntroVideo deve acionar unlockAudio()");
assert(stopSpeechCalls >= 1, "openIntroVideo deve acionar stopAllSpeech()");
assert(modalEl.classList.contains("open"), "vidPlayerModal deve estar aberto");
assert(modalCardEl.classList.contains("show-cc"), "vid-player-card deve iniciar com show-cc");
assert.strictEqual(vm.runInNewContext("_vidSceneIdx", ctx), 0, "Cena inicial deve ser 0");
assert.strictEqual(vm.runInNewContext("_vidContext.kind", ctx), "intro", '_vidContext.kind deve ser "intro"');
assert.deepStrictEqual(ctx.state.pendingVideo, pendingSnap, "openIntroVideo não pode alterar state.pendingVideo");

// 3c. finishVidMiniQuiz(3,3) grava introDone, dá +10 na 1ª vez, não dá na 2ª e preserva pendingVideo
ctx.finishVidMiniQuiz(3, 3);
assert(ctx.state.introDone["soc-s3"], 'state.introDone["soc-s3"] deve ser gravado');
assert.strictEqual(ctx.state.introDone["soc-s3"].score, 3);
assert.strictEqual(ctx.state.introDone["soc-s3"].total, 3);
assert.strictEqual(ctx.state.coins, 10, "1ª conclusão deve dar +10 moedas");
assert.strictEqual(earnCalls.length, 1, "earn deve ser chamado 1 vez na 1ª conclusão");
assert.deepStrictEqual(ctx.state.pendingVideo, pendingSnap, "finishVidMiniQuiz intro não pode alterar state.pendingVideo");

ctx.finishVidMiniQuiz(2, 3);
assert.strictEqual(ctx.state.introDone["soc-s3"].score, 2);
assert.strictEqual(ctx.state.coins, 10, "2ª conclusão NÃO deve dar moedas extras");
assert.strictEqual(earnCalls.length, 1, "earn NÃO deve ser chamado na 2ª conclusão");
assert.deepStrictEqual(ctx.state.pendingVideo, pendingSnap, "state.pendingVideo deve seguir preservado");
assert(saveCalls >= 2, "save() deve ter sido chamado");

// 3d. vidReadingMs deve ser maior no modo intro que no modo pending
vm.runInNewContext('_vidContext = { kind: "pending" };', ctx);
const msPending = ctx.vidReadingMs("texto de teste");
vm.runInNewContext('_vidContext = { kind: "intro" };', ctx);
const msIntro = ctx.vidReadingMs("texto de teste");
assert(msIntro > msPending, `vidReadingMs intro (${msIntro}) deve ser > pending (${msPending})`);

// 3e. Cadência intro em playVidScene(0): _prepAudio, ordem de prefetchTTS, 450ms pre-fala, >=450ms imediato e retry 800ms
(async () => {
  const timers = [];
  let nextTimerId = 1;
  ctx.setTimeout = (fn, ms) => {
    const id = nextTimerId++;
    timers.push({ id, fn, ms, cleared: false });
    return id;
  };
  ctx.clearTimeout = (id) => {
    const t = timers.find(x => x.id === id);
    if (t) t.cleared = true;
  };
  let newAudioCalls = 0;
  const prepAudioCalls = [];
  const makeMockAudio = (src) => ({
    src,
    playbackRate: 1,
    preservesPitch: false,
    mozPreservesPitch: false,
    webkitPreservesPitch: false,
    duration: 2,
    currentTime: 0,
    ended: false,
    playCalls: 0,
    play() { this.playCalls++; return Promise.resolve(); },
    pause() {}
  });
  ctx.Audio = function MockAudio(src) {
    newAudioCalls++;
    return makeMockAudio(src);
  };
  ctx._prepAudio = (src) => {
    const a = makeMockAudio(src);
    prepAudioCalls.push(a);
    return a;
  };
  const prefetchCalls = [];
  ctx.prefetchTTS = (txt) => { prefetchCalls.push(txt); };

  let resolveTts;
  ctx.ttsURL = () => new Promise(res => { resolveTts = res; });

  fakeNow = 10000;
  vm.runInNewContext('_vidContext = { kind: "intro", topicId: "soc-s3" }; _vidInQuiz = false; _vidPaused = false;', ctx);
  ctx.playVidScene(0);
  assert.strictEqual(prefetchCalls.length, 0, "prefetchTTS não pode rodar antes de ttsURL da cena atual resolver");

  resolveTts("blob:fake");
  await new Promise(resolve => setImmediate(resolve));

  assert.strictEqual(newAudioCalls, 0, "Com _prepAudio presente, não deve chamar new Audio");
  assert.strictEqual(prepAudioCalls.length, 1, "Deve reutilizar áudio via _prepAudio");
  assert.strictEqual(prefetchCalls.length, 1, "prefetchTTS deve rodar após resolver ttsURL da cena atual");
  const audio = prepAudioCalls[0];
  const preTimer = timers.filter(t => !t.cleared).pop();
  assert(preTimer && preTimer.ms === 450, `Deve agendar 450ms antes da fala (obtido: ${preTimer && preTimer.ms})`);
  assert.strictEqual(audio.playCalls, 0, "Audio.play() não deve rodar antes dos 450ms");

  preTimer.fn();
  assert.strictEqual(audio.playCalls, 1, "Audio.play() deve ser chamado após 450ms");
  assert.strictEqual(audio.playbackRate, 0.86, "playbackRate deve ser 0.86 no modo intro");
  assert.strictEqual(audio.preservesPitch, true, "preservesPitch deve ser true no modo intro");

  audio.onended();
  assert.strictEqual(vm.runInNewContext("_vidSceneIdx", ctx), 0, "_vidSceneIdx deve permanecer 0 antes da pausa de 2200ms");
  const pauseTimer = timers.filter(t => !t.cleared).pop();
  assert(pauseTimer && pauseTimer.ms === 2200, `Deve agendar 2200ms após onended (obtido: ${pauseTimer && pauseTimer.ms})`);

  pauseTimer.fn();
  assert.strictEqual(vm.runInNewContext("_vidSceneIdx", ctx), 1, "_vidSceneIdx deve avançar para 1 após os 2200ms");

  // 3f. Quando ttsURL demora >= 450ms, audio.play() dispara imediatamente sem timer de 450ms
  timers.length = 0;
  prepAudioCalls.length = 0;
  newAudioCalls = 0;
  prefetchCalls.length = 0;
  fakeNow = 20000;
  let resolveSlowTts;
  ctx.ttsURL = () => new Promise(res => { resolveSlowTts = res; });
  vm.runInNewContext('_vidContext = { kind: "intro", topicId: "soc-s3" }; _vidInQuiz = false; _vidPaused = false;', ctx);
  ctx.playVidScene(0);
  fakeNow += 600;
  resolveSlowTts("blob:slow");
  await new Promise(resolve => setImmediate(resolve));

  assert.strictEqual(prepAudioCalls.length, 1, "Deve preparar áudio após ttsURL lento");
  assert.strictEqual(prepAudioCalls[0].playCalls, 1, "audio.play() deve disparar imediatamente quando ttsURL demorou >= 450ms");
  assert(!timers.some(t => !t.cleared && t.ms === 450), "Não deve agendar outro timer de 450ms quando ttsURL >= 450ms");

  // 3g. Quando ttsURL falha na 1ª tentativa e resolve na 2ª após retry de 800ms, o áudio toca normalmente
  timers.length = 0;
  prepAudioCalls.length = 0;
  newAudioCalls = 0;
  prefetchCalls.length = 0;
  fakeNow = 30000;
  let ttsAttempt = 0;
  ctx.ttsURL = () => {
    ttsAttempt++;
    if (ttsAttempt === 1) return Promise.reject(new Error("cold start"));
    return Promise.resolve("blob:retry-ok");
  };
  vm.runInNewContext('_vidContext = { kind: "intro", topicId: "soc-s3" }; _vidInQuiz = false; _vidPaused = false;', ctx);
  ctx.playVidScene(0);
  await new Promise(resolve => setImmediate(resolve));

  assert.strictEqual(ttsAttempt, 1, "Deve tentar ttsURL 1 vez antes do retry");
  const retryTimer = timers.find(t => !t.cleared && t.ms === 800);
  assert(retryTimer, "Deve agendar retry de 800ms na falha da 1ª tentativa");
  retryTimer.fn();
  await new Promise(resolve => setImmediate(resolve));

  assert.strictEqual(ttsAttempt, 2, "Deve chamar ttsURL pela 2ª vez após 800ms");
  assert.strictEqual(prepAudioCalls.length, 1, "Deve preparar áudio na 2ª tentativa bem-sucedida");
  assert.strictEqual(prepAudioCalls[0].src, "blob:retry-ok");
  const retryPreTimer = timers.find(t => !t.cleared && t.ms === 450);
  assert(retryPreTimer, "Deve agendar pre-fala de 450ms se tempo decorrido < 450ms");
  retryPreTimer.fn();
  assert.strictEqual(prepAudioCalls[0].playCalls, 1, "Áudio deve tocar normalmente após retry de 800ms");

  console.log("OK");
})().catch(err => {
  console.error(err);
  process.exit(1);
});
