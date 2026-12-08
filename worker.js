// Web Worker: laedt die OpenSCAD-WASM-Engine einmal und rendert model.scad
// mit den uebergebenen Parametern (-D name=wert) zu einer binaeren STL.
import OpenSCAD from "./engine/openscad.js";

const MODEL = "./model.scad";
let ready;            // Promise fuer die einmalige Initialisierung
let wasmModule;      // kompiliertes WebAssembly.Module (wird pro Lauf neu instanziiert)
let fonts = [];      // [[name, Uint8Array], ...]
let source = "";     // Inhalt von model.scad

async function fetchBytes(url) {
  const r = await fetch(url);
  if (!r.ok) throw new Error(`${url}: HTTP ${r.status}`);
  return new Uint8Array(await r.arrayBuffer());
}

async function init() {
  const wasmUrl = new URL("./engine/openscad.wasm", import.meta.url);
  try {
    wasmModule = await WebAssembly.compileStreaming(fetch(wasmUrl));
  } catch {
    wasmModule = await WebAssembly.compile(await fetchBytes(wasmUrl));
  }
  const list = await (await fetch("./engine/fonts/list.json")).json();
  fonts = await Promise.all(list.map(async (n) => [n, await fetchBytes(`./engine/fonts/${n}`)]));
  const r = await fetch(MODEL, { cache: "no-cache" });
  if (!r.ok) throw new Error(`${MODEL}: HTTP ${r.status}`);
  source = await r.text();
}

// callMain ist nicht wiederholt aufrufbar -> pro Lauf eine frische Instanz
async function run(args, outPath) {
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
    code = inst.callMain(["/model.scad", ...args, "-o", outPath]);
  } catch (e) {
    throw new Error(`OpenSCAD abgebrochen: ${e}\n${log.join("\n")}`);
  }
  let out = null;
  try { out = inst.FS.readFile(outPath); } catch { /* keine Ausgabe */ }
  if (code !== 0 || !out || out.length === 0) {
    throw new Error(`OpenSCAD-Fehler (Code ${code})\n${log.join("\n")}`);
  }
  return { out, log };
}

// Wert in OpenSCAD-Syntax fuer -D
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
      const { out } = await run(["--export-format=param"], "/params.json");
      self.postMessage({ id, ok: true, params: JSON.parse(new TextDecoder().decode(out)) });
    } else if (type === "render") {
      const defs = Object.entries(data.values).flatMap(([k, v]) => ["-D", `${k}=${toScad(v)}`]);
      const t0 = performance.now();
      const { out, log } = await run(["--backend=manifold", "--export-format=binstl", ...defs], "/out.stl");
      const buf = out.buffer.slice(out.byteOffset, out.byteOffset + out.byteLength);
      self.postMessage({ id, ok: true, stl: buf, log, ms: Math.round(performance.now() - t0) }, [buf]);
    }
  } catch (e) {
    self.postMessage({ id, ok: false, error: String(e.message || e) });
  }
};
