"use strict";

const assert = require("assert");
const fs = require("fs");
const path = require("path");
const os = require("os");
const vm = require("vm");
const { execFileSync } = require("child_process");

const ROOT = __dirname;
const INDEX_PATH = path.join(ROOT, "index.html");
const MANIFEST_PATH = path.join(ROOT, "manifest.json");
const SW_PATH = path.join(ROOT, "sw.js");

const html = fs.readFileSync(INDEX_PATH, "utf8");

// 1. Validar sintaxe de sw.js (se existir) e blocos <script> de index.html com `node --check`
const scriptBlocks = [...html.matchAll(/<script(?![^>]*\bsrc\s*=)(?:\s[^>]*)?>([\s\S]*?)<\/script>/gi)].map(m => m[1]);
assert(scriptBlocks.length >= 1, "Nenhum bloco <script> encontrado em index.html");

const tmpDir = fs.mkdtempSync(path.join(os.tmpdir(), "app-edu-pwa-check-"));
try {
  scriptBlocks.forEach((code, idx) => {
    const tmpFile = path.join(tmpDir, `script_${idx}.js`);
    fs.writeFileSync(tmpFile, code, "utf8");
    execFileSync(process.execPath, ["--check", tmpFile], { stdio: "pipe" });
  });
  if (fs.existsSync(SW_PATH)) {
    execFileSync(process.execPath, ["--check", SW_PATH], { stdio: "pipe" });
  }
} finally {
  fs.rmSync(tmpDir, { recursive: true, force: true });
}

// 2. Validar manifest.json e ícones PNG (192x192 e 512x512)
assert(fs.existsSync(MANIFEST_PATH), "manifest.json não encontrado");
const manifest = JSON.parse(fs.readFileSync(MANIFEST_PATH, "utf8"));
assert.strictEqual(manifest.display, "standalone", "manifest.display deve ser 'standalone'");
assert.strictEqual(manifest.start_url, "./", "manifest.start_url deve ser './'");
assert(Array.isArray(manifest.icons) && manifest.icons.length >= 2, "manifest.icons deve conter ao menos 2 ícones");

function readPngDimensions(filePath) {
  const buf = fs.readFileSync(filePath);
  const sig = buf.subarray(0, 8);
  const expectedSig = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
  assert(sig.equals(expectedSig), `Header PNG inválido em ${filePath}`);
  assert(buf.subarray(12, 16).toString("ascii") === "IHDR", `Chunk IHDR ausente em ${filePath}`);
  return {
    width: buf.readUInt32BE(16),
    height: buf.readUInt32BE(20)
  };
}

for (const size of [192, 512]) {
  const iconEntry = manifest.icons.find(ic => String(ic.sizes || "").includes(`${size}x${size}`));
  assert(iconEntry && iconEntry.src, `Ícone ${size}x${size} ausente em manifest.icons`);
  const iconPath = path.join(ROOT, iconEntry.src);
  assert(fs.existsSync(iconPath), `Arquivo de ícone não encontrado: ${iconEntry.src}`);
  const dims = readPngDimensions(iconPath);
  assert.strictEqual(dims.width, size, `Largura esperada ${size}px em ${iconEntry.src}, obtida ${dims.width}px`);
  assert.strictEqual(dims.height, size, `Altura esperada ${size}px em ${iconEntry.src}, obtida ${dims.height}px`);
}

