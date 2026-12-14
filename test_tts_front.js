"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const vm = require("vm");

const INDEX_PATH = path.join(__dirname, "index.html");
const html = fs.readFileSync(INDEX_PATH, "utf8");

// 1. Extrair blocos <script> e validar sintaxe com new Function(...)
const scriptBlocks = [...html.matchAll(/<script(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(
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

  console.log("test_tts_front.js: all checks passed (SPEC_MS=" + specMs + ")");
})().catch((err) => {
  console.error(err);
  process.exit(1);
});
