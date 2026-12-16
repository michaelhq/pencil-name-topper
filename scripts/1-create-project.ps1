# Pencil Name Topper - Projektdateien anlegen
# Aufruf (PowerShell):
#   powershell -ExecutionPolicy Bypass -File .\1-create-project.ps1
#   powershell -ExecutionPolicy Bypass -File .\1-create-project.ps1 -Path D:\anderer\Ordner
# Schreibt alle Dateien (UTF-8 ohne BOM, LF-Zeilenenden). Bestehende Dateien werden ueberschrieben.
param(
    [string]$Path = 'D:\DataGitHub\pencil-name-topper'
)
$ErrorActionPreference = 'Stop'
$utf8 = New-Object System.Text.UTF8Encoding $false

if (-not (Test-Path $Path)) { New-Item -ItemType Directory -Path $Path | Out-Null }
$Path = (Resolve-Path $Path).Path
Write-Host "Zielordner: $Path"

function Write-ProjectFile([string]$Rel, [string]$Content) {
    $full = Join-Path $Path ($Rel -replace '/', [IO.Path]::DirectorySeparatorChar)
    $dir = Split-Path -Parent $full
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    $text = ($Content -replace "`r`n", "`n") + "`n"
    [IO.File]::WriteAllText($full, $text, $utf8)
    Write-Host "  $Rel"
}

Write-ProjectFile '.gitattributes' @'
* text=auto eol=lf
*.wasm binary
*.ttf binary
*.3mf binary
*.stl binary
'@

Write-ProjectFile '.github/workflows/pages.yml' @'
name: Deploy GitHub Pages

on:
  push:
    branches: [main]
  workflow_dispatch:

permissions:
  contents: read
  pages: write
  id-token: write

concurrency:
  group: pages
  cancel-in-progress: true

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-node@v4
        with:
          node-version: 22
      - name: OpenSCAD-Engine und Fonts holen
        run: bash scripts/fetch-engine.sh
      - name: Site zusammenstellen
        run: |
          mkdir _site
          cp -r index.html app.js config.js worker.js style.css model.scad engine _site/
      - uses: actions/upload-pages-artifact@v3
        with:
          path: _site

  deploy:
    needs: build
    runs-on: ubuntu-latest
    environment:
      name: github-pages
      url: ${{ steps.deployment.outputs.page_url }}
    steps:
      - id: deployment
        uses: actions/deploy-pages@v4
'@

Write-ProjectFile '.gitignore' @'
engine/
_site/
'@

Write-ProjectFile 'README.md' @'
# Pencil Name Topper

Parametrischer Generator für Namens-Aufsätze für Bleistifte, als statische Web-App auf GitHub Pages.
OpenSCAD läuft als WebAssembly im Browser, es braucht keinen Server.

- Vorschau in 3D, Parameter im Formular, teilbare Links (Parameter im URL-Hash)
- Download als **3MF** mit zwei Teilen (Basis, Buchstaben) und Extruderzuordnung für PrusaSlicer (Multi-Material)
- Download als **STL** (beide Teile in einer Datei)

## Dateien
| Datei | Zweck |
|---|---|
| `model.scad` | Das Modell. Parameter mit Customizer-Kommentaren; der versteckte Parameter `part` wählt das Teil. |
| `config.js` | Titel, Dateiname, Teile mit Farbparameter und Standard-Extruder |
| `index.html`, `app.js`, `style.css` | Oberfläche, Vorschau (three.js), STL- und 3MF-Export |
| `worker.js` | Lädt die Engine und rendert mit `-D name=wert` (Backend Manifold) |
| `scripts/fetch-engine.sh` | Holt OpenSCAD-WASM 2025.03.25 (npm-Paket `openscad-playground`) und die Schriften (für GitHub Actions) |
| `scripts/fetch-engine.ps1` | Dasselbe für Windows, für lokale Tests |
| `.github/workflows/pages.yml` | Baut und veröffentlicht bei jedem Push auf `main` |

Die Engine (`engine/`) liegt nicht im Repo; der Workflow lädt sie beim Build.

## Schriften
Liberation Sans, Noto Sans (aus dem OpenSCAD Playground) und Comic Neue (Google Fonts, SIL Open Font License 1.1).
Weitere Schriften: TTF in `scripts/fetch-engine.sh` ergänzen und in `model.scad` ins Dropdown `font_family` aufnehmen.

