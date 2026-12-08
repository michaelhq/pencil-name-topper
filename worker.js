// Web worker: loads the OpenSCAD WASM engine once and renders model.scad
// with the given parameters (-D name=value) to a binary STL.
// Fonts are loaded on demand: only the files of the selected font family (plus a fallback font).
import OpenSCAD from "./engine/openscad.js";

const MODEL = "./model.scad";
const ENGINE_ARGS = ["--enable=textmetrics"];
let ready;              // promise for one-time initialisation
let wasmModule;         // compiled WebAssembly.Module (instantiated anew for each run)
let fontList;           // { base: [...], families: { name: { style: file } } }
const fontCache = new Map(); // file name -> Promise<Uint8Array>
let source = "";        // contents of model.scad

async function fetchBytes(url) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(`${url}: HTTP ${r.status}`);
  return new Uint8Array(await r.arrayBuffer());
}

function fontFile(name) {
  if (!fontCache.has(name)) fontCache.set(name, fetchBytes(`./engine/fonts/${name}`));
  return fontCache.get(name);
}

async function fontsFor(family) {
  const files = [...new Set([...fontList.base, ...Object.values(fontList.families[family] || {})])];
  return Promise.all(files.map(async (n) => [n, await fontFile(n)]));
}

async function init() {
  const wasmUrl = new URL("./engine/openscad.wasm", import.meta.url);
  try {
    wasmModule = await WebAssembly.compileStreaming(fetch(wasmUrl));
  } catch {
    wasmModule = await WebAssembly.compile(await fetchBytes(wasmUrl));
  }
  fontList = await (await fetch("./engine/fonts/list.json")).json();
  const r = await fetch(MODEL, { cache: "no-cache" });
  if (!r.ok) throw new Error(`${MODEL}: HTTP ${r.status}`);
  source = await r.text();
}

// callMain cannot be called twice -> fresh instance per run
async function run(args, outPath, fonts) {
  const log = [];
  const inst = await OpenSCAD({
    noInitialRun: true,
    instantiateWasm: (imports, receive) => {
      WebAssembly.instantiate(wasmModule, imports).then((i) => receive(i, wasmModule));
      return {};
    },
    print: (s) => log.push(s),
    printErr: (s) => log.push(s),
  });
  inst.FS.mkdir("/fonts");
  for (const [name, data] of fonts) inst.FS.writeFile(`/fonts/${name}`, data);
  inst.FS.chdir("/");
  inst.FS.writeFile("/model.scad", source);

  let code;
  try {
    code = inst.callMain(["/model.scad", ...ENGINE_ARGS, ...args, "-o", outPath]);
  } catch (e) {
    throw new Error(`OpenSCAD aborted: ${e}\n${log.join("\n")}`);
  }
  let out = null;
  try { out = inst.FS.readFile(outPath); } catch { /* no output */ }
  if (code !== 0 || !out || out.length === 0) {
    throw new Error(`OpenSCAD error (code ${code})\n${log.join("\n")}`);
  }
  return { out, log };
}

// value in OpenSCAD syntax for -D
function toScad(v) {
  if (Array.isArray(v)) return `[${v.map(toScad).join(",")}]`;
  if (typeof v === "string") return JSON.stringify(v);
  return String(v);
}

self.onmessage = async ({ data }) => {
  const { id, type } = data;
  try {
    ready ??= init();
    await ready;
    if (type === "params") {
      const { out } = await run(["--export-format=param"], "/params.json", await fontsFor(null));
      self.postMessage({ id, ok: true, params: JSON.parse(new TextDecoder().decode(out)), families: fontList.families });
    } else if (type === "render") {
      const defs = Object.entries(data.values).flatMap(([k, v]) => ["-D", `${k}=${toScad(v)}`]);
      const t0 = performance.now();
      const fonts = await fontsFor(data.fontFamily);
      const { out, log } = await run(["--backend=manifold", "--export-format=binstl", ...defs], "/out.stl", fonts);
      const buf = out.buffer.slice(out.byteOffset, out.byteOffset + out.byteLength);
      self.postMessage({ id, ok: true, stl: buf, log, ms: Math.round(performance.now() - t0) }, [buf]);
    }
  } catch (e) {
    self.postMessage({ id, ok: false, error: String(e.message || e) });
  }
};
