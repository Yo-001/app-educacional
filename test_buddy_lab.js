"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const os = require("os");
const vm = require("vm");
const { execFileSync } = require("child_process");

const ROOT = __dirname;
const INDEX_PATH = path.join(ROOT, "index.html");
const SW_PATH = path.join(ROOT, "sw.js");
const TESTE_PATH = path.join(ROOT, "teste-buddy.html");
const LAB_JS_PATH = path.join(ROOT, "lab", "buddy-lab.js");
const LAB_CSS_PATH = path.join(ROOT, "lab", "buddy-lab.css");

assert(fs.existsSync(INDEX_PATH), "index.html não encontrado");
assert(fs.existsSync(SW_PATH), "sw.js não encontrado");
assert(fs.existsSync(TESTE_PATH), "teste-buddy.html não encontrado");
assert(fs.existsSync(LAB_JS_PATH), "lab/buddy-lab.js não encontrado");
assert(fs.existsSync(LAB_CSS_PATH), "lab/buddy-lab.css não encontrado");

const indexHtml = fs.readFileSync(INDEX_PATH, "utf8");
const swCode = fs.readFileSync(SW_PATH, "utf8");
const testeHtml = fs.readFileSync(TESTE_PATH, "utf8");
const labJsCode = fs.readFileSync(LAB_JS_PATH, "utf8");