## Lokal testen
Unter Windows in PowerShell:

    powershell -ExecutionPolicy Bypass -File .\scripts\fetch-engine.ps1
    python -m http.server 8000

Dann http://localhost:8000 öffnen.

## Lizenzen
- OpenSCAD (WebAssembly-Build): GPL-2.0-or-later
- Comic Neue: SIL Open Font License 1.1 (`engine/fonts/OFL-ComicNeue.txt`)
'@

Write-ProjectFile 'app.js' @'
import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { STLLoader } from "three/addons/loaders/STLLoader.js";
import { zipSync, strToU8 } from "fflate";
import config from "./config.js";

const $ = (id) => document.getElementById(id);
const form = $("params"), statusEl = $("status"), logEl = $("log");
const btnRender = $("render"), btn3mf = $("dl3mf"), btnStl = $("dlstl"), btnReset = $("reset"), chkAuto = $("auto");
document.title = config.title;
$("title").textContent = config.title;

// ---------- Worker-RPC ----------
const worker = new Worker(new URL("./worker.js", import.meta.url), { type: "module" });
let seq = 0;
const pending = new Map();
worker.onmessage = ({ data }) => { pending.get(data.id)?.(data); pending.delete(data.id); };
const call = (msg) => new Promise((res) => { const id = ++seq; pending.set(id, res); worker.postMessage({ ...msg, id }); });

// ---------- Viewer ----------
const viewerEl = $("viewer");
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(window.devicePixelRatio);
viewerEl.appendChild(renderer.domElement);
const scene = new THREE.Scene();
scene.background = new THREE.Color(0xeef0f3);
const camera = new THREE.PerspectiveCamera(40, 1, 0.1, 10000);
camera.up.set(0, 0, 1);                       // OpenSCAD: Z nach oben
camera.position.set(80, -120, 100);
const controls = new OrbitControls(camera, renderer.domElement);
scene.add(new THREE.HemisphereLight(0xffffff, 0x8888aa, 1.2));
const sun = new THREE.DirectionalLight(0xffffff, 1.6);
sun.position.set(1, -1.5, 2);
scene.add(sun);
const grid = new THREE.GridHelper(200, 20, 0xaaaaaa, 0xd0d0d0);
grid.rotation.x = Math.PI / 2;
scene.add(grid);
const group = new THREE.Group();
scene.add(group);
let fitRadius = 0;