// 3. Validar sw.js
assert(fs.existsSync(SW_PATH), "sw.js não encontrado");
const swCode = fs.readFileSync(SW_PATH, "utf8");
assert(/skipWaiting\s*\(/.test(swCode), "sw.js deve chamar skipWaiting()");
assert(/clients\.claim\s*\(/.test(swCode), "sw.js deve chamar clients.claim()");
assert(/no-cache/.test(swCode), "sw.js deve usar cache: 'no-cache'");
assert(/\.method\s*!==\s*["']GET["']/.test(swCode), "sw.js deve ignorar requisições non-GET");
assert(/origin\s*!==\s*(?:self\.)?location\.origin/.test(swCode), "sw.js deve ignorar requisições cross-origin");

// 4. Validar tags PWA, #installBanner/#btnInstallApp e registro SW em index.html
assert(/<meta\s+name="theme-color"\s+content="#be1945"/.test(html), "meta theme-color #be1945 ausente");
assert(/<link\s+rel="manifest"\s+href="manifest\.json"/.test(html), "link manifest.json ausente");
assert(/<link\s+rel="icon"\s+type="image\/png"\s+sizes="192x192"\s+href="assets\/icon-192\.png"/.test(html), "link icon 192x192 ausente");
assert(/<link\s+rel="apple-touch-icon"\s+href="assets\/icon-192\.png"/.test(html), "apple-touch-icon ausente");
assert(/<meta\s+name="apple-mobile-web-app-capable"\s+content="yes"/.test(html), "meta apple-mobile-web-app-capable ausente");
assert(/<meta\s+name="mobile-web-app-capable"\s+content="yes"/.test(html), "meta mobile-web-app-capable ausente");
assert(html.includes('id="installBanner"'), "#installBanner ausente em index.html");
assert(html.includes('id="btnInstallApp"'), "#btnInstallApp ausente em index.html");
assert(html.indexOf('id="nav"') < html.indexOf('id="installBanner"'), "#installBanner deve ficar abaixo de #nav");
assert(html.includes("beforeinstallprompt"), "Listener beforeinstallprompt ausente");
assert(html.includes("appinstalled"), "Listener appinstalled ausente");
assert(/serviceWorker\.register\(\s*["']\.\/sw\.js["']\s*,\s*\{\s*updateViaCache\s*:\s*["']none["']\s*\}\s*\)/.test(html), "Registro do sw.js com updateViaCache: 'none' ausente");

// 5. Testar em vm que initSync() com ?crianca=FAM-7K2M-9P4Q ativa mode==="child",
// limpa query string, chama /sync/pull e NÃO chama setTab("pa")
function sliceBetween(src, startMarker, endMarker) {
  const s = src.indexOf(startMarker);
  assert(s !== -1, `Marcador inicial não encontrado: ${startMarker}`);
  const e = src.indexOf(endMarker, s);
  assert(e !== -1, `Marcador final não encontrado: ${endMarker}`);
  return src.slice(s, e);
}

const mainScript = scriptBlocks[0];
const stateCode = sliceBetween(
  mainScript,
  "/* ============== ESTADO ============== */",
  "/* helpers — invariantes de la economía */"
);
const syncCode = sliceBetween(
  mainScript,
  "/* ============== SINCRONIZACIÓN FAMILIAR ============== */",
  "/* ======= CÁMARA: foto → texto → ejercicios ======= */"
);

function runChildInitTest(query) {
  const storage = new Map();
  const fetches = [];
  const tabs = [];
  const replaceCalls = [];
  const toasts = [];
  const elements = new Map();
  const makeEl = (id = "") => ({ id, style: {}, textContent: "", value: "", onclick: null });
  const $ = id => {
    if (!elements.has(id)) elements.set(id, makeEl(id));
    return elements.get(id);
  };
  const locationObj = {
    protocol: "https:",
    origin: "https://example.test",
    pathname: "/app-educacional/",
    search: query,
    hash: "",
    href: "https://example.test/app-educacional/" + query
  };
  const ctx = {
    BACKEND_URL: "https://backend.test",
    Date,
    URLSearchParams,
    localStorage: {
      getItem: k => (storage.has(k) ? storage.get(k) : null),
      setItem: (k, v) => storage.set(k, String(v))
    },
    location: locationObj,
    history: {
      replaceState(_st, _title, url) {
        replaceCalls.push(url);
        const qIdx = url.indexOf("?");
        locationObj.search = qIdx >= 0 ? url.slice(qIdx).split("#")[0] : "";
      }
    },
    navigator: {},
    document: { visibilityState: "visible", hidden: false, addEventListener() {} },
    crypto: require("crypto").webcrypto,
    setTimeout,
    clearTimeout,
    fetch: async (url, reqOpts) => {
      fetches.push({ url, opts: reqOpts });
      return { ok: true, status: 200, async json() { return { ok: true, updatedAt: 1234 }; } };
    },
    $,
    setTab(tab) { tabs.push(tab); },
    toast(msg) { toasts.push(msg); },
    renderWallet() {},
    renderShop() {},
    renderReport() {},
    renderAvatar() {}
  };
  vm.createContext(ctx);
  vm.runInContext(stateCode + "\n" + syncCode, ctx);
  ctx.initSync();
  return { ctx, fetches, tabs, replaceCalls, toasts, evalIn: c => vm.runInContext(c, ctx) };
}

(async () => {
  const res = runChildInitTest("?crianca=FAM-7K2M-9P4Q&keep=1");
  for (let i = 0; i < 10; i++) await Promise.resolve();
  const cfg = res.evalIn("syncCfg");
  assert.strictEqual(cfg.code, "FAM-7K2M-9P4Q", "Código da criança deve ser salvo");
  assert.strictEqual(cfg.mode, "child", "mode deve ser 'child'");
  assert.strictEqual(res.tabs.length, 0, "initSync com ?crianca NÃO deve chamar setTab('pa')");
  assert.strictEqual(res.replaceCalls.length, 1, "history.replaceState deve ser chamado");
  assert(!res.replaceCalls[0].includes("crianca="), "Query param ?crianca deve ser removido");
  assert(res.replaceCalls[0].includes("keep=1"), "Demais query params devem ser preservados");
  assert(res.fetches.some(f => f.url.endsWith("/sync/pull")), "initSync com ?crianca deve chamar /sync/pull");
  assert(res.toasts.includes("Conectado à família ☁️"), "Deve exibir toast de conexão à família");
  console.log("OK");
})().catch(err => {
  console.error(err);
  process.exit(1);
});
