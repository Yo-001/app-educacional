(function () {
  "use strict";

  var FLAG_KEYS = ["antiStall", "clozeOpts", "energyBar", "gatunoTrio", "highFiveBridge"];
  var FLAG_LABELS = {
    antiStall: "1. Anti-trava (voz + ejercicios)",
    clozeOpts: "2. Cuento con 2 opciones",
    energyBar: "3. Energía visual (6 estrellas)",
    gatunoTrio: "4. Gatuno reacciona en trío",
    highFiveBridge: "5. Choca esos cinco + puente"
  };
  var LS_FLAGS = "buddy_lab_flags_v1";
  var LS_ENERGY = "buddy_lab_energy_v1";
  var ENERGY_MAX = 6;
  var BRIDGE_KEYS = ["chat_claro", "chat_idea", "chat_divertido", "chat_pensar", "chat_buena"];

  function readStorage(k) {
    try {
      return typeof localStorage !== "undefined" ? localStorage.getItem(k) : null;
    } catch (e) {
      return null;
    }
  }
  function writeStorage(k, v) {
    try {
      if (typeof localStorage !== "undefined") localStorage.setItem(k, String(v));
    } catch (e) {}
  }

  function getEl(id) {
    return typeof document !== "undefined" && document.getElementById ? document.getElementById(id) : null;
  }

  function el(tag, cls, text) {
    var n = document.createElement(tag);
    if (cls) n.className = cls;
    if (text !== undefined && text !== null) n.textContent = String(text);
    return n;
  }

  function clearNode(node) {
    if (!node) return;
    while (node.firstChild) node.removeChild(node.firstChild);
  }

  function readLex(name, fallback) {
    try {
      switch (name) {
        case "chatBusy": return typeof chatBusy !== "undefined" ? chatBusy : (typeof window !== "undefined" && window.chatBusy !== undefined ? window.chatBusy : fallback);
        case "miaSpeaking": return typeof miaSpeaking !== "undefined" ? miaSpeaking : (typeof window !== "undefined" && window.miaSpeaking !== undefined ? window.miaSpeaking : fallback);
        case "speechPlaying": return typeof speechPlaying !== "undefined" ? speechPlaying : (typeof window !== "undefined" && window.speechPlaying !== undefined ? window.speechPlaying : fallback);
        case "catQuietUntil": return typeof catQuietUntil !== "undefined" ? catQuietUntil : (typeof window !== "undefined" && window.catQuietUntil !== undefined ? window.catQuietUntil : fallback);
        case "pendingChatPhoto": return typeof pendingChatPhoto !== "undefined" ? pendingChatPhoto : (typeof window !== "undefined" && window.pendingChatPhoto !== undefined ? window.pendingChatPhoto : fallback);
        case "chatHomeworkMode": return typeof chatHomeworkMode !== "undefined" ? chatHomeworkMode : (typeof window !== "undefined" && window.chatHomeworkMode !== undefined ? window.chatHomeworkMode : fallback);
        case "deckQ": return typeof deckQ !== "undefined" ? deckQ : (typeof window !== "undefined" && window.deckQ !== undefined ? window.deckQ : fallback);
        case "FX_AUDIO": return typeof FX_AUDIO !== "undefined" ? FX_AUDIO : (typeof window !== "undefined" ? window.FX_AUDIO : fallback);
        case "Mia": return typeof Mia !== "undefined" ? Mia : (typeof window !== "undefined" ? window.Mia : fallback);
        default: return typeof window !== "undefined" && window[name] !== undefined ? window[name] : fallback;
      }
    } catch (e) {
      return fallback;
    }
  }

  function bumpCatQuietUntil(ts) {
    try {
      if (typeof catQuietUntil !== "undefined") {
        catQuietUntil = Math.max(catQuietUntil, ts);
      }
    } catch (e) {}
    try {
      if (typeof window !== "undefined" && typeof window.catQuietUntil === "number") {
        window.catQuietUntil = Math.max(window.catQuietUntil, ts);
      }
    } catch (e) {}
  }

  function callSpeakFX(key) {
    try {
      var fn = typeof speakFX === "function" ? speakFX : (typeof window !== "undefined" && typeof window.speakFX === "function" ? window.speakFX : null);
      if (fn) return Promise.resolve(fn(key)).catch(function () {});
    } catch (e) {}
    return Promise.resolve();
  }

  function callPrefetchTTS(line) {
    try {
      var fn = typeof prefetchTTS === "function" ? prefetchTTS : (typeof window !== "undefined" && typeof window.prefetchTTS === "function" ? window.prefetchTTS : null);
      if (fn && line) fn(line);
    } catch (e) {}
  }

  function callConfetti() {
    try {
      var fn = typeof confetti === "function" ? confetti : (typeof window !== "undefined" && typeof window.confetti === "function" ? window.confetti : null);
      if (fn) fn();
    } catch (e) {}
  }

  function getAudioCtx() {
    try {
      var fn = typeof getSfxCtx === "function" ? getSfxCtx : (typeof window !== "undefined" && typeof window.getSfxCtx === "function" ? window.getSfxCtx : null);
      return fn ? fn() : null;
    } catch (e) {
      return null;
    }
  }

  function loadFlags() {
    var f = {};
    FLAG_KEYS.forEach(function (k) { f[k] = true; });
    var raw = readStorage(LS_FLAGS);
    if (raw) {
      try {
        var parsed = JSON.parse(raw);
        if (parsed && typeof parsed === "object") {
          FLAG_KEYS.forEach(function (k) {
            if (typeof parsed[k] === "boolean") f[k] = parsed[k];
          });
        }
      } catch (e) {}
    }
    var sources = [];
    try {
      if (typeof location !== "undefined") {
        if (location.search) sources.push(location.search);
        if (location.hash) {
          var h = location.hash.replace(/^#/, "");
          if (h) sources.push(h.indexOf("?") >= 0 ? h.slice(h.indexOf("?")) : h);
        }
      }
    } catch (e) {}
    sources.forEach(function (src) {
      try {
        var sp = new URLSearchParams(src);
        var only = sp.get("only");
        if (only) {
          var allow = only.split(",").map(function (s) { return s.trim(); }).filter(Boolean);
          FLAG_KEYS.forEach(function (k) { f[k] = allow.indexOf(k) !== -1; });
        }
        var off = sp.get("off");
        if (off) {
          var deny = off.split(",").map(function (s) { return s.trim(); }).filter(Boolean);
          deny.forEach(function (k) {
            if (Object.prototype.hasOwnProperty.call(f, k)) f[k] = false;
          });
        }
      } catch (e) {}
    });
    return f;
  }

  var flags = loadFlags();

  function loadEnergy() {
    var raw = readStorage(LS_ENERGY);
    if (raw === null) return ENERGY_MAX;
    var n = Number(raw);
    if (!Number.isFinite(n)) return ENERGY_MAX;
    return Math.max(0, Math.min(ENERGY_MAX, Math.round(n)));
  }

  var energy = loadEnergy();
  var destroyed = false;
  var stallSec = 0;
  var stallStage = 0;
  var stallInterval = null;
  var rightStreak = 0;
  var chatTurnCount = 0;
  var bridgeIdx = 0;
  var activeDis = null;
  var activeSpeakPromise = null;
  var turnSpeakTracker = null;
  var pendingBridgePromise = null;
  var gatunoPillTimer = null;
  var drawerOpen = false;
  var createdNodes = [];

  function trackNode(n) {
    if (n && createdNodes.indexOf(n) === -1) createdNodes.push(n);
    return n;
  }

  function saveFlags() {
    writeStorage(LS_FLAGS, JSON.stringify(flags));
  }

  function setEnergy(val) {
    energy = Math.max(0, Math.min(ENERGY_MAX, Math.round(Number(val) || 0)));
    writeStorage(LS_ENERGY, energy);
    renderEnergyUI();
    return energy;
  }

  function resetEnergy() {
    setEnergy(ENERGY_MAX);
    hideRestCard();
    return energy;
  }

  function getEnergy() {
    return energy;
  }

  /* ====== WebAudio helpers ====== */
  function playGatunoMeow() {
    try {
      var ctx = getAudioCtx();
      if (!ctx || typeof ctx.createOscillator !== "function" || typeof ctx.createGain !== "function") return;
      var now = ctx.currentTime || 0;
      var osc = ctx.createOscillator();
      var gain = ctx.createGain();
      osc.type = "triangle";
      osc.frequency.setValueAtTime(520, now);
      osc.frequency.exponentialRampToValueAtTime(860, now + 0.12);
      osc.frequency.exponentialRampToValueAtTime(460, now + 0.35);
      gain.gain.setValueAtTime(0.001, now);
      gain.gain.linearRampToValueAtTime(0.16, now + 0.05);
      gain.gain.exponentialRampToValueAtTime(0.001, now + 0.36);
      osc.connect(gain);
      gain.connect(ctx.destination);
      osc.start(now);
      osc.stop(now + 0.37);
    } catch (e) {}
  }

  function playClapSfx() {
    try {
      var ctx = getAudioCtx();
      if (!ctx || typeof ctx.createOscillator !== "function" || typeof ctx.createGain !== "function") return;
      var now = ctx.currentTime || 0;
      [0, 0.09].forEach(function (offset, idx) {
        var osc = ctx.createOscillator();
        var gain = ctx.createGain();
        osc.type = "sine";
        osc.frequency.setValueAtTime(idx === 0 ? 320 : 480, now + offset);
        osc.frequency.exponentialRampToValueAtTime(140, now + offset + 0.12);
        gain.gain.setValueAtTime(0.22, now + offset);
        gain.gain.exponentialRampToValueAtTime(0.001, now + offset + 0.13);
        osc.connect(gain);
        gain.connect(ctx.destination);
        osc.start(now + offset);
        osc.stop(now + offset + 0.14);
      });
    } catch (e) {}
  }

  /* ====== 1. Top Lab Bar ====== */
  function countEnabledFlags() {
    return FLAG_KEYS.filter(function (k) { return !!flags[k]; }).length;
  }

  function buildNormalUrl() {
    try {
      var sp = new URLSearchParams(location.search || "");
      sp.delete("lab");
      var q = sp.toString();
      var h = (location.hash || "").replace(/(?:^|&)lab=buddy(?:&|$)/gi, "").replace(/^#&+/, "#");
      if (h === "#") h = "";
      return "./index.html" + (q ? "?" + q : "") + h;
    } catch (e) {
      return "./index.html";
    }
  }

  function refreshLabBar() {
    var btnSet = getEl("blBtnSettings");
    if (btnSet) btnSet.textContent = "⚙️ Ajustes (" + countEnabledFlags() + "/5)";
    var drawer = getEl("blDrawer");
    if (drawer) {
      drawer.style.display = drawerOpen ? "" : "none";
      FLAG_KEYS.forEach(function (k) {
        var cb = getEl("blFlag_" + k);
        if (cb) cb.checked = !!flags[k];
      });
    }
  }

  function ensureLabBar() {
    if (typeof document === "undefined" || !document.createElement) return;
    if (getEl("buddyLabBar")) return;
    var host = getEl("app") || document.body;
    if (!host) return;

    var bar = trackNode(el("div"));
    bar.id = "buddyLabBar";

    var row = el("div", "bl-bar-row");
    var badge = el("span", "bl-badge", "🧪 Modo Prueba Buddy");
    var btns = el("div", "bl-bar-btns");

    var btnSet = el("button", "bl-btn-sm", "⚙️ Ajustes (" + countEnabledFlags() + "/5)");
    btnSet.id = "blBtnSettings";
    btnSet.type = "button";
    btnSet.onclick = function () {
      drawerOpen = !drawerOpen;
      refreshLabBar();
    };

    var btnBack = el("button", "bl-btn-sm", "↩️ Voltar à versão normal");
    btnBack.id = "blBtnBackNormal";
    btnBack.type = "button";
    btnBack.onclick = function () {
      if (typeof location !== "undefined") location.href = buildNormalUrl();
    };

    btns.appendChild(btnSet);
    btns.appendChild(btnBack);
    row.appendChild(badge);
    row.appendChild(btns);
    bar.appendChild(row);

    var drawer = el("div", "bl-drawer");
    drawer.id = "blDrawer";
    drawer.style.display = "none";

    FLAG_KEYS.forEach(function (k) {
      var trow = el("label", "bl-toggle-row");
      var span = el("span", "", FLAG_LABELS[k] || k);
      var cb = el("input");
      cb.type = "checkbox";
      cb.id = "blFlag_" + k;
      cb.checked = !!flags[k];
      cb.onchange = function () {
        setFlag(k, cb.checked);
      };
      trow.appendChild(span);
      trow.appendChild(cb);
      drawer.appendChild(trow);
    });

    var btnRecharge = el("button", "bl-btn-sm", "🔋 Recargar energía");
    btnRecharge.type = "button";
    btnRecharge.onclick = function () {
      resetEnergy();
    };
    drawer.appendChild(btnRecharge);

    bar.appendChild(drawer);
    if (host.firstChild) host.insertBefore(bar, host.firstChild);
    else host.appendChild(bar);
  }

  /* ====== Chat Widgets Container ====== */
  function insertBeforeComposer(node) {
    var card = getEl("card-chat");
    if (!card) return;
    var comp = card.querySelector ? card.querySelector(".composer") : null;
    if (comp && comp.parentNode === card) card.insertBefore(node, comp);
    else card.appendChild(node);
  }

  function ensureEnergyUI() {
    var card = getEl("card-chat");
    if (!card || typeof document === "undefined") return null;
    var box = getEl("buddyEnergyWidget");
    if (!box) {
      box = trackNode(el("div", "bl-energy"));
      box.id = "buddyEnergyWidget";
      var head = el("div", "bl-energy-head");
      var title = el("span", "", "⚡ Energía de Mía");
      var stars = el("div", "bl-energy-stars");
      stars.id = "buddyEnergyStars";
      head.appendChild(title);
      head.appendChild(stars);
      var track = el("div", "bl-energy-track");
      var fill = el("div", "bl-energy-fill");
      fill.id = "buddyEnergyFill";
      track.appendChild(fill);
      box.appendChild(head);
      box.appendChild(track);
      var hint = getEl("chatHint");
      if (hint && hint.parentNode === card) card.insertBefore(box, hint);
      else card.appendChild(box);
    }
    return box;
  }

  function renderEnergyUI() {
    var box = getEl("buddyEnergyWidget") || ensureEnergyUI();
    if (!box) return;
    box.style.display = flags.energyBar ? "" : "none";
    var stars = getEl("buddyEnergyStars");
    if (stars) {
      clearNode(stars);
      for (var i = 0; i < ENERGY_MAX; i++) {
        var s = el("span", "bl-star " + (i < energy ? "on" : "off"), "⭐");
        stars.appendChild(s);
      }
    }
    var fill = getEl("buddyEnergyFill");
    if (fill) {
      var pct = Math.max(0, Math.min(100, Math.round((energy / ENERGY_MAX) * 100)));
      fill.style.width = pct + "%";
    }
  }

  function showRestCard() {
    var card = getEl("card-chat");
    if (!card || !flags.energyBar) return;
    var rest = getEl("buddyEnergyRest");
    if (!rest) {
      rest = trackNode(el("div", "bl-energy-rest"));
      rest.id = "buddyEnergyRest";
      var title = el("div", "bl-energy-rest-title", "⚡ Mía y Gatuno están recargando energía…");
      var btns = el("div", "bl-energy-rest-btns");

      var bHf = el("button", "bl-btn-sm", "✋ ¡Choca esos cinco!");
      bHf.type = "button";
      bHf.onclick = function () { showHighFive("energy"); };

      var bEx = el("button", "bl-btn-sm", "Ir a practicar");
      bEx.type = "button";
      bEx.onclick = function () {
        var fn = typeof setTab === "function" ? setTab : (typeof window !== "undefined" && typeof window.setTab === "function" ? window.setTab : null);
        if (fn) fn("ex");
      };

      var bRe = el("button", "bl-btn-sm", "🔋 Recargar (prueba)");
      bRe.type = "button";
      bRe.onclick = function () { resetEnergy(); };

      btns.appendChild(bHf);
      btns.appendChild(bEx);
      btns.appendChild(bRe);
      rest.appendChild(title);
      rest.appendChild(btns);
      insertBeforeComposer(rest);
    }
    rest.style.display = "";
  }

  function hideRestCard() {
    var rest = getEl("buddyEnergyRest");
    if (rest) rest.style.display = "none";
  }

  function ensureChatActionBar() {
    var card = getEl("card-chat");
    if (!card || typeof document === "undefined") return;
    var bar = getEl("buddyChatActions");
    if (!bar) {
      bar = trackNode(el("div", "bl-actions"));
      bar.id = "buddyChatActions";

      var bCloze = el("button", "bl-action-btn", "📖 Cuento para completar");
      bCloze.id = "blBtnClozePrompt";
      bCloze.type = "button";
      bCloze.onclick = function () {
        var fn = typeof window !== "undefined" && typeof window.sendChat === "function" ? window.sendChat : null;
        if (fn) fn("Cuéntame un cuento cortito para completar");
      };

      var bGatuno = el("button", "bl-action-btn", "🐱 Gracias a Gatuno");
      bGatuno.id = "blBtnThanksGatuno";
      bGatuno.type = "button";
      bGatuno.onclick = function () { queueGatunoReaction(); };

      var bHf = el("button", "bl-action-btn", "✋ Choca esos cinco");
      bHf.id = "blBtnHighFive";
      bHf.type = "button";
      bHf.onclick = function () { showHighFive("chat"); };

      bar.appendChild(bCloze);
      bar.appendChild(bGatuno);
      bar.appendChild(bHf);
      insertBeforeComposer(bar);
    }
    var bC = getEl("blBtnClozePrompt");
    var bG = getEl("blBtnThanksGatuno");
    var bH = getEl("blBtnHighFive");
    if (bC) bC.style.display = flags.clozeOpts ? "" : "none";
    if (bG) bG.style.display = flags.gatunoTrio ? "" : "none";
    if (bH) bH.style.display = flags.highFiveBridge ? "" : "none";
    bar.style.display = (flags.clozeOpts || flags.gatunoTrio || flags.highFiveBridge) ? "" : "none";
  }

  function ensureClozeBar() {
    var card = getEl("card-chat");
    if (!card || typeof document === "undefined") return null;
    var bar = getEl("buddyClozeBar");
    if (!bar) {
      bar = trackNode(el("div", "bl-cloze-bar"));
      bar.id = "buddyClozeBar";
      bar.style.display = "none";
      insertBeforeComposer(bar);
    }
    return bar;
  }

  /* ====== Module 2: clozeOpts ====== */
  function cleanOptText(s) {
    return String(s || "")
      .replace(/^[¿¡"'«\s]+|[?!."'"»\s]+$/g, "")
      .replace(/\s+/g, " ")
      .trim();
  }

  function pickEmojiForOpt(text, idx) {
    var t = String(text || "").toLowerCase();
    if (/oso/.test(t)) return "🐻";
    if (/gato|gatuno/.test(t)) return "🐱";
    if (/perro/.test(t)) return "🐶";
    if (/luna/.test(t)) return "🌙";
    if (/estrella/.test(t)) return "⭐";
    if (/sol/.test(t)) return "☀️";
    if (/árbol|arbol|bosque/.test(t)) return "🌳";
    if (/flor/.test(t)) return "🌸";
    if (/pez/.test(t)) return "🐟";
    if (/barco/.test(t)) return "⛵";
    return idx === 0 ? "🌟" : "🎈";
  }

  function extractClozeOptions(text) {
    var s = String(text || "");
    var re = /¿([^?¿]{1,42}?)\s+o\s+([^?¿]{1,42}?)\?/gi;
    var match = null;
    var last = null;
    while ((match = re.exec(s)) !== null) {
      last = match;
    }
    if (last) {
      var o1 = cleanOptText(last[1]);
      var o2 = cleanOptText(last[2]);
      if (o1 && o2 && o1.length <= 40 && o2.length <= 40) {
        return [o1, o2];
      }
    }
    var low = s.toLowerCase();
    if (/bosque|árbol|arbol|flor|planta/.test(low)) return ["Un árbol mágico", "Una flor brillante"];
    if (/estrella|luna|espacio|cohete|planeta/.test(low)) return ["La luna", "Una estrella"];
    if (/mar|agua|pez|barco|playa/.test(low)) return ["Un pez azul", "Un barco"];
    if (/número|numero|contar|suma/.test(low)) return ["Contar juntas", "Otro acertijo"];
    return ["Un oso", "Un gato"];
  }

  function renderClozeOptions(opts) {
    var bar = ensureClozeBar();
    if (!bar) return;
    clearNode(bar);
    if (!flags.clozeOpts || !opts || opts.length < 2) {
      bar.style.display = "none";
      return;
    }
    opts.slice(0, 2).forEach(function (opt, idx) {
      var btn = el("button", "bl-cloze-btn");
      btn.type = "button";
      btn.appendChild(el("span", "", pickEmojiForOpt(opt, idx)));
      btn.appendChild(el("span", "", opt));
      btn.onclick = function () {
        bar.style.display = "none";
        var fn = typeof window !== "undefined" && typeof window.sendChat === "function" ? window.sendChat : null;
        if (fn) fn(opt);
      };
      bar.appendChild(btn);
    });
    bar.style.display = "";
  }

  function highlightOptionInTextNode(textNode, opt) {
    var val = textNode.nodeValue || "";
    var lowVal = val.toLowerCase();
    var lowOpt = String(opt || "").toLowerCase();
    if (!lowOpt) return false;
    var idx = lowVal.indexOf(lowOpt);
    if (idx === -1) return false;
    var before = val.slice(0, idx);
    var match = val.slice(idx, idx + opt.length);
    var after = val.slice(idx + opt.length);
    var parent = textNode.parentNode;
    if (!parent) return false;
    if (before) parent.insertBefore(document.createTextNode(before), textNode);
    var strong = document.createElement("strong");
    strong.textContent = match;
    parent.insertBefore(strong, textNode);
    if (after) parent.insertBefore(document.createTextNode(after), textNode);
    parent.removeChild(textNode);
    return true;
  }

  function highlightClozeInLastBubble(opts) {
    var log = getEl("chatLog");
    if (!log || !log.querySelectorAll || !opts || opts.length < 2) return;
    var bubbles = log.querySelectorAll(".msg.mia .bubble");
    if (!bubbles || !bubbles.length) return;
    var bubble = bubbles[bubbles.length - 1];
    opts.forEach(function (opt) {
      var nodes = Array.prototype.slice.call(bubble.childNodes || []);
      for (var i = 0; i < nodes.length; i++) {
        if (nodes[i].nodeType === 3) {
          if (highlightOptionInTextNode(nodes[i], opt)) break;
        }
      }
    });
  }

  /* ====== Module 1: antiStall ====== */
  function setListeningIndicator(on) {
    var card = getEl("card-chat");
    if (!card || typeof document === "undefined") return;
    var ind = getEl("buddyListeningPill");
    if (!on) {
      if (ind) ind.style.display = "none";
      return;
    }
    if (!ind) {
      ind = trackNode(el("div", "bl-listening", "👂 Mía te escucha…"));
      ind.id = "buddyListeningPill";
      insertBeforeComposer(ind);
    }
    ind.style.display = "";
  }

  function showAntiStallBox(msg, opts) {
    var card = getEl("card-chat");
    if (!card || typeof document === "undefined") return;
    var box = getEl("buddyAntiBox");
    if (!box) {
      box = trackNode(el("div", "bl-anti-box"));
      box.id = "buddyAntiBox";
      insertBeforeComposer(box);
    }
    clearNode(box);
    box.appendChild(el("div", "bl-anti-msg", msg));
    var grid = el("div", "bl-anti-opts");
    opts.forEach(function (o) {
      var btn = el("button", "bl-cloze-btn");
      btn.type = "button";
      btn.appendChild(el("span", "", o.emoji));
      btn.appendChild(el("span", "", o.label));
      btn.onclick = function () {
        box.style.display = "none";
        var fn = typeof window !== "undefined" && typeof window.sendChat === "function" ? window.sendChat : null;
        if (fn) fn(o.label);
      };
      grid.appendChild(btn);
    });
    box.appendChild(grid);
    box.style.display = "";
  }

  function hideAntiStallBox() {
    var box = getEl("buddyAntiBox");
    if (box) box.style.display = "none";
  }

  function checkChatAntiStall() {
    if (destroyed || !flags.antiStall) {
      stallSec = 0;
      stallStage = 0;
      setListeningIndicator(false);
      return;
    }
    var btnMic = getEl("btnMic");
    var chatHint = getEl("chatHint");
    var isListening = !!(btnMic && btnMic.textContent === "👂");
    var busy = !!readLex("chatBusy", false);
    var miaSpk = Number(readLex("miaSpeaking", 0)) || 0;
    var spPlay = Number(readLex("speechPlaying", 0)) || 0;
    var hintTxt = chatHint ? String(chatHint.textContent || "").trim() : "";
    var hasUserSpeech = /^[“"]/.test(hintTxt);

    if (!isListening || busy || miaSpk > 0 || spPlay > 0 || hasUserSpeech) {
      stallSec = 0;
      stallStage = 0;
      setListeningIndicator(false);
      return;
    }

    setListeningIndicator(true);
    stallSec += 1;

    if (stallSec >= 5 && stallStage < 1) {
      stallStage = 1;
      callSpeakFX("animar_2");
      showAntiStallBox("💛 Tómate tu tiempo o elige una idea:", [
        { emoji: "🎲", label: "Un juego rápido" },
        { emoji: "📖", label: "Un cuento corto" }
      ]);
    } else if (stallSec >= 11 && stallStage < 2) {
      stallStage = 2;
      var gentleMsg = "¡Aquí estoy contigo! Si quieres, elige una de estas ideas:";
      try {
        var addFn = typeof addMsg === "function" ? addMsg : (typeof window !== "undefined" && typeof window.addMsg === "function" ? window.addMsg : null);
        if (addFn) addFn("mia", gentleMsg);
      } catch (e) {}
      callSpeakFX("animar_2");
      showAntiStallBox("🌟 Mía te ayuda a seguir:", [
        { emoji: "📖", label: "Cuéntame un cuento" },
        { emoji: "💡", label: "Dame una adivinanza" }
      ]);
    }
  }

  function makeSimpleDistractor(ans) {
    var a = String(ans || "").trim();
    var low = a.toLowerCase();
    if (/^\d+$/.test(a)) return String(Number(a) + 1);
    if (low === "sí" || low === "si") return "No";
    if (low === "no") return "Sí";
    if (low === "verdadero") return "Falso";
    if (low === "falso") return "Verdadero";
    var pool = ["Casa", "Sol", "Luna", "Gato"];
    for (var i = 0; i < pool.length; i++) {
      if (pool[i].toLowerCase() !== low) return pool[i];
    }
    return "Otro";
  }

  function showDisTwoOptions(box, ex, after) {
    if (!box || !activeDis || activeDis.optsShown) return;
    activeDis.optsShown = true;
    var ans = String(ex.a || "");
    var dist = (Array.isArray(ex.opts) && ex.opts.find(function (o) { return String(o) !== ans; })) || makeSimpleDistractor(ans);
    var pair = [ans, String(dist)];
    var row = el("div", "bl-ex-opts");
    pair.forEach(function (val) {
      var b = el("button", "bl-cloze-btn", val);
      b.type = "button";
      b.onclick = function () {
        var ok = val === ans;
        var origDF = origFns.discFinish;
        activeDis = null;
        if (origDF) origDF(box, ex, after, ok, ok ? "¡Genial! " : "", undefined, val);
      };
      row.appendChild(b);
    });
    box.appendChild(row);
  }

  /* ====== Module 4: gatunoTrio ====== */
  function showGatunoPill() {
    if (typeof document === "undefined" || !document.body) return;
    var pill = getEl("buddyGatunoPill");
    if (!pill) {
      pill = trackNode(el("div", "bl-gatuno-pill", "🐱 ¡Miau! ♥"));
      pill.id = "buddyGatunoPill";
      document.body.appendChild(pill);
    }
    pill.style.display = "";
    clearTimeout(gatunoPillTimer);
    gatunoPillTimer = setTimeout(function () {
      if (pill) pill.style.display = "none";
    }, 1100);
  }

  function waitForMiaQuiet(timeoutMs) {
    var deadline = Date.now() + (timeoutMs || 15000);
    return new Promise(function (resolve) {
      function check() {
        if (destroyed) { resolve(); return; }
        var ms = Number(readLex("miaSpeaking", 0)) || 0;
        var sp = Number(readLex("speechPlaying", 0)) || 0;
        if ((ms === 0 && sp === 0) || Date.now() >= deadline) {
          resolve();
          return;
        }
        setTimeout(check, 60);
      }
      check();
    });
  }

  function queueGatunoReaction() {
    if (!flags.gatunoTrio) return Promise.resolve();
    var p = activeSpeakPromise ? activeSpeakPromise.catch(function () {}) : Promise.resolve();
    return p.then(function () {
      return waitForMiaQuiet(15000);
    }).then(function () {
      if (destroyed || !flags.gatunoTrio) return;
      playGatunoMeow();
      try {
        if (typeof window !== "undefined" && window.Gato) {
          if (typeof window.Gato.feliz === "function") window.Gato.feliz();
          if (typeof window.Gato.ronronar === "function") window.Gato.ronronar();
        }
      } catch (e) {}
      bumpCatQuietUntil(Date.now() + 650);
      showGatunoPill();
    });
  }

  /* ====== Module 5: highFiveBridge ====== */
  function prefetchBridgeAudios() {
    if (!flags.highFiveBridge) return;
    var fx = readLex("FX_AUDIO", null);
    if (!fx) return;
    BRIDGE_KEYS.forEach(function (k) {
      if (fx[k] && fx[k].text) callPrefetchTTS(fx[k].text);
    });
  }

  function playRandomBridge() {
    var key = BRIDGE_KEYS[bridgeIdx % BRIDGE_KEYS.length];
    bridgeIdx += 1;
    return callSpeakFX(key);
  }

  function showHighFive(reason) {
    if (!flags.highFiveBridge || typeof document === "undefined" || !document.body) return;
    var existing = getEl("buddyHighFiveOverlay");
    if (existing && existing.parentNode) existing.parentNode.removeChild(existing);

    var overlay = trackNode(el("div", "bl-hf-overlay"));
    overlay.id = "buddyHighFiveOverlay";
    overlay.setAttribute("role", "dialog");

    var card = el("div", "bl-hf-card");
    var titleText = reason === "deck"
      ? "¡Terminaste la colección! 🎉"
      : (reason === "streak" ? "¡3 seguidas! ¡Campeona! ⭐" : "¡Choca esos cinco con Mía y Gatuno!");
    card.appendChild(el("div", "bl-hf-title", titleText));

    var hand = el("button", "bl-hf-hand", "✋🐾");
    hand.id = "buddyHighFiveHand";
    hand.type = "button";
    hand.style.minWidth = "96px";
    hand.style.minHeight = "96px";
    hand.onclick = function () {
      playClapSfx();
      callConfetti();
      try {
        if (typeof navigator !== "undefined" && typeof navigator.vibrate === "function") {
          navigator.vibrate(45);
        }
      } catch (e) {}
      try {
        var mia = readLex("Mia", null);
        if (mia && typeof mia.cheer === "function") mia.cheer(true);
      } catch (e) {}
      try {
        if (typeof window !== "undefined" && window.Gato && typeof window.Gato.feliz === "function") {
          window.Gato.feliz();
        }
      } catch (e) {}
      callSpeakFX("acerto_1");
      if (overlay.parentNode) overlay.parentNode.removeChild(overlay);
    };

    card.appendChild(hand);
    card.appendChild(el("div", "bl-hf-sub", "Toca la mano y la patita"));
    overlay.appendChild(card);
    overlay.onclick = function (ev) {
      if (ev && ev.target === overlay && overlay.parentNode) overlay.parentNode.removeChild(overlay);
    };
    document.body.appendChild(overlay);
  }

  /* ====== Context Enrichment Helper ====== */
  function buildBuddyContext(baseCtx, mode) {
    var parts = [];
    var base = String(baseCtx || "").trim();
    var energyDirective = (flags.energyBar && energy <= 1)
      ? "Último turno de energía: cierra el cuento con cariño y propone jugar o descansar un poquito, sin cortar de golpe."
      : "";
    var clozeDirective = (flags.clozeOpts && mode !== "homework" && mode !== "hint")
      ? "Cuento guiado: 1 frase corta y termina con 2 opciones simples '¿X o Y?' (ej: ¿un oso o un gato?)."
      : "";

    if (energyDirective) {
      parts.push(energyDirective);
      var rem = 195 - energyDirective.length;
      if (base && rem > 4) {
        parts.unshift(base.slice(0, rem - 1));
      }
      return parts.join(" ").slice(0, 195);
    }

    if (clozeDirective) {
      var remC = 195 - clozeDirective.length;
      if (base && remC > 4) {
        return (base.slice(0, remC - 1) + " " + clozeDirective).slice(0, 195);
      }
      return clozeDirective.slice(0, 195);
    }

    return base.slice(0, 195);
  }

  /* ====== Global Function Decoration ====== */
  var origFns = {};

  function installWrappers() {
    if (typeof window === "undefined") return;

    if (typeof window.askChat === "function" && !origFns.askChat) {
      origFns.askChat = window.askChat;
      window.askChat = function (text, signal, opts) {
        var mode = opts && opts.mode ? opts.mode : (readLex("chatHomeworkMode", false) ? "homework" : "");
        var prevFetch = window.fetch;
        var shouldIntercept = (flags.clozeOpts || flags.energyBar) && typeof prevFetch === "function";
        if (shouldIntercept) {
          window.fetch = function (url, init) {
            window.fetch = prevFetch;
            if (typeof url === "string" && /\/chat(?:\?|$)/.test(url) && init && typeof init.body === "string") {
              try {
                var body = JSON.parse(init.body);
                body.context = buildBuddyContext(body.context, body.mode || mode);
                init = Object.assign({}, init, { body: JSON.stringify(body) });
              } catch (e) {}
            }
            return prevFetch.call(this, url, init);
          };
        }
        try {
          return origFns.askChat.call(this, text, signal, opts);
        } finally {
          window.fetch = prevFetch;
        }
      };
    }

    if (typeof window.speakChat === "function" && !origFns.speakChat) {
      origFns.speakChat = window.speakChat;
      window.speakChat = async function (reply) {
        if (turnSpeakTracker) {
          turnSpeakTracker.called = true;
          turnSpeakTracker.reply = reply;
        }
        var p = (async function () {
          if (pendingBridgePromise) {
            var bp = pendingBridgePromise;
            pendingBridgePromise = null;
            await bp.catch(function () {});
          }
          return await origFns.speakChat.call(this, reply);
        }).call(this);
        activeSpeakPromise = p;
        if (turnSpeakTracker) turnSpeakTracker.promise = p;
        try {
          return await p;
        } finally {
          if (activeSpeakPromise === p) activeSpeakPromise = null;
        }
      };
    }

    if (typeof window.sendChat === "function" && !origFns.sendChat) {
      origFns.sendChat = window.sendChat;
      window.sendChat = async function (text, pre) {
        var clean = String(text || "").trim();
        var hasPhoto = typeof readLex("pendingChatPhoto", "") === "string" && !!readLex("pendingChatPhoto", "");
        if (flags.energyBar && energy <= 0 && (clean || hasPhoto) && !readLex("chatBusy", false)) {
          showRestCard();
          return;
        }
        if ((!clean && !hasPhoto) || readLex("chatBusy", false)) {
          return origFns.sendChat.call(this, text, pre);
        }

        hideAntiStallBox();
        stallSec = 0;
        stallStage = 0;

        var tracker = { called: false, reply: "", promise: null };
        turnSpeakTracker = tracker;

        var bridgeTimer = null;
        var bridgeDone = false;
        if (flags.highFiveBridge) {
          bridgeTimer = setTimeout(function () {
            if (!bridgeDone && !tracker.called && flags.highFiveBridge) {
              pendingBridgePromise = playRandomBridge();
            }
          }, 450);
        }

        try {
          var res = await origFns.sendChat.call(this, text, pre);
          bridgeDone = true;
          if (bridgeTimer) clearTimeout(bridgeTimer);

          if (tracker.called) {
            chatTurnCount += 1;
            var replyTxt = String(tracker.reply || "");
            var spPromise = tracker.promise || Promise.resolve();

            if (flags.clozeOpts && replyTxt) {
              var opts = extractClozeOptions(replyTxt);
              highlightClozeInLastBubble(opts);
              renderClozeOptions(opts);
            }

            if (flags.energyBar) {
              var nextE = setEnergy(energy - 1);
              if (nextE === 0) {
                spPromise.then(function () {
                  if (!destroyed && flags.energyBar && energy === 0) showRestCard();
                });
              }
            }

            if (flags.gatunoTrio) {
              if (/gatuno|gracias/i.test(clean + " " + replyTxt) || (chatTurnCount % 3 === 0)) {
                spPromise.then(function () { queueGatunoReaction(); });
              }
            }
          }
          return res;
        } finally {
          bridgeDone = true;
          if (bridgeTimer) clearTimeout(bridgeTimer);
          if (turnSpeakTracker === tracker) turnSpeakTracker = null;
        }
      };
    }

    if (typeof window.paintDis === "function" && !origFns.paintDis) {
      origFns.paintDis = window.paintDis;
      window.paintDis = function (ex, box, after) {
        activeDis = { ex: ex, box: box, after: after, fails: 0, optsShown: false };
        return origFns.paintDis.call(this, ex, box, after);
      };
    }

    if (typeof window.discFinish === "function" && !origFns.discFinish) {
      origFns.discFinish = window.discFinish;
      window.discFinish = function (box, ex, after, ok, prefix, showCard, given) {
        if (flags.antiStall && activeDis && activeDis.box === box && activeDis.ex === ex && !ok && showCard !== false) {
          activeDis.fails += 1;
          try {
            if (box && typeof box.querySelectorAll === "function") {
              var btns = box.querySelectorAll("button");
              for (var i = 0; i < btns.length; i++) {
                if (btns[i].disabled && String(btns[i].textContent || "").indexOf("Escuchando") >= 0) {
                  btns[i].disabled = false;
                  btns[i].textContent = "🎤 Hablar";
                }
              }
            }
          } catch (e) {}

          var fb = getEl("exFb");
          if (activeDis.fails === 1) {
            if (fb) {
              fb.textContent = "¡Estás muy cerca! Inténtalo una vez más 💛";
              fb.className = "feedback";
            }
            callSpeakFX("animar_2");
            if (box && !getEl("blDisShowOptsBtn")) {
              var btn2 = el("button", "opt", "👆 Ver 2 opciones");
              btn2.id = "blDisShowOptsBtn";
              btn2.type = "button";
              btn2.style.textAlign = "center";
              btn2.onclick = function () {
                if (btn2.parentNode) btn2.parentNode.removeChild(btn2);
                showDisTwoOptions(box, ex, after);
              };
              box.appendChild(btn2);
            }
            return;
          }
          if (activeDis.fails === 2) {
            if (fb) {
              fb.textContent = "¡No te rindas! Última oportunidad o toca una opción ✨";
              fb.className = "feedback";
            }
            callSpeakFX("erro_1");
            var existingBtn = getEl("blDisShowOptsBtn");
            if (existingBtn && existingBtn.parentNode) existingBtn.parentNode.removeChild(existingBtn);
            showDisTwoOptions(box, ex, after);
            return;
          }
        }
        activeDis = null;
        return origFns.discFinish.call(this, box, ex, after, ok, prefix, showCard, given);
      };
    }

    if (typeof window.registerResult === "function" && !origFns.registerResult) {
      origFns.registerResult = window.registerResult;
      window.registerResult = function (ok, say, meta) {
        if (ok) {
          rightStreak += 1;
          if (flags.highFiveBridge && rightStreak % 3 === 0) {
            setTimeout(function () {
              if (!destroyed && flags.highFiveBridge) showHighFive("streak");
            }, 350);
          }
        } else {
          rightStreak = 0;
        }
        return origFns.registerResult.call(this, ok, say, meta);
      };
    }

    if (typeof window.nextInDeck === "function" && !origFns.nextInDeck) {
      origFns.nextInDeck = window.nextInDeck;
      window.nextInDeck = function () {
        var dq = readLex("deckQ", null);
        var isDeckEnd = Array.isArray(dq) && dq.length === 0;
        var out = origFns.nextInDeck.call(this);
        if (isDeckEnd && flags.highFiveBridge) {
          setTimeout(function () {
            if (!destroyed && flags.highFiveBridge) showHighFive("deck");
          }, 400);
        }
        return out;
      };
    }
  }

  function restoreWrappers() {
    if (typeof window === "undefined") return;
    Object.keys(origFns).forEach(function (k) {
      if (origFns[k]) window[k] = origFns[k];
    });
    origFns = {};
  }

  function setFlag(name, value) {
    if (!Object.prototype.hasOwnProperty.call(flags, name)) return;
    flags[name] = !!value;
    saveFlags();
    refreshLabBar();
    renderEnergyUI();
    ensureChatActionBar();
    if (!flags.clozeOpts) {
      var cb = getEl("buddyClozeBar");
      if (cb) cb.style.display = "none";
    }
    if (!flags.energyBar) hideRestCard();
    if (!flags.antiStall) {
      setListeningIndicator(false);
      hideAntiStallBox();
    }
    if (flags.highFiveBridge) prefetchBridgeAudios();
  }

  function destroy() {
    destroyed = true;
    if (stallInterval) {
      clearInterval(stallInterval);
      stallInterval = null;
    }
    clearTimeout(gatunoPillTimer);
    restoreWrappers();
    createdNodes.forEach(function (n) {
      if (n && n.parentNode) n.parentNode.removeChild(n);
    });
    createdNodes = [];
  }

  function init() {
    ensureLabBar();
    ensureEnergyUI();
    renderEnergyUI();
    ensureChatActionBar();
    ensureClozeBar();
    installWrappers();
    prefetchBridgeAudios();
    if (!stallInterval) {
      stallInterval = setInterval(checkChatAntiStall, 1000);
    }
  }

  init();

  if (typeof window !== "undefined") {
    window.BuddyLab = {
      flags: flags,
      setFlag: setFlag,
      getEnergy: getEnergy,
      resetEnergy: resetEnergy,
      extractClozeOptions: extractClozeOptions,
      showHighFive: showHighFive,
      queueGatunoReaction: queueGatunoReaction,
      destroy: destroy
    };
  }
})();