function resize() {
  const w = viewerEl.clientWidth, h = viewerEl.clientHeight;
  renderer.setSize(w, h);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
new ResizeObserver(resize).observe(viewerEl);
renderer.setAnimationLoop(() => { controls.update(); renderer.render(scene, camera); });

function showParts(results, vals) {
  for (const m of [...group.children]) { group.remove(m); m.geometry.dispose(); m.material.dispose(); }
  const loader = new STLLoader();
  for (const r of results) {
    const geo = loader.parse(r.stl);
    geo.computeVertexNormals();
    const color = /^#[0-9a-f]{6}$/i.test(vals[r.part.colorParam]) ? vals[r.part.colorParam] : "#f2a33a";
    group.add(new THREE.Mesh(geo, new THREE.MeshStandardMaterial({ color, roughness: 0.6, metalness: 0.05 })));
  }
  const box = new THREE.Box3().setFromObject(group);
  const sphere = box.getBoundingSphere(new THREE.Sphere());
  // Kamera nur neu ausrichten, wenn sich die Modellgroesse deutlich aendert
  if (!fitRadius || sphere.radius > fitRadius * 1.25 || sphere.radius < fitRadius * 0.6) {
    fitCamera(sphere);
    fitRadius = sphere.radius;
  }
}

function fitCamera({ center, radius }) {
  controls.target.copy(center);
  const d = radius / Math.sin((camera.fov * Math.PI) / 360) * 1.1;
  camera.position.copy(center).add(new THREE.Vector3(0.45, -0.75, 0.6).normalize().multiplyScalar(d));
  camera.near = d / 100; camera.far = d * 100;
  camera.updateProjectionMatrix();
}

// ---------- Formular aus Customizer-Parametern ----------
let params = [], lastResults = null, lastValues = null;

function readHash() {
  try { return JSON.parse(decodeURIComponent(location.hash.slice(1)) || "{}"); } catch { return {}; }
}

const prettify = (name) => name.replace(/_/g, " ").replace(/^./, (c) => c.toUpperCase());

function buildForm(list, overrides) {
  form.innerHTML = "";
  const groups = new Map();
  const groupFor = (name) => {
    if (!groups.has(name)) {
      const fs = document.createElement("fieldset");
      fs.innerHTML = "<legend></legend>";
      fs.querySelector("legend").textContent = name;
      form.appendChild(fs);
      groups.set(name, fs);
    }
    return groups.get(name);
  };
  for (const p of list) {
    groupFor(p.group).appendChild(field(p, p.name in overrides ? overrides[p.name] : p.initial));
  }
  // Extruderzuordnung fuer 3MF (kein OpenSCAD-Parameter)
  const fs = groupFor("Multi-Material (3MF)");
  for (const part of config.parts) {
    const key = `extruder_${part.id}`;
    const p = {
      name: key, caption: `Extruder ${part.label}`, initial: part.extruder, type: "number", internal: true,
      options: Array.from({ length: config.maxExtruders }, (_, i) => ({ name: String(i + 1), value: i + 1 })),
    };
    fs.appendChild(field(p, key in overrides ? overrides[key] : part.extruder));
  }
}

function field(p, value) {
  const wrap = document.createElement("div");
  wrap.className = "field";
  const label = document.createElement("label");
  label.textContent = p.caption || prettify(p.name);
  label.title = p.name;
  wrap.appendChild(label);
  const row = document.createElement("div");
  row.className = "row";
  wrap.appendChild(row);
  let input;

  if (p.options) {
    input = document.createElement("select");
    for (const o of p.options) {
      const opt = document.createElement("option");
      opt.value = JSON.stringify(o.value);
      opt.textContent = o.name;
      input.appendChild(opt);
    }
    input.value = JSON.stringify(value);
    input.getValue = () => JSON.parse(input.value);
  } else if (p.type === "boolean") {
    input = document.createElement("input");
    input.type = "checkbox";
    input.checked = !!value;
    input.getValue = () => input.checked;
  } else if (p.type === "string" && /^#[0-9a-f]{6}$/i.test(p.initial)) {
    input = document.createElement("input");
    input.type = "color";
    input.value = String(value).toLowerCase();
    input.getValue = () => input.value.toUpperCase();
  } else if (p.type === "number" && Array.isArray(p.initial)) {
    input = document.createElement("input");
    input.type = "text";
    input.value = JSON.stringify(value);
    input.getValue = () => { try { return JSON.parse(input.value); } catch { return p.initial; } };
  } else if (p.type === "number") {
    input = document.createElement("input");
    input.type = "number";
    input.step = p.step != null ? p.step : "any";
    if (p.min != null) input.min = p.min;
    if (p.max != null) input.max = p.max;
    input.value = value;
    input.getValue = () => (input.value === "" ? p.initial : Number(input.value));
    if (p.min != null && p.max != null) {
      const range = document.createElement("input");
      range.type = "range";
      range.min = p.min; range.max = p.max; range.step = input.step; range.value = value;
      range.addEventListener("input", () => { input.value = range.value; changed(); });
      input.addEventListener("input", () => { range.value = input.value; });
      row.appendChild(range);
    }
  } else {
    input = document.createElement("input");
    input.type = "text";
    if (p.maxLength) input.maxLength = p.maxLength;
    input.value = value;
    input.getValue = () => input.value;
  }
  input.name = p.name;
  input.dataset.internal = p.internal ? "1" : "";
  input.addEventListener(input.type === "text" || input.type === "number" ? "input" : "change",
    p.internal ? saveHash : changed);
  row.appendChild(input);
  return wrap;
}

// Alle Formularwerte; internal=true liefert nur die Generator-Einstellungen
function values(internal = false) {
  const v = {};
  for (const el of form.elements) if (el.getValue && !!el.dataset.internal === internal) v[el.name] = el.getValue();
  return v;
}

function changedValues() {
  const v = { ...values(), ...values(true) }, diff = {};
  for (const p of params) if (JSON.stringify(v[p.name]) !== JSON.stringify(p.initial)) diff[p.name] = v[p.name];
  for (const part of config.parts) {
    const k = `extruder_${part.id}`;
    if (v[k] !== part.extruder) diff[k] = v[k];
  }
  return diff;
}

function saveHash() {
  const d = changedValues();
  history.replaceState(null, "", Object.keys(d).length ? "#" + encodeURIComponent(JSON.stringify(d)) : location.pathname);
}

// ---------- Rendern (immer nur ein Lauf, letzter Stand gewinnt) ----------
let busy = false, again = false, timer = null;

function changed() {
  saveHash();
  btn3mf.disabled = btnStl.disabled = true;
  if (chkAuto.checked) { clearTimeout(timer); timer = setTimeout(render, 500); }
}

async function render() {
  if (busy) { again = true; return; }
  busy = true; again = false;
  btnRender.disabled = true;
  setStatus("Generiere …");
  const vals = values();
  const t0 = performance.now();
  const results = [], logs = [];
  let error = null;
  for (const part of config.parts) {
    const res = await call({ type: "render", values: { ...vals, [config.partParam]: part.id } });
    if (!res.ok) { error = res.error; break; }
    logs.push(`--- ${part.label} ---`, ...res.log);
    results.push({ part, stl: res.stl });
  }
  if (!error) {
    lastResults = results;
    lastValues = vals;
    showParts(results, vals);
    logEl.textContent = logs.join("\n");
    const warn = logs.filter((l) => /^WARNING/.test(l));
    setStatus(`Fertig in ${((performance.now() - t0) / 1000).toFixed(1)} s` + (warn.length ? ` – ${warn.length} Warnung(en), siehe Log` : ""));
    btn3mf.disabled = btnStl.disabled = false;
  } else {
    logEl.textContent = error;
    setStatus(error.split("\n").find((l) => /ERROR|Fehler/.test(l)) || error, true);
  }
  busy = false;
  btnRender.disabled = false;
  if (again) render();
}

function setStatus(text, error = false) {
  statusEl.textContent = text;
  statusEl.className = error ? "error" : "";
}

// ---------- Export ----------
function baseName() {
  const parts = config.nameParams.map((n) => lastValues?.[n]).filter((v) => v !== undefined && v !== "");
  const suffix = parts.map(String).join("_").replace(/[^\p{L}\p{N}.-]+/gu, "-").slice(0, 60);
  return config.fileName + (suffix ? "_" + suffix : "");
}

function save(data, name, type) {
  const a = document.createElement("a");
  a.href = URL.createObjectURL(new Blob([data], { type }));
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}

// Binaere STL-Dateien zu einer zusammenfuegen
function mergeStl(buffers) {
  const counts = buffers.map((b) => new DataView(b).getUint32(80, true));
  const total = counts.reduce((a, b) => a + b, 0);
  const out = new Uint8Array(84 + total * 50);
  out.set(strToU8(`${config.title} - generated with OpenSCAD`.padEnd(80).slice(0, 80)), 0);
  new DataView(out.buffer).setUint32(80, total, true);
  let off = 84;
  buffers.forEach((b, i) => { out.set(new Uint8Array(b, 84, counts[i] * 50), off); off += counts[i] * 50; });
  return out;
}

// Binaere STL -> indizierte Dreiecke (Eckpunkte je Teil zusammengefasst)
function stlToIndexed(buffer) {
  const dv = new DataView(buffer);
  const n = dv.getUint32(80, true);
  const map = new Map(), verts = [], tris = new Uint32Array(n * 3);
  for (let t = 0; t < n; t++) {
    const base = 84 + t * 50 + 12;
    for (let k = 0; k < 3; k++) {
      const o = base + k * 12;
      const x = dv.getFloat32(o, true), y = dv.getFloat32(o + 4, true), z = dv.getFloat32(o + 8, true);
      const key = `${x},${y},${z}`;
      let idx = map.get(key);
      if (idx === undefined) { idx = verts.length / 3; map.set(key, idx); verts.push(x, y, z); }
      tris[t * 3 + k] = idx;
    }
  }
  return { verts, tris };
}

const xmlEsc = (s) => String(s).replace(/[<>&"]/g, (c) => ({ "<": "&lt;", ">": "&gt;", "&": "&amp;", '"': "&quot;" }[c]));
const num = (v) => String(Math.round(v * 1e5) / 1e5);

// 3MF mit einem Objekt aus mehreren Teilen; Extruder je Teil in Metadata/Slic3r_PE_model.config
// (Format gemaess PrusaSlicer 2.9, src/libslic3r/Format/3mf.cpp)
function build3mf(results, extruders) {
  const meshes = results.map((r) => stlToIndexed(r.stl));
  // Modell so verschieben, dass es bei x=0, y=0, z=0 beginnt
  const min = [Infinity, Infinity, Infinity];
  for (const m of meshes) for (let i = 0; i < m.verts.length; i++) min[i % 3] = Math.min(min[i % 3], m.verts[i]);

  const v = [], t = [], ranges = [];
  let vOff = 0, tOff = 0;
  for (const m of meshes) {
    for (let i = 0; i < m.verts.length; i += 3) {
      v.push(`<vertex x="${num(m.verts[i] - min[0])}" y="${num(m.verts[i + 1] - min[1])}" z="${num(m.verts[i + 2] - min[2])}"/>`);
    }
    for (let i = 0; i < m.tris.length; i += 3) {
      t.push(`<triangle v1="${m.tris[i] + vOff}" v2="${m.tris[i + 1] + vOff}" v3="${m.tris[i + 2] + vOff}"/>`);
    }
    const nt = m.tris.length / 3;
    ranges.push([tOff, tOff + nt - 1]);
    tOff += nt;
    vOff += m.verts.length / 3;
  }

  const name = xmlEsc(baseName());
  const model =
`<?xml version="1.0" encoding="UTF-8"?>
<model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">
 <metadata name="Title">${name}</metadata>
 <metadata name="Application">${xmlEsc(config.title)} (OpenSCAD web generator)</metadata>
 <resources>
  <object id="1" name="${name}" type="model">
   <mesh>
    <vertices>
${v.join("\n")}
    </vertices>
    <triangles>
${t.join("\n")}
    </triangles>
   </mesh>
  </object>
 </resources>
 <build>
  <item objectid="1"/>
 </build>
</model>
`;
  const volumes = results.map((r, i) =>
`  <volume firstid="${ranges[i][0]}" lastid="${ranges[i][1]}">
   <metadata type="volume" key="name" value="${xmlEsc(r.part.label)}"/>
   <metadata type="volume" key="extruder" value="${extruders[r.part.id]}"/>
  </volume>`).join("\n");
  const modelConfig =
`<?xml version="1.0" encoding="UTF-8"?>
<config>
 <object id="1" instances_count="1">
  <metadata type="object" key="name" value="${name}"/>
${volumes}
 </object>
</config>
`;
  const contentTypes =
`<?xml version="1.0" encoding="UTF-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
 <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
 <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/>
 <Default Extension="config" ContentType="text/xml"/>
</Types>
`;
  const rels =
`<?xml version="1.0" encoding="UTF-8"?>
<Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
 <Relationship Target="/3D/3dmodel.model" Id="rel-1" Type="http://schemas.microsoft.com/3dmanufacturing/2013/01/3dmodel"/>
</Relationships>
`;
  return zipSync({
    "[Content_Types].xml": strToU8(contentTypes),
    "_rels/.rels": strToU8(rels),
    "3D/3dmodel.model": strToU8(model),
    "Metadata/Slic3r_PE_model.config": strToU8(modelConfig),
  }, { level: 6 });
}

btn3mf.onclick = () => {
  if (!lastResults) return;
  const ints = values(true);
  const extruders = Object.fromEntries(config.parts.map((p) => [p.id, ints[`extruder_${p.id}`] ?? p.extruder]));
  save(build3mf(lastResults, extruders), baseName() + ".3mf", "model/3mf");
};
btnStl.onclick = () => {
  if (!lastResults) return;
  save(mergeStl(lastResults.map((r) => r.stl)), baseName() + ".stl", "model/stl");
};
btnRender.onclick = render;
btnReset.onclick = () => { fitRadius = 0; history.replaceState(null, "", location.pathname); buildForm(params, {}); render(); };

// ---------- Start ----------
(async () => {
  setStatus("Lade OpenSCAD-Engine (ca. 10 MB) …");
  const res = await call({ type: "params" });
  if (!res.ok) { setStatus(res.error, true); form.innerHTML = ""; return; }
  params = res.params.parameters.filter((p) => p.name !== config.partParam);
  buildForm(params, readHash());
  btnRender.disabled = false;
  render();
})();
'@

Write-ProjectFile 'config.js' @'
// Einstellungen des Generators (unabhaengig vom OpenSCAD-Modell)
export default {
  title: "Pencil Name Topper",
  // Basis fuer Dateinamen; ergaenzt um die Werte aus nameParams
  fileName: "pencil-name-topper",
  nameParams: ["text_string"],
  // Versteckter Parameter in model.scad, ueber den einzelne Teile gerendert werden
  partParam: "part",
  // Teile fuer Vorschau, STL und 3MF (Reihenfolge = Reihenfolge in PrusaSlicer)
  parts: [
    { id: "base",    label: "Basis",      colorParam: "base_color",    extruder: 1 },
    { id: "letters", label: "Buchstaben", colorParam: "letters_color", extruder: 2 },
  ],
  maxExtruders: 5,
};
'@

Write-ProjectFile 'index.html' @'
<!DOCTYPE html>
<html lang="de">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Pencil Name Topper</title>
  <link rel="stylesheet" href="style.css">
  <script type="importmap">
    {
      "imports": {
        "three": "https://cdn.jsdelivr.net/npm/three@0.170.0/build/three.module.js",
        "three/addons/": "https://cdn.jsdelivr.net/npm/three@0.170.0/examples/jsm/",
        "fflate": "https://cdn.jsdelivr.net/npm/fflate@0.8.2/esm/browser.js"
      }
    }
  </script>
</head>
<body>
  <aside id="panel">
    <h1 id="title">Pencil Name Topper</h1>
    <p class="hint">Parameter anpassen, Vorschau prüfen, als 3MF (Multi-Material, PrusaSlicer) oder STL herunterladen.</p>
    <form id="params"><p class="hint">Engine wird geladen …</p></form>
    <div class="actions">
      <button id="render" type="button" disabled>Generieren</button>
      <button id="dl3mf" type="button" disabled>3MF herunterladen</button>
      <button id="dlstl" type="button" disabled>STL herunterladen</button>
      <button id="reset" type="button">Zurücksetzen</button>
    </div>
    <label class="auto"><input id="auto" type="checkbox" checked> Automatisch neu generieren</label>
    <div id="status"></div>
    <details id="logbox"><summary>OpenSCAD-Log</summary><pre id="log"></pre></details>
    <footer>Läuft vollständig im Browser mit <a href="https://github.com/openscad/openscad-playground">OpenSCAD (WebAssembly)</a>. Quellcode: <a href="model.scad">model.scad</a></footer>
  </aside>
  <main id="viewer"></main>
  <script type="module" src="app.js"></script>
</body>
</html>
'@

Write-ProjectFile 'model.scad' @'
/*[Name Settings]*/
text_string      = "Mickey";
font_family      = "Comic Neue"; // [Comic Neue, Liberation Sans, Noto Sans]
font_style       = "Bold"; // [Default, Regular, Bold, Italic, Bold Italic, Light, Light Italic]
letter_height    = 12;   // Height (size) of the text, mm
letter_thickness = 1.4;  // Height of the raised text on top, mm
base_height      = 12;   // Height (size) of the base, mm
outline_margin   = 2.3;    // How far the outline expands beyond the text, mm

/*[Hole Settings]*/
hole_orientation = "FRONTBACK";   // ["FRONTBACK", "TOPBOTTOM"]
hole_diameter    = 7.8;           // mm
hole_length      = 150;           // mm (≥ base_height when TOPBOTTOM; ≥ name depth when FRONTBACK)
hole_x           = 21;            // Adjust for TOPBOTTOM hole, mm
hole_y           = 4;             // Adjust for FRONTBACK hole, mm
hole_z           = base_height / 2; // mm

/*[Color]*/
base_color    = "#1B40D1";   // color of the outline/base
letters_color = "#FFFFFF";  // color of the raised letters

/*[Direction/Aligment]*/
rtl          = false;
text_halign  = rtl ? "right" : "left";

/*[Hidden]*/
// Wird vom Web-Generator gesetzt: "all", "base" oder "letters"
part = "all";
font_name = font_style == "Default"
    ? font_family
    : str(font_family, ":style=", font_style);

module base_with_tunnel() {
    difference() {
            linear_extrude(height = base_height)
            offset(delta = outline_margin)
                text(
                    text_string,
                    size   = letter_height,
                    font   = font_name,
                    halign = text_halign,
                    valign = "baseline"
                );

        // ────────────────────────────────────────────────────────
        // Tunnel cylinder
        //    – FRONTBACK: cuts front/back faces, axis = X:
        //    – TOPBOTTOM: cuts top/bottom faces, axis = Y:
        // ────────────────────────────────────────────────────────
        if (hole_orientation == "FRONTBACK") {
            translate([ 0, hole_y, hole_z ])
                rotate([ 0, 90, 0 ])
                    cylinder(
                        d      = hole_diameter,
                        h      = hole_length,
                        center = true,
                        $fn    = 100
                    );
        }
        else if (hole_orientation == "TOPBOTTOM") {
            translate([ hole_x, 0, hole_z ])
                rotate([ 90, 0, 0 ])
                    cylinder(
                        d      = hole_diameter,
                        h      = hole_length,
                        center = true,
                        $fn    = 100
                    );
        }
        else {
            echo("Error: hole_orientation must be \"FRONTBACK\" or \"TOPBOTTOM\".");
        }
    }
}

module raised_letters() {
    translate([ 0, 0, base_height ])
        linear_extrude(height = letter_thickness)
            text(
                text_string,
                size   = letter_height,
                font   = font_name,
                halign = text_halign,
                valign = "baseline"
            );
}

module name_topper() {
    if (part == "all" || part == "base")    color(base_color)    base_with_tunnel();
    if (part == "all" || part == "letters") color(letters_color) raised_letters();
}

name_topper();
'@

Write-ProjectFile 'scripts/fetch-engine.ps1' @'
# Holt die OpenSCAD-WASM-Engine (2025.03.25, Manifold-Backend) und die Schriften nach .\engine
# Windows-Gegenstueck zu fetch-engine.sh, nur fuer lokale Tests (engine\ ist nicht im Git-Repo).
# Benoetigt: Windows 10/11 (tar.exe ist enthalten), PowerShell 5.1 oder 7.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Set-Location (Split-Path -Parent $PSScriptRoot)

$Version = '2.4.0'
$Fonts = @('fonts.conf', 'LICENSE', 'AUTHORS',
    'LiberationSans-Regular.ttf', 'LiberationSans-Bold.ttf', 'LiberationSans-Italic.ttf', 'LiberationSans-BoldItalic.ttf',
    'NotoSans-Regular.ttf', 'NotoSans-Bold.ttf', 'NotoSans-Italic.ttf')
$ComicNeue = @('Regular', 'Bold', 'Italic', 'BoldItalic', 'Light', 'LightItalic')
$GF = 'https://raw.githubusercontent.com/google/fonts/main/ofl'

$tmp = Join-Path ([IO.Path]::GetTempPath()) ("scad-engine-" + [Guid]::NewGuid())
New-Item -ItemType Directory -Path $tmp | Out-Null
try {
    Write-Host "Lade openscad-playground $Version ..."
    $tgz = Join-Path $tmp 'pkg.tgz'
    Invoke-WebRequest -UseBasicParsing -Uri "https://registry.npmjs.org/openscad-playground/-/openscad-playground-$Version.tgz" -OutFile $tgz
    tar -xzf $tgz -C $tmp
    if ($LASTEXITCODE -ne 0) { throw 'tar konnte das Paket nicht entpacken.' }

    if (Test-Path engine) { Remove-Item engine -Recurse -Force }
    New-Item -ItemType Directory -Path 'engine\fonts' | Out-Null
    Copy-Item "$tmp\package\dist\wasm\openscad.js", "$tmp\package\dist\wasm\openscad.wasm" engine\

    Expand-Archive -Path "$tmp\package\dist\libraries\fonts.zip" -DestinationPath "$tmp\fonts" -Force
    foreach ($f in $Fonts) { Copy-Item "$tmp\fonts\$f" engine\fonts\ }

    Write-Host 'Lade Comic Neue (Google Fonts) ...'
    foreach ($s in $ComicNeue) {
        Invoke-WebRequest -UseBasicParsing -Uri "$GF/comicneue/ComicNeue-$s.ttf" -OutFile "engine\fonts\ComicNeue-$s.ttf"
    }
    Invoke-WebRequest -UseBasicParsing -Uri "$GF/comicneue/OFL.txt" -OutFile 'engine\fonts\OFL-ComicNeue.txt'

    # Liste der Fonts fuer den Worker
    $list = @(Get-ChildItem engine\fonts -File | Where-Object { $_.Extension -in '.ttf', '.otf', '.conf' } |
        Sort-Object Name | ForEach-Object { $_.Name })
    $json = ConvertTo-Json -InputObject $list -Compress
    [IO.File]::WriteAllText((Join-Path (Get-Location) 'engine\fonts\list.json'), $json, (New-Object Text.UTF8Encoding $false))

    $size = (Get-ChildItem engine -Recurse -File | Measure-Object Length -Sum).Sum / 1MB
    Write-Host ("Engine bereit: {0:N1} MB in .\engine" -f $size)
}
finally {
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
}
'@

Write-ProjectFile 'scripts/fetch-engine.sh' @'
#!/usr/bin/env bash
# Holt die OpenSCAD-WASM-Engine (2025.03.25, Manifold-Backend) und eine Schriftauswahl nach ./engine
# Quelle: npm-Paket openscad-playground (GPL-2.0-or-later)
set -euo pipefail
cd "$(dirname "$0")/.."
VERSION="2.4.0"
FONTS="fonts.conf LICENSE AUTHORS LiberationSans-Regular.ttf LiberationSans-Bold.ttf LiberationSans-Italic.ttf LiberationSans-BoldItalic.ttf NotoSans-Regular.ttf NotoSans-Bold.ttf NotoSans-Italic.ttf"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
( cd "$TMP" && npm pack "openscad-playground@$VERSION" --silent >/dev/null && tar xzf openscad-playground-*.tgz )

rm -rf engine && mkdir -p engine/fonts
cp "$TMP/package/dist/wasm/openscad.js" "$TMP/package/dist/wasm/openscad.wasm" engine/
unzip -oq "$TMP/package/dist/libraries/fonts.zip" $FONTS -d engine/fonts

# Zusaetzliche Google Fonts (SIL Open Font License 1.1), statische TTF aus github.com/google/fonts
GF="https://raw.githubusercontent.com/google/fonts/main/ofl"
for f in Regular Bold Italic BoldItalic Light LightItalic; do
  curl -sSfL -o "engine/fonts/ComicNeue-$f.ttf" "$GF/comicneue/ComicNeue-$f.ttf"
done
curl -sSfL -o engine/fonts/OFL-ComicNeue.txt "$GF/comicneue/OFL.txt"

# Liste der Fonts fuer den Worker
( cd engine/fonts && ls -1 | grep -E '\.(ttf|otf|conf)$' | node -e 'const l=require("fs").readFileSync(0,"utf8").trim().split("\n");console.log(JSON.stringify(l))' > list.json )
echo "Engine bereit:"; du -sh engine
'@

Write-ProjectFile 'style.css' @'
* { box-sizing: border-box; }
html, body { margin: 0; height: 100%; font: 14px/1.4 system-ui, sans-serif; color: #222; }
body { display: flex; }
#panel { width: 340px; min-width: 300px; height: 100%; overflow-y: auto; padding: 16px; background: #f6f7f9; border-right: 1px solid #ddd; }
#viewer { flex: 1; position: relative; min-width: 0; }
h1 { font-size: 18px; margin: 0 0 4px; }
.hint { color: #666; margin: 0 0 12px; }
fieldset { border: 1px solid #ddd; border-radius: 6px; margin: 0 0 12px; padding: 8px 10px; background: #fff; }
legend { font-weight: 600; padding: 0 4px; }
.field { margin: 6px 0 10px; }
.field > label { display: block; font-weight: 500; margin-bottom: 3px; }
.field .row { display: flex; gap: 8px; align-items: center; }
.field input[type=range] { flex: 1; }
.field input[type=number] { width: 80px; }
.field input[type=text], .field select { width: 100%; padding: 4px; }
.actions { display: flex; flex-wrap: wrap; gap: 6px; margin: 8px 0; }
button { padding: 6px 12px; border: 1px solid #888; border-radius: 4px; background: #fff; cursor: pointer; }
button:disabled { opacity: .5; cursor: default; }
#render { background: #1f6feb; color: #fff; border-color: #1f6feb; }
.auto { display: block; margin: 4px 0 8px; color: #444; }
#status { min-height: 20px; margin: 6px 0; }
#status.error { color: #b00020; white-space: pre-wrap; }
#log { max-height: 220px; overflow: auto; font-size: 11px; background: #fff; border: 1px solid #ddd; padding: 6px; white-space: pre-wrap; }
footer { margin-top: 16px; font-size: 12px; color: #777; }
@media (max-width: 760px) {
  body { flex-direction: column-reverse; }
  #panel { width: 100%; height: auto; border-right: 0; border-top: 1px solid #ddd; }
  #viewer { height: 50vh; flex: none; }
}
'@

Write-ProjectFile 'worker.js' @'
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
'@

Write-Host ''
Write-Host 'Fertig. Naechste Schritte:'
Write-Host "  cd `"$Path`""
Write-Host '  powershell -ExecutionPolicy Bypass -File .\scripts\fetch-engine.ps1   # Engine fuer lokalen Test'
Write-Host '  python -m http.server 8000                                           # dann http://localhost:8000'