function extractScripts(html) {
  return [...html.matchAll(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m => m[1]);
}

// 1. Validar sintaxe de lab/buddy-lab.js, sw.js, <script> de index.html e teste-buddy.html
const indexScripts = extractScripts(indexHtml);
const testeScripts = extractScripts(testeHtml);
assert(indexScripts.length >= 2, "index.html deve conter o script principal e o loader do lab");
assert(testeScripts.length >= 1, "teste-buddy.html deve conter script de redirecionamento");

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "buddy-lab-check-"));
try {
  execFileSync(process.execPath, ["--check", LAB_JS_PATH], { stdio: "pipe" });
  execFileSync(process.execPath, ["--check", SW_PATH], { stdio: "pipe" });
  indexScripts.forEach((code, i) => {
    const f = path.join(tmpDir, `index_${i}.js`);
    fs.writeFileSync(f, code, "utf8");
    execFileSync(process.execPath, ["--check", f], { stdio: "pipe" });
  });
  testeScripts.forEach((code, i) => {
    const f = path.join(tmpDir, `teste_${i}.js`);
    fs.writeFileSync(f, code, "utf8");
    execFileSync(process.execPath, ["--check", f], { stdio: "pipe" });
  });
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

// Validar sw.js v14+ e bypass para /lab/ e /teste-buddy.html
assert(/CACHE_NAME\s*=\s*["']estudo-pwa-v1[45]["']/.test(swCode), "sw.js deve usar CACHE_NAME = 'estudo-pwa-v14' ou 'v15'");
assert(swCode.includes('url.pathname.includes("/lab/")'), "sw.js deve ignorar /lab/");
assert(swCode.includes('url.pathname.endsWith("/teste-buddy.html")'), "sw.js deve ignorar /teste-buddy.html");

// Validar teste-buddy.html (preserva query params sem duplicar lab e usa location.replace)
(function testRedirectPage() {
  let replaced = "";
  const linkEl = { href: "" };
  const ctx = {
    URLSearchParams,
    location: { search: "?off=energyBar&crianca=FAM-1234-5678&lab=old", replace(u) { replaced = u; } },
    document: { getElementById: id => (id === "buddyFallback" ? linkEl : null) }
  };
  vm.createContext(ctx);
  vm.runInContext(testeScripts[0], ctx);
  assert(replaced.startsWith("./index.html?"), "Redirecionamento deve ir para ./index.html?");
  assert(replaced.endsWith("#lab=buddy"), "Redirecionamento deve terminar com #lab=buddy");
  const q = replaced.slice("./index.html?".length, replaced.indexOf("#"));
  const sp = new URLSearchParams(q);
  assert.deepStrictEqual(sp.getAll("lab"), ["buddy"], "Parâmetro lab não deve duplicar");
  assert.strictEqual(sp.get("off"), "energyBar");
  assert.strictEqual(sp.get("crianca"), "FAM-1234-5678");
})();

// 2. Garantir que sem ?lab=buddy, loader de index.html NÃO injeta buddy-lab.js
(function testLoaderGuard() {
  const loaderScript = indexScripts[indexScripts.length - 1];
  function runLoader(search, hash) {
    const appended = [];
    const ctx = {
      location: { search, hash },
      document: {
        createElement: tag => ({ tag, rel: "", href: "", src: "" }),
        head: { appendChild: n => appended.push(n) },
        body: { appendChild: n => appended.push(n) }
      }
    };
    vm.createContext(ctx);
    vm.runInContext(loaderScript, ctx);
    return appended;
  }
  assert.strictEqual(runLoader("", "").length, 0, "Sem lab=buddy não deve injetar nada");
  assert.strictEqual(runLoader("?crianca=FAM-1111-2222", "").length, 0, "Com outro param não deve injetar");
  assert.strictEqual(runLoader("?lab=buddy", "").length, 2, "Com ?lab=buddy deve injetar CSS e JS");
  assert.strictEqual(runLoader("", "#lab=buddy").length, 2, "Com #lab=buddy deve injetar CSS e JS");
})();

// Helper DOM leve para testar os 5 módulos em VM
function createMockEnv(opts = {}) {
  const search = opts.search || "?lab=buddy";
  const byId = new Map();
  function makeNode(tag, id = "") {
    const node = {
      tagName: String(tag || "DIV").toUpperCase(),
      nodeType: 1,
      id,
      className: "",
      style: {},
      attributes: {},
      children: [],
      childNodes: [],
      parentNode: null,
      _text: "",
      checked: false,
      disabled: false,
      value: "",
      onclick: null,
      onchange: null,
      setAttribute(k, v) { this.attributes[k] = String(v); },
      getAttribute(k) { return this.attributes[k] || null; },
      appendChild(child) {
        if (child.parentNode && child.parentNode !== this) {
          child.parentNode.removeChild(child);
        }
        child.parentNode = this;
        this.childNodes.push(child);
        if (child.nodeType === 1) this.children.push(child);
        if (child.id) byId.set(child.id, child);
        return child;
      },
      insertBefore(child, ref) {
        if (!ref) return this.appendChild(child);
        const idx = this.childNodes.indexOf(ref);
        if (idx === -1) return this.appendChild(child);
        if (child.parentNode && child.parentNode !== this) {
          child.parentNode.removeChild(child);
        }
        child.parentNode = this;
        this.childNodes.splice(idx, 0, child);
        this.children = this.childNodes.filter(c => c.nodeType === 1);
        if (child.id) byId.set(child.id, child);
        return child;
      },
      removeChild(child) {
        const ci = this.childNodes.indexOf(child);
        if (ci >= 0) this.childNodes.splice(ci, 1);
        this.children = this.childNodes.filter(c => c.nodeType === 1);
        child.parentNode = null;
        return child;
      },
      querySelector(sel) {
        return this.querySelectorAll(sel)[0] || null;
      },
      querySelectorAll(sel) {
        const out = [];
        const parts = sel.trim().split(/\s+/);
        function matchSingle(n, s) {
          if (n.nodeType !== 1) return false;
          if (s.startsWith("#")) return n.id === s.slice(1);
          if (s.startsWith(".")) {
            const cls = (n.className || "").split(/\s+/);
            return s.slice(1).split(".").every(c => cls.includes(c));
          }
          return n.tagName.toLowerCase() === s.toLowerCase();
        }
        function walk(cur, ancestorMatched) {
          for (const ch of cur.children) {
            if (parts.length === 1) {
              if (matchSingle(ch, parts[0])) out.push(ch);
              walk(ch, false);
            } else if (parts.length === 2) {
              const ancOk = ancestorMatched || matchSingle(cur, parts[0]);
              if (ancOk && matchSingle(ch, parts[1])) out.push(ch);
              walk(ch, ancOk);
            }
          }
        }
        walk(this, matchSingle(this, parts[0]));
        return out;
      },
      get firstChild() { return this.childNodes[0] || null; },
      get textContent() {
        if (this.childNodes.length === 0) return this._text;
        return this.childNodes.map(c => c.nodeType === 3 ? c.nodeValue : c.textContent).join("");
      },
      set textContent(v) {
        this._text = String(v == null ? "" : v);
        this.childNodes = this._text ? [{ nodeType: 3, nodeValue: this._text, parentNode: this }] : [];
        this.children = [];
      }
    };
    if (id) byId.set(id, node);
    return node;
  }

  const body = makeNode("body");
  const app = makeNode("div", "app");
  const cardChat = makeNode("div", "card-chat");
  const h2 = makeNode("h2");
  h2.textContent = "Habla con Mía";
  const chatHint = makeNode("div", "chatHint");
  chatHint.textContent = "Toca 🎤";
  const chatLog = makeNode("div", "chatLog");
  const composer = makeNode("div", "composer");
  composer.className = "composer";
  const btnMic = makeNode("button", "btnMic");
  btnMic.textContent = "🎤";
  const chatIn = makeNode("input", "chatIn");
  const btnChatSend = makeNode("button", "btnChatSend");
  const exFb = makeNode("div", "exFb");
  const exBox = makeNode("div", "exOpts");
  composer.appendChild(btnMic);
  composer.appendChild(chatIn);
  composer.appendChild(btnChatSend);
  cardChat.appendChild(h2);
  cardChat.appendChild(chatHint);
  cardChat.appendChild(chatLog);
  cardChat.appendChild(composer);
  app.appendChild(cardChat);
  app.appendChild(exFb);
  app.appendChild(exBox);
  body.appendChild(app);

  const storage = new Map();
  const intervals = [];
  const sfxCalls = [];
  const prefetched = [];
  const catEvents = [];
  const miaEvents = [];
  let confettiCalls = 0;
  let clockNow = 1000000;

  const ctx = {
    Date: class extends Date {
      static now() { return clockNow; }
    },
    URLSearchParams,
    Math,
    JSON,
    Array,
    Object,
    String,
    Number,
    Boolean,
    Promise,
    Error,
    setTimeout,
    clearTimeout,
    setInterval(fn, ms) {
      const realId = setInterval(fn, ms);
      const entry = { id: realId, fn, ms, cleared: false };
      intervals.push(entry);
      return entry;
    },
    clearInterval(entry) {
      if (entry && entry.id) {
        entry.cleared = true;
        clearInterval(entry.id);
      } else {
        clearInterval(entry);
      }
    },
    localStorage: {
      getItem: k => storage.has(k) ? storage.get(k) : null,
      setItem: (k, v) => storage.set(k, String(v))
    },
    location: { search, hash: "#lab=buddy", href: "https://example.test/index.html" + search },
    navigator: {}, // sem vibrate para testar segurança
    document: {
      body,
      getElementById: id => byId.get(id) || null,
      createElement: tag => makeNode(tag),
      createTextNode: txt => ({ nodeType: 3, nodeValue: String(txt), parentNode: null })
    },
    FX_AUDIO: {
      chat_claro: { text: "¡Claro que sí!", src: "fx/chat_claro.mp3" },
      chat_idea: { text: "¡Me encanta esa idea!", src: "fx/chat_idea.mp3" },
      chat_divertido: { text: "¡Qué divertido!", src: "fx/chat_divertido.mp3" },
      chat_pensar: { text: "¡Vamos a pensar juntas!", src: "fx/chat_pensar.mp3" },
      chat_buena: { text: "¡Qué buena pregunta!", src: "fx/chat_buena.mp3" }
    },
    Mia: { cheer(ok) { miaEvents.push(ok); } },
    Gato: {
      feliz() { catEvents.push("feliz"); },
      ronronar() { catEvents.push("ronronar"); }
    },
    confetti() { confettiCalls += 1; },
    prefetchTTS(line) { prefetched.push(line); },
    speakFX: opts.onSpeakFX || (k => { sfxCalls.push(k); return Promise.resolve(); }),
    getSfxCtx() {
      return {
        currentTime: 0,
        destination: {},
        createOscillator() {
          return {
            type: "sine",
            frequency: { setValueAtTime() {}, exponentialRampToValueAtTime() {} },
            connect() {},
            start() {},
            stop() {}
          };
        },
        createGain() {
          return {
            gain: { setValueAtTime() {}, linearRampToValueAtTime() {}, exponentialRampToValueAtTime() {} },
            connect() {}
          };
        }
      };
    },
    addMsg(role, txt) {
      const d = makeNode("div");
      d.className = "msg " + (role === "cat" || role === "mia" ? "mia" : "kid");
      const b = makeNode("div");
      b.className = "bubble";
      b.textContent = txt;
      d.appendChild(b);
      chatLog.appendChild(d);
      return d;
    },
    setTab() {},
    fetch: opts.onFetch || (async () => ({ ok: true, json: async () => ({ text: "¿Quieres un oso o un gato?" }) }))
  };

  ctx._onSpeakChat = opts.onSpeakChat || null;
  ctx.window = ctx;
  vm.createContext(ctx);

  // Globais let como em index.html
  vm.runInContext(`
    let chatBusy = false, miaSpeaking = 0, speechPlaying = 0, catQuietUntil = 0;
    let curSubj = "mates", deckLabel = "", chatHomeworkMode = false, pendingChatPhoto = "";
    let deckQ = [], chatHist = [], exAnswered = false;
    var SUBJECTS = { mates: { nm: "Mates" } };
    var state = { name: "Maitê" };
    async function speakChat(reply) {
      miaSpeaking++;
      try {
        if (typeof _onSpeakChat === "function") await _onSpeakChat(reply);
      } finally {
        miaSpeaking = Math.max(0, miaSpeaking - 1);
      }
    }
    async function askChat(text, signal, opts) {
      const ctx = "Practicando Mates";
      const payload = { text, name: state.name, context: ctx, messages: chatHist.slice(-12) };
      if (opts && opts.mode) payload.mode = opts.mode;
      const r = await fetch("https://backend.test/chat", { method: "POST", body: JSON.stringify(payload) });
      const d = await r.json();
      return d.text;
    }
    async function sendChat(text) {
      chatBusy = true;
      const reply = await askChat(text);
      chatHist.push({ role: "user", content: text }, { role: "assistant", content: reply });
      addMsg("cat", reply);
      speakChat(reply);
      chatBusy = false;
    }
    function discFinish(box, ex, after, ok, prefix, showCard, given) {
      exAnswered = true;
      document.getElementById("exFb").textContent = ok ? "OK" : "La respuesta era: " + ex.a;
      if (after) after(ok);
    }
    function paintDis(ex, box, after) {
      exAnswered = false;
      document.getElementById("exFb").textContent = "Pulsa";
    }
    function registerResult(ok) { return Promise.resolve(); }
    function nextInDeck() {}
  `, ctx);

  vm.runInContext(labJsCode, ctx);

  return {
    ctx, byId, makeNode, storage, intervals, sfxCalls, prefetched, catEvents, miaEvents,
    getConfettiCalls: () => confettiCalls,
    advanceNow: ms => { clockNow += ms; }
  };
}

async function runModuleTests() {
  // Teste A: antiStall (5s no chat + 2 erros em paintDis)
  {
    const env = createMockEnv();
    const { ctx, byId, intervals, sfxCalls } = env;
    const btnMic = byId.get("btnMic");
    const chatHint = byId.get("chatHint");
    btnMic.textContent = "👂";
    chatHint.textContent = "Te escucho…";

    const poll = intervals.find(i => !i.cleared && i.ms === 1000);
    assert(poll, "Intervalo de 1s do antiStall deve estar ativo");
    for (let s = 1; s <= 5; s++) poll.fn();
    assert(sfxCalls.includes("animar_2"), "Após 5s de silêncio no chat, antiStall deve tocar animar_2");
    assert(byId.get("buddyAntiBox") && byId.get("buddyAntiBox").style.display !== "none", "Deve exibir 2 opções de plano B após 5s");

    // Mais 6s (total 11s): Mía assume o turno gentilmente
    for (let s = 6; s <= 11; s++) poll.fn();
    assert(byId.get("chatLog").children.length >= 1, "Após +6s, Mía deve assumir o turno no chat");

    // paintDis: até 2 falhas sem fechar exercício, exibindo 2 opções
    const box = byId.get("exOpts");
    const ex = { q: "¿Cuánto es 2+2?", a: "4" };
    let finishedCount = 0;
    ctx.paintDis(ex, box, () => { finishedCount++; });
    ctx.discFinish(box, ex, () => { finishedCount++; }, false, "", undefined, "5");
    assert.strictEqual(finishedCount, 0, "1ª falha em paintDis não deve finalizar o exercício");
    assert(byId.get("exFb").textContent.includes("muy cerca"), "1ª falha deve dar mensagem acolhedora");
    assert(byId.get("blDisShowOptsBtn"), "1ª falha deve oferecer botão Ver 2 opciones");

    ctx.discFinish(box, ex, () => { finishedCount++; }, false, "", undefined, "6");
    assert.strictEqual(finishedCount, 0, "2ª falha em paintDis não deve finalizar ainda");
    assert(byId.get("exFb").textContent.includes("No te rindas"), "2ª falha deve orientar última tentativa/opções");
    assert(box.querySelectorAll(".bl-cloze-btn").length === 2, "2ª falha deve exibir automaticamente 2 cartões táteis");

    ctx.discFinish(box, ex, () => { finishedCount++; }, false, "", undefined, "7");
    assert.strictEqual(finishedCount, 1, "3ª tentativa deve concluir via discFinish");
    ctx.BuddyLab.destroy();
  }

  // Teste B: clozeOpts (extractClozeOptions + context.length <= 200 + botões e <strong>)
  {
    let capturedBody = null;
    const env = createMockEnv({
      onFetch: async (_url, init) => {
        capturedBody = JSON.parse(init.body);
        return { ok: true, json: async () => ({ text: "Había una vez un bosque mágico. ¿Prefieres encontrar ¿un oso o un gato??" }) };
      }
    });
    const { ctx, byId } = env;
    const opts = ctx.BuddyLab.extractClozeOptions("Había una vez ¿un oso o un gato?");
    assert.deepStrictEqual(Array.from(opts), ["un oso", "un gato"], "extractClozeOptions deve extrair ['un oso', 'un gato']");

    await ctx.sendChat("hola");
    assert(capturedBody && typeof capturedBody.context === "string", "Payload de /chat deve incluir context");
    assert(capturedBody.context.length <= 200, "context não deve ultrapassar 200 caracteres");
    assert(capturedBody.context.includes("Cuento guiado"), "context deve incluir diretiva do cuento guiado");

    const clozeBtns = byId.get("buddyClozeBar").querySelectorAll(".bl-cloze-btn");
    assert.strictEqual(clozeBtns.length, 2, "Deve renderizar 2 botões de opção cloze");
    const lastBubble = byId.get("chatLog").querySelectorAll(".msg.mia .bubble").slice(-1)[0];
    assert(lastBubble.querySelectorAll("strong").length >= 2, "Deve destacar as opções com <strong> de forma segura");
    ctx.BuddyLab.destroy();
  }

  // Teste C: energyBar (6 -> 0 aguardando speakChat antes de mostrar card de descanso)
  {
    let resolveLastSpeak = null;
    let lastContext = "";
    const env = createMockEnv({
      onSpeakChat: () => new Promise(res => { resolveLastSpeak = res; }),
      onFetch: async (_url, init) => {
        lastContext = JSON.parse(init.body).context;
        return { ok: true, json: async () => ({ text: "¡Qué divertido! ¿Jugamos con un oso o un gato?" }) };
      }
    });
    const { ctx, byId } = env;
    assert.strictEqual(ctx.BuddyLab.getEnergy(), 6, "Energia inicial deve ser 6");

    for (let i = 0; i < 5; i++) {
      const p = ctx.sendChat("turno " + i);
      await new Promise(r => setTimeout(r, 10));
      resolveLastSpeak();
      await p;
    }
    assert.strictEqual(ctx.BuddyLab.getEnergy(), 1, "Após 5 envios deve restar 1 de energia");

    // 6º envio (1 -> 0): context prioriza despedida carinhosa; card só aparece APÓS speakChat resolver
    const p6 = ctx.sendChat("turno final");
    await new Promise(r => setTimeout(r, 10));
    assert(lastContext.includes("Último turno de energía"), "No turno 1->0 context deve priorizar fechamento carinhoso");
    assert(lastContext.length <= 200, "context no turno 1->0 deve ter <= 200 chars");
    assert(!byId.get("buddyEnergyRest") || byId.get("buddyEnergyRest").style.display === "none", "Card de recarga NÃO deve aparecer antes de speakChat terminar");

    resolveLastSpeak();
    await p6;
    await new Promise(r => setTimeout(r, 10));
    assert.strictEqual(ctx.BuddyLab.getEnergy(), 0, "Energia deve chegar a 0");
    assert(byId.get("buddyEnergyRest") && byId.get("buddyEnergyRest").style.display !== "none", "Card de recarga deve aparecer após speakChat resolver");

    ctx.BuddyLab.resetEnergy();
    assert.strictEqual(ctx.BuddyLab.getEnergy(), 6, "resetEnergy deve restaurar para 6");
    ctx.BuddyLab.destroy();
  }

  // Teste D: gatunoTrio aguardando miaSpeaking === 0
  {
    const env = createMockEnv();
    const { ctx, byId, catEvents } = env;
    vm.runInContext("miaSpeaking = 1; speechPlaying = 0;", ctx);

    let done = false;
    const qp = ctx.BuddyLab.queueGatunoReaction().then(() => { done = true; });
    await new Promise(r => setTimeout(r, 80));
    assert.strictEqual(done, false, "Gatuno NÃO pode reagir enquanto miaSpeaking > 0");
    assert.strictEqual(catEvents.length, 0);

    vm.runInContext("miaSpeaking = 0;", ctx);
    await qp;
    assert.strictEqual(done, true, "Gatuno deve reagir assim que miaSpeaking === 0");
    assert(catEvents.includes("feliz") && catEvents.includes("ronronar"), "Deve chamar Gato.feliz() e ronronar()");
    const quiet = vm.runInContext("catQuietUntil", ctx);
    assert(quiet >= 1000000 + 650, "Deve atualizar catQuietUntil em +650ms");
    assert(byId.get("buddyGatunoPill") && byId.get("buddyGatunoPill").textContent.includes("¡Miau!"), "Deve mostrar pill ¡Miau! ♥");
    ctx.BuddyLab.destroy();
  }

  // Teste E: highFiveBridge (ponte >= 450ms antes de speakChat + High Five sem navigator.vibrate)
  {
    const order = [];
    let resolveBridge = null;
    const env = createMockEnv({
      onSpeakFX: k => {
        order.push("bridge:" + k);
        return new Promise(res => { resolveBridge = res; });
      },
      onSpeakChat: async () => {
        order.push("speakChat");
      },
      onFetch: () => new Promise(resolve => {
        setTimeout(() => resolve({ ok: true, json: async () => ({ text: "Respuesta lenta" }) }), 490);
      })
    });
    const { ctx, byId, prefetched, miaEvents, catEvents, getConfettiCalls } = env;
    assert.strictEqual(prefetched.length, 5, "Deve pré-aquecer os 5 áudios ponte do FX_AUDIO");

    const pChat = ctx.sendChat("cuéntame algo");
    await new Promise(r => setTimeout(r, 540));
    assert(order.some(x => x.startsWith("bridge:")), "Deve tocar fala-ponte quando askChat demora >= 450ms");
    assert(!order.includes("speakChat"), "speakChat NÃO deve iniciar antes da fala-ponte terminar");

    resolveBridge();
    await pChat;
    await new Promise(r => setTimeout(r, 20));
    assert(order.includes("speakChat"), "speakChat deve iniciar após fala-ponte resolver");

    // High Five sem navigator.vibrate não deve lançar erro
    ctx.BuddyLab.showHighFive("test");
    const hand = byId.get("buddyHighFiveHand");
    assert(hand, "Botão High Five deve existir");
    assert.strictEqual(hand.style.minWidth, "96px");
    assert.strictEqual(hand.style.minHeight, "96px");
    hand.onclick();
    assert.strictEqual(getConfettiCalls(), 1, "High Five deve chamar confetti()");
    assert(miaEvents.includes(true), "High Five deve chamar Mia.cheer(true)");
    assert(catEvents.includes("feliz"), "High Five deve chamar Gato.feliz()");
    ctx.BuddyLab.destroy();
  }
}

runModuleTests()
  .then(() => {
    console.log("test_buddy_lab.js: TODOS OS TESTES PASSARAM (5/5 módulos + loader + sw + redirect)");
  })
  .catch(err => {
    console.error(err);
    process.exit(1);
  });
