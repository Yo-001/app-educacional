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

// Validar regras CSS de PRC-02 em index.html
assert(/#mia\.in\.mia-recede\s*\{[^}]*opacity\s*:\s*\.38/i.test(html), "CSS deve definir #mia.in.mia-recede");
assert(
  /@media\s*\(prefers-reduced-motion\s*:\s*reduce\)\s*\{[\s\S]*?#mia\.cheer\s+\.mia-f[\s\S]*?animation\s*:\s*none[\s\S]*?#mia\s+video[\s\S]*?display\s*:\s*none!important/i.test(html),
  "CSS prefers-reduced-motion deve desativar bounce/cheer e vídeo de #mia"
);

// Validar clips VP9 alpha da Mía (VID-02) e definições em index.html
for (const clip of ["mia-point.webm", "mia-think.webm", "mia-cheer.webm"]) {
  const clipPath = path.join(__dirname, "assets", "mia", clip);
  assert(fs.existsSync(clipPath), `Clip ausente: assets/mia/${clip}`);
  assert(fs.statSync(clipPath).size > 5000, `Clip muito pequeno: assets/mia/${clip}`);
}
assert(html.includes("VID_MIA_CLIPS"), "index.html deve definir VID_MIA_CLIPS");
assert(html.includes("function setVidMiaPose("), "index.html deve definir setVidMiaPose");

const miaCode = sliceBetween(
  mainScript,
  "const Mia=(()=>{",
  "/* devuelve Promise que resuelve cuando el audio termina"
);
const paintCode = sliceBetween(
  mainScript,
  "let curSubj=null, curEx=null, exId=0, exAnswered=false, exToken=0;",
  "function paintOrdenar("
);

function makeClassList(el) {
  const set = new Set();
  return {
    add(...cls) { cls.forEach(c => set.add(c)); },
    remove(...cls) { cls.forEach(c => set.delete(c)); },
    contains(c) { return set.has(c); },
    toggle(c, force) {
      if (force === undefined) {
        if (set.has(c)) { set.delete(c); return false; }
        set.add(c); return true;
      }
      if (force) { set.add(c); return true; }
      set.delete(c); return false;
    },
    toArray() { return [...set]; }
  };
}

function createHarness(opts = {}) {
  let now = 1_700_000_000_000;
  let nextTimerId = 1;
  const timers = new Map();
  const winListeners = new Map();
  const docListeners = new Map();
  const spoken = [];
  const tabsOpened = [];
  let chatFocused = 0;

  function makeEl(id = "", tag = "div") {
    const el = {
      id,
      tagName: tag.toUpperCase(),
      className: "",
      style: { setProperty(k, v) { this[k] = v; } },
      dataset: {},
      attributes: {},
      children: [],
      listeners: {},
      offsetWidth: 96,
      offsetHeight: 154,
      offsetParent: {},
      readyState: 2,
      paused: true,
      currentTime: 0,
      removed: false,
      play() { this.paused = false; return Promise.resolve(); },
      pause() { this.paused = true; },
      remove() { this.removed = true; },
      setAttribute(k, v) { this.attributes[k] = String(v); },
      getAttribute(k) { return this.attributes[k]; },
      addEventListener(ev, fn) {
        (this.listeners[ev] = this.listeners[ev] || []).push(fn);
      },
      dispatch(ev) {
        (this.listeners[ev] || []).forEach(fn => fn());
      },
      querySelector(sel) {
        if (sel === ".mia-f") return miaBox;
        return null;
      },
      getBoundingClientRect() {
        return { left: 0, right: 360, top: 0, bottom: 80, width: 360, height: 80 };
      },
      appendChild(child) { this.children.push(child); return child; },
      set innerHTML(v) { if (v === "") this.children = []; },
      get innerHTML() { return ""; }
    };
    el.classList = makeClassList(el);
    return el;
  }

  const miaBox = makeEl("miaBox");
  const miaEl = makeEl("mia");
  const miaVid = makeEl("miaVid", "video");
  const miaTap = makeEl("miaTap", "button");
  const chatIn = makeEl("chatIn", "input");
  chatIn.focus = () => { chatFocused++; };

  const elements = new Map([
    ["mia", miaEl],
    ["miaVid", miaVid],
    ["miaTap", miaTap],
    ["chatIn", chatIn]
  ]);
  const getEl = id => {
    if (!elements.has(id)) elements.set(id, makeEl(id));
    return elements.get(id);
  };

  const body = {
    dataset: { tab: opts.initialTab || "ex" },
    classList: makeClassList({})
  };

  const stillObj = {
    matches: !!opts.reducedMotion,
    listeners: [],
    addEventListener(ev, fn) { if (ev === "change") this.listeners.push(fn); }
  };

  const win = {
    scrollY: 0,
    pageYOffset: 0,
    innerWidth: 390,
    innerHeight: 844,
    location: { protocol: "https:" },
    document: null,
    matchMedia: q => (q.includes("prefers-reduced-motion") ? stillObj : { matches: false }),
    addEventListener(ev, fn) {
      (winListeners.get(ev) || winListeners.set(ev, []).get(ev)).push(fn);
    },
    dispatchWindow(ev) {
      (winListeners.get(ev) || []).forEach(fn => fn());
    }
  };

  const doc = {
    hidden: false,
    body,
    documentElement: { scrollTop: 0, scrollHeight: 2000 },
    getElementById: getEl,
    createElement: tag => {
      if (tag === "canvas") {
        return {
          width: 16,
          height: 16,
          getContext: () => ({
            drawImage() {},
            getImageData: () => ({ data: [0, 0, 0, 0] })
          })
        };
      }
      return makeEl("", tag);
    },
    querySelector: () => null,
    querySelectorAll: () => [],
    addEventListener(ev, fn) {
      (docListeners.get(ev) || docListeners.set(ev, []).get(ev)).push(fn);
    }
  };
  win.document = doc;

  function setTimeoutFake(fn, ms = 0) {
    const id = nextTimerId++;
    timers.set(id, { id, fn, at: now + Math.max(0, ms | 0) });
    return id;
  }
  function clearTimeoutFake(id) { timers.delete(id); }
  function advance(ms) {
    const target = now + ms;
    while (true) {
      let next = null;
      for (const t of timers.values()) {
        if (t.at <= target && (!next || t.at < next.at)) next = t;
      }
      if (!next) break;
      now = Math.max(now, next.at);
      timers.delete(next.id);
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
    Promise,
    window: win,
    document: doc,
    location: win.location,
    innerWidth: win.innerWidth,
    innerHeight: win.innerHeight,
    scrollY: 0,
    matchMedia: win.matchMedia,
    getComputedStyle: () => ({ position: "static" }),
    addEventListener: win.addEventListener.bind(win),
    requestAnimationFrame: fn => fn(),
    setTimeout: setTimeoutFake,
    clearTimeout: clearTimeoutFake,
    setInterval: setTimeoutFake,
    clearInterval: clearTimeoutFake,
    $: getEl,
    state: { name: opts.name !== undefined ? opts.name : "Maitê", curDif: 1 },
    withDif: ex => ex,
    resetExerciseHint() {},
    pick: arr => arr[0],
    speak(line) {
      spoken.push(line);
      return Promise.resolve();
    },
    setTab(id) {
      tabsOpened.push(id);
      body.dataset.tab = id;
    },
    registerResult: () => Promise.resolve()
  });

  // Sincronizar scrollY do contexto global com win.scrollY
  Object.defineProperty(ctx, "scrollY", {
    get: () => win.scrollY,
    set: v => { win.scrollY = v; }
  });

  vm.runInContext([miaCode, paintCode].join("\n"), ctx);

  return {
    ctx,
    Mia: vm.runInContext("Mia", ctx),
    paintExercise: ctx.paintExercise,
    win,
    body,
    miaEl,
    miaVid,
    miaTap,
    chatIn,
    stillObj,
    spoken,
    tabsOpened,
    getChatFocused: () => chatFocused,
    advance,
    timers
  };
}

// 1. Máquina de estados: setState, getState, classes e data-state
{
  const h = createHarness();
  h.Mia.init();
  assert.strictEqual(h.Mia.getState(), "idle");
  assert(h.miaEl.classList.contains("mia-st-idle"));
  assert.strictEqual(h.miaEl.getAttribute("data-state"), "idle");

  for (const st of ["talking", "cheer", "wait", "idle"]) {
    h.Mia.setState(st);
    assert.strictEqual(h.Mia.getState(), st);
    assert.strictEqual(h.miaEl.getAttribute("data-state"), st);
    assert(h.miaEl.classList.contains("mia-st-" + st), `Deve aplicar mia-st-${st}`);
    for (const other of ["idle", "talking", "cheer", "wait"]) {
      if (other !== st) {
        assert(!h.miaEl.classList.contains("mia-st-" + other), `Não pode manter mia-st-${other}`);
      }
    }
  }
  h.Mia.setState("invalido");
  assert.strictEqual(h.Mia.getState(), "idle", "Estado inválido deve ser ignorado");
}

// 2. Transições: talk(true/false), tutor(true/false), cheer(ok), paintExercise
{
  const h = createHarness();
  h.Mia.init();

  h.Mia.talk(true);
  assert.strictEqual(h.Mia.getState(), "talking");
  h.Mia.talk(false);
  h.advance(250);
  assert.strictEqual(h.Mia.getState(), "idle", "talk(false) fora de tutorMode volta a idle");

  h.Mia.tutor(true);
  assert.strictEqual(h.Mia.getState(), "wait", "tutor(true) coloca em wait");
  h.Mia.talk(true);
  assert.strictEqual(h.Mia.getState(), "talking");
  h.Mia.talk(false);
  h.advance(250);
  assert.strictEqual(h.Mia.getState(), "wait", "talk(false) em tutorMode volta a wait");

  h.Mia.cheer(false);
  assert.strictEqual(h.Mia.getState(), "wait", "cheer(false) não altera estado");
  h.Mia.cheer(true);
  assert.strictEqual(h.Mia.getState(), "cheer");
  assert(h.miaEl.classList.contains("cheer"));
  h.advance(950);
  assert.strictEqual(h.Mia.getState(), "wait", "cheer(true) retorna após 950ms");
  assert(!h.miaEl.classList.contains("cheer"));

  h.Mia.tutor(false);
  assert.strictEqual(h.Mia.getState(), "idle");
  h.paintExercise({ q: "1+1?", a: "2", opts: ["1", "2"], dif: 1 }, () => {});
  assert.strictEqual(h.Mia.getState(), "wait", "paintExercise deve colocar Mia em wait");
}

// 3. Recuo suave no scroll (.mia-recede) e restauração ao topo ou ao falar
{
  const h = createHarness();
  h.Mia.init();
  assert(!h.miaEl.classList.contains("mia-recede"));

  h.win.scrollY = 120;
  h.win.dispatchWindow("scroll");
  assert(h.miaEl.classList.contains("mia-recede"), "scrollY > 80 deve aplicar .mia-recede");

  h.Mia.talk(true);
  assert(!h.miaEl.classList.contains("mia-recede"), "Falar deve restaurar .mia-recede");

  h.Mia.talk(false);
  h.advance(250);
  assert(h.miaEl.classList.contains("mia-recede"), "Ao terminar de falar com scrollY > 80, recua novamente");

  h.win.scrollY = 40;
  h.win.dispatchWindow("scroll");
  assert(!h.miaEl.classList.contains("mia-recede"), "Voltar ao topo (<= 80) remove .mia-recede");
}

// 4. prefers-reduced-motion: reduce desativa roam, animações de cheer/bounce e vídeo
{
  const h = createHarness({ reducedMotion: true });
  h.Mia.init();
  const initialTransform = h.miaEl.style.transform;
  assert(h.miaVid.removed, "Com prefers-reduced-motion: reduce, vídeo deve ser removido");

  h.advance(10000);
  assert.strictEqual(h.miaEl.style.transform, initialTransform, "roam não deve mover #mia em reduced-motion");

  h.Mia.cheer(true);
  assert(!h.miaEl.classList.contains("cheer"), "Animação .cheer deve ficar desativada em reduced-motion");

  h.Mia.talk(true);
  assert(!h.miaEl.classList.contains("talk"), "Vídeo/classe .talk não deve animar em reduced-motion");
}

// 5. #miaTap: abre aba Chat, foca input e fala saudação contextual (com state.name e reduced-motion)
{
  const h = createHarness({ initialTab: "ex", name: "Sofía" });
  h.Mia.init();

  // Primeiro toque fora do Chat: abre aba chat, foca input e saúda com state.name
  h.miaTap.dispatch("click");
  assert.deepStrictEqual(h.tabsOpened, ["chat"], "#miaTap deve abrir aba chat");
  assert.strictEqual(h.body.dataset.tab, "chat");
  assert.strictEqual(h.getChatFocused(), 1, "#miaTap deve focar #chatIn");
  assert.strictEqual(h.spoken.length, 1);
  assert(h.spoken[0].includes("Sofía"), "Saudação deve incluir state.name");
  assert(h.miaEl.classList.contains("cheer"), "Fora de reduced-motion pode animar cheer no tap");

  // Segundo toque já na aba Chat: não troca de aba, apenas foca #chatIn e fala saudação curta
  h.miaTap.dispatch("click");
  assert.deepStrictEqual(h.tabsOpened, ["chat"], "Já no chat não deve chamar setTab novamente");
  assert.strictEqual(h.getChatFocused(), 2, "#miaTap deve focar #chatIn novamente");
  assert.strictEqual(h.spoken.length, 2);
  assert(h.spoken[1].includes("Sofía"), "Saudação no chat também usa state.name");

  // Com prefers-reduced-motion: reduce, ainda abre Chat, foca e fala sem animar .cheer
  const hr = createHarness({ initialTab: "shop", name: "Maitê", reducedMotion: true });
  hr.Mia.init();
  hr.miaTap.dispatch("click");
  assert.deepStrictEqual(hr.tabsOpened, ["chat"]);
  assert.strictEqual(hr.getChatFocused(), 1);
  assert.strictEqual(hr.spoken.length, 1);
  assert(hr.spoken[0].includes("Maitê"));
  assert(!hr.miaEl.classList.contains("cheer"), "Tap com reduced-motion não deve animar .cheer");
}

// 6. Integração real: setTab + syncTutor + paintExercise + speak -> Mia.talk(true/false) -> talking/wait/idle
async function runIntegrationTest() {
  const speakCode = sliceBetween(
    mainScript,
    "/* devuelve Promise que resuelve cuando el audio termina",
    "/* ============== UI ============== */"
  );
  const tabCode = sliceBetween(
    mainScript,
    "const GAME_CARDS=",
    "function renderWallet(){"
  );

  let now = 1_700_000_000_000;
  let nextTimerId = 1;
  const timers = new Map();
  const winListeners = new Map();
  const audios = [];

  function makeNode(id = "", tag = "div") {
    const el = {
      id,
      tagName: tag.toUpperCase(),
      className: "",
      style: { setProperty(k, v) { this[k] = v; } },
      dataset: {},
      attributes: {},
      children: [],
      listeners: {},
      textContent: "",
      value: "",
      offsetWidth: 96,
      offsetHeight: 154,
      offsetParent: {},
      readyState: 2,
      paused: true,
      currentTime: 0,
      play() { this.paused = false; return Promise.resolve(); },
      pause() { this.paused = true; },
      remove() {},
      focus() {},
      setAttribute(k, v) { this.attributes[k] = String(v); },
      getAttribute(k) { return this.attributes[k]; },
      addEventListener(ev, fn) { (this.listeners[ev] = this.listeners[ev] || []).push(fn); },
      querySelector(sel) { return sel === ".mia-f" ? miaBox : null; },
      getBoundingClientRect() { return { left: 0, right: 360, top: 0, bottom: 80, width: 360, height: 80 }; },
      appendChild(c) { this.children.push(c); return c; },
      set innerHTML(v) { if (v === "") this.children = []; },
      get innerHTML() { return ""; }
    };
    el.classList = makeClassList(el);
    return el;
  }

  const miaBox = makeNode("miaBox");
  const miaEl = makeNode("mia");
  const miaVid = makeNode("miaVid", "video");
  const exEl = makeNode("exercise");
  exEl.style.display = "none";
  const elems = new Map([["mia", miaEl], ["miaVid", miaVid], ["exercise", exEl]]);
  const getEl = id => (elems.has(id) ? elems.get(id) : elems.set(id, makeNode(id)).get(id));

  const body = { dataset: { tab: "shop" }, classList: makeClassList({}) };
  const doc = {
    hidden: false,
    body,
    documentElement: { scrollTop: 0, scrollHeight: 1000 },
    getElementById: getEl,
    createElement: tag => {
      if (tag === "canvas") {
        return { width: 16, height: 16, getContext: () => ({ drawImage() {}, getImageData: () => ({ data: [0, 0, 0, 0] }) }) };
      }
      return makeNode("", tag);
    },
    querySelector: () => null,
    querySelectorAll: () => [],
    addEventListener() {}
  };

  function setTimeoutFake(fn, ms = 0) {
    const id = nextTimerId++;
    timers.set(id, { id, fn, at: now + Math.max(0, ms | 0) });
    return id;
  }
  function clearTimeoutFake(id) { timers.delete(id); }
  function advance(ms) {
    const target = now + ms;
    while (true) {
      let next = null;
      for (const t of timers.values()) {
        if (t.at <= target && (!next || t.at < next.at)) next = t;
      }
      if (!next) break;
      now = Math.max(now, next.at);
      timers.delete(next.id);
      next.fn();
    }
    now = target;
  }
  async function flushMicrotasks() {
    for (let i = 0; i < 12; i++) await Promise.resolve();
  }

  class FakeAudio {
    constructor(src) {
      this.src = src;
      this.duration = 1;
      this.paused = true;
      this.volume = 1;
      audios.push(this);
    }
    play() { this.paused = false; return Promise.resolve(); }
    pause() { this.paused = true; }
  }

  const ctx = vm.createContext({
    console, Math, Date, Number, String, Array, Object, Promise,
    Audio: FakeAudio,
    window: { scrollY: 0, pageYOffset: 0, innerWidth: 390, innerHeight: 844, scrollTo() {}, document: doc },
    document: doc,
    location: { protocol: "https:" },
    innerWidth: 390,
    innerHeight: 844,
    scrollY: 0,
    matchMedia: () => ({ matches: false, addEventListener() {} }),
    getComputedStyle: () => ({ position: "static" }),
    addEventListener: (ev, fn) => { (winListeners.get(ev) || winListeners.set(ev, []).get(ev)).push(fn); },
    requestAnimationFrame: fn => fn(),
    setTimeout: setTimeoutFake,
    clearTimeout: clearTimeoutFake,
    setInterval: setTimeoutFake,
    clearInterval: clearTimeoutFake,
    $: getEl,
    _aud: null, _sharedAud: null, _spSeq: 0, _spResolve: null, _spStop: null, _audioOK: true, _pendingGreet: null,
    speechTimer: null,
    state: { name: "Maitê", curDif: 1 },
    withDif: ex => ex,
    stripEmoji: s => String(s || "").trim(),
    ttsURL: () => Promise.resolve("blob:fake-tts"),
    stopAudio() {},
    matchExactFx: () => null,
    matchFxFallback: () => null,
    initChat() {},
    resetExerciseHint() {},
    registerResult: () => Promise.resolve(),
    answersMatch: (a, b) => a === b
  });

  const paintAllCode = sliceBetween(
    mainScript,
    "let curSubj=null, curEx=null, exId=0, exAnswered=false, exToken=0;",
    "/* ejercicio en papel/caderno:"
  );

  vm.runInContext([miaCode, speakCode, tabCode, paintAllCode].join("\n"), ctx);
  const MiaReal = vm.runInContext("Mia", ctx);
  MiaReal.init();
  assert.strictEqual(MiaReal.getState(), "idle");

  // Abre exercício na aba "ex": syncTutor ativa tutorMode => "wait"
  exEl.style.display = "";
  ctx.setTab("ex");
  assert.strictEqual(MiaReal.getState(), "wait", "setTab('ex') com #exercise visível deve ativar wait");

  // paintExercise em item discursivo dispara speak(ex.q) real => talking => volta para wait após onended + 250ms
  ctx.paintExercise({ q: "¿Cuánto es 2 + 2?", a: "4", tipo: "escri", dif: 1 }, () => {});
  assert.strictEqual(MiaReal.getState(), "wait", "paintExercise deve iniciar em wait");
  await flushMicrotasks();
  assert.strictEqual(MiaReal.getState(), "talking", "speak() real deve transicionar Mia para talking");
  assert.strictEqual(audios.length, 1);
  audios[0].onended();
  advance(250);
  assert.strictEqual(MiaReal.getState(), "wait", "Após terminar fala em tutorMode, Mia deve voltar para wait");

  // Trocar de aba enquanto fala não pode interromper 'talking'; ao finalizar fala retorna para 'idle'
  ctx.speak("¡Vamos a la tienda!");
  await flushMicrotasks();
  assert.strictEqual(MiaReal.getState(), "talking");
  ctx.setTab("shop");
  assert.strictEqual(MiaReal.getState(), "talking", "setTab('shop') + syncTutor() não deve interromper talking");
  audios[1].onended();
  advance(250);
  assert.strictEqual(MiaReal.getState(), "idle", "Após terminar fala fora de tutorMode, Mia deve voltar para idle");
}

runIntegrationTest()
  .then(() => {
    console.log("ALL MIA STATES TESTS PASSED (PRC-02)");
  })
  .catch(err => {
    console.error(err);
    process.exit(1);
  });
