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
