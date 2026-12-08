import * as THREE from "three";
import { OrbitControls } from "three/addons/controls/OrbitControls.js";
import { STLLoader } from "three/addons/loaders/STLLoader.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import { zipSync, strToU8 } from "fflate";
import config from "./config.js";
import { setupPrusaButtons } from "./prusa.js";

const $ = (id) => document.getElementById(id);
const form = $("params"), statusEl = $("status"), logEl = $("log");
const btnRender = $("render"), btn3mf = $("dl3mf"), btnStl = $("dlstl"), btnReset = $("reset"), chkAuto = $("auto");
const exportButtons = [btn3mf, btnStl, $("easyprint"), $("prusaslicer")];
const setExportEnabled = (on) => { for (const b of exportButtons) b.disabled = !on; };
document.title = config.title;
$("title").textContent = config.title;
$("subtitle").textContent = config.subtitle;

// ---------- Theme (System / Light / Dark) ----------
const themeSel = $("theme");
const darkQuery = window.matchMedia("(prefers-color-scheme: dark)");
function storedTheme() { try { return localStorage.getItem("theme") || "system"; } catch { return "system"; } }
function applyTheme(t) {
  if (t === "light" || t === "dark") document.documentElement.dataset.theme = t;
  else delete document.documentElement.dataset.theme;
  try { localStorage.setItem("theme", t); } catch { /* storage unavailable */ }
  updateViewerColors();
}
themeSel.value = storedTheme();
themeSel.addEventListener("change", () => applyTheme(themeSel.value));
darkQuery.addEventListener("change", () => updateViewerColors());

// ---------- Resizable side panel ----------
const panel = $("panel"), resizer = $("resizer");
const PANEL_MIN = 300;
const panelMax = () => Math.max(PANEL_MIN, Math.round(window.innerWidth * 0.6));
function setPanelWidth(w, save = true) {
  w = Math.round(Math.min(panelMax(), Math.max(PANEL_MIN, w)));
  document.documentElement.style.setProperty("--panel-w", `${w}px`);
  resizer.setAttribute("aria-valuenow", String(w));
  if (save) { try { localStorage.setItem("panelWidth", String(w)); } catch { /* storage unavailable */ } }
}
// Start width: saved value, otherwise depending on the window size
setPanelWidth((() => {
  try { const w = Number(localStorage.getItem("panelWidth")); if (w) return w; } catch { /* storage unavailable */ }
  return window.innerWidth >= 1600 ? 520 : window.innerWidth >= 1100 ? 440 : 360;
})(), false);
resizer.setAttribute("aria-valuemin", String(PANEL_MIN));
resizer.addEventListener("pointerdown", (e) => {
  e.preventDefault();
  resizer.setPointerCapture(e.pointerId);
  document.body.classList.add("resizing");
  const move = (ev) => setPanelWidth(ev.clientX - panel.getBoundingClientRect().left);
  const up = () => {
    resizer.removeEventListener("pointermove", move);
    resizer.removeEventListener("pointerup", up);
    document.body.classList.remove("resizing");
  };
  resizer.addEventListener("pointermove", move);
  resizer.addEventListener("pointerup", up);
});
resizer.addEventListener("keydown", (e) => {
  const step = e.shiftKey ? 50 : 10;
  if (e.key === "ArrowLeft") setPanelWidth(panel.offsetWidth - step);
  else if (e.key === "ArrowRight") setPanelWidth(panel.offsetWidth + step);
  else return;
  e.preventDefault();
});
resizer.addEventListener("dblclick", () => { try { localStorage.removeItem("panelWidth"); } catch { /* */ } setPanelWidth(window.innerWidth >= 1600 ? 520 : window.innerWidth >= 1100 ? 440 : 360, false); });
window.addEventListener("resize", () => { if (panel.offsetWidth > panelMax()) setPanelWidth(panelMax(), false); });

// ---------- Worker RPC ----------
const worker = new Worker(new URL("./worker.js", import.meta.url), { type: "module" });
let seq = 0;
const pending = new Map();
worker.onmessage = ({ data }) => { pending.get(data.id)?.(data); pending.delete(data.id); };
const call = (msg) => new Promise((res) => { const id = ++seq; pending.set(id, res); worker.postMessage({ ...msg, id }); });

// ---------- Viewer ----------
const viewerEl = $("viewer");
const renderer = new THREE.WebGLRenderer({ antialias: true });
renderer.setPixelRatio(window.devicePixelRatio);
renderer.toneMapping = THREE.ACESFilmicToneMapping;
renderer.toneMappingExposure = 0.95;
renderer.shadowMap.enabled = true;
renderer.shadowMap.type = THREE.PCFSoftShadowMap;
viewerEl.appendChild(renderer.domElement);
const scene = new THREE.Scene();
// Soft studio reflections for a more plastic look
const pmrem = new THREE.PMREMGenerator(renderer);
scene.environment = pmrem.fromScene(new RoomEnvironment(), 0.04).texture;
scene.environmentIntensity = 0.3;
const camera = new THREE.PerspectiveCamera(40, 1, 0.1, 10000);
camera.up.set(0, 0, 1);                       // OpenSCAD: Z is up
camera.position.set(80, -120, 100);
const controls = new OrbitControls(camera, renderer.domElement);
controls.enableDamping = true;

// Three-point lighting: key light with shadow, fill light, rim light from behind
const hemi = new THREE.HemisphereLight(0xffffff, 0x505868, 0.35);
hemi.position.set(0, 0, 1);
const key = new THREE.DirectionalLight(0xffffff, 1.7);
key.castShadow = true;
key.shadow.mapSize.set(2048, 2048);
key.shadow.bias = -0.0005;
key.shadow.normalBias = 0.02;
const fill = new THREE.DirectionalLight(0xdfe8ff, 0.45);
const rim = new THREE.DirectionalLight(0xffffff, 1.0);
scene.add(hemi, key, key.target, fill, rim);

// Ground that only shows the shadow
const ground = new THREE.Mesh(new THREE.PlaneGeometry(1, 1), new THREE.ShadowMaterial({ opacity: 0.28 }));
ground.receiveShadow = true;
ground.position.z = -0.01;
scene.add(ground);

let grid = null;
const group = new THREE.Group();
scene.add(group);
let fitRadius = 0;

function cssVar(name) { return getComputedStyle(document.documentElement).getPropertyValue(name).trim(); }
function updateViewerColors() {
  scene.background = new THREE.Color(cssVar("--viewer-bg") || "#eef0f3");
  if (grid) { scene.remove(grid); grid.geometry.dispose(); grid.material.dispose(); }
  grid = new THREE.GridHelper(300, 30, new THREE.Color(cssVar("--grid-major") || "#aaa"), new THREE.Color(cssVar("--grid-minor") || "#ddd"));
  grid.rotation.x = Math.PI / 2;
  scene.add(grid);
}
updateViewerColors();

function resize() {
  const w = viewerEl.clientWidth, h = viewerEl.clientHeight;
  renderer.setSize(w, h);
  camera.aspect = w / h;
  camera.updateProjectionMatrix();
}
new ResizeObserver(resize).observe(viewerEl);
renderer.setAnimationLoop(() => { controls.update(); renderer.render(scene, camera); });

// Place the lights relative to the model so shadows and highlights fit every size
function placeLights(box) {
  const c = box.getCenter(new THREE.Vector3()), r = Math.max(box.getSize(new THREE.Vector3()).length() / 2, 10);
  key.position.copy(c).add(new THREE.Vector3(-1.0, -1.3, 1.1).multiplyScalar(r * 2));
  key.target.position.copy(c);
  const sc = key.shadow.camera;
  sc.left = sc.bottom = -r * 1.5; sc.right = sc.top = r * 1.5;
  sc.near = 0.1; sc.far = r * 8;
  sc.updateProjectionMatrix();
  fill.position.copy(c).add(new THREE.Vector3(1.2, -0.4, 0.6).multiplyScalar(r * 2));
  rim.position.copy(c).add(new THREE.Vector3(0.3, 1.4, 0.9).multiplyScalar(r * 2));
  ground.position.set(c.x, c.y, -0.01);
  ground.scale.set(r * 8, r * 8, 1);
}

// ---------- View modes: solid, x-ray, wireframe ----------
const viewModes = ["solid", "xray", "wireframe"];
let viewMode = (() => { try { const m = localStorage.getItem("viewMode"); return viewModes.includes(m) ? m : "solid"; } catch { return "solid"; } })();

function materialsFor(color) {
  return {
    solid: new THREE.MeshStandardMaterial({ color, roughness: 0.55, metalness: 0.0 }),
    xray: new THREE.MeshStandardMaterial({ color, roughness: 0.4, metalness: 0.0, transparent: true, opacity: 0.28,
      depthWrite: false, side: THREE.DoubleSide }),
    wireframe: new THREE.MeshBasicMaterial({ color, wireframe: true }),
    edges: new THREE.LineBasicMaterial({ color, transparent: true, opacity: 0.9 }),
  };
}

function applyViewMode() {
  for (const obj of group.children) {
    if (obj.isMesh) {
      obj.material = obj.userData.materials[viewMode];
      obj.castShadow = viewMode === "solid";
    } else if (obj.isLineSegments) {
      obj.visible = viewMode === "xray";
    }
  }
  ground.visible = viewMode === "solid";
  for (const b of document.querySelectorAll("#viewbar button")) b.setAttribute("aria-pressed", String(b.dataset.mode === viewMode));
}

for (const b of document.querySelectorAll("#viewbar button[data-mode]")) {
  b.addEventListener("click", () => {
    viewMode = b.dataset.mode;
    try { localStorage.setItem("viewMode", viewMode); } catch { /* storage unavailable */ }
    applyViewMode();
  });
}
$("fit").addEventListener("click", () => {
  const box = new THREE.Box3().setFromObject(group);
  if (!box.isEmpty()) fitCamera(box.getBoundingSphere(new THREE.Sphere()));
});

function disposeGroup() {
  for (const obj of [...group.children]) {
    group.remove(obj);
    obj.geometry.dispose();
    if (obj.userData.materials) for (const m of Object.values(obj.userData.materials)) m.dispose();
  }
}

function showItems(items, vals) {
  disposeGroup();
  const loader = new STLLoader();
  for (const item of items) {
    for (const r of item.parts) {
      const geo = loader.parse(r.stl);
      geo.computeVertexNormals();
      const color = /^#[0-9a-f]{6}$/i.test(vals[r.part.colorParam]) ? vals[r.part.colorParam] : "#f2a33a";
      const materials = materialsFor(color);
      const mesh = new THREE.Mesh(geo, materials.solid);
      mesh.userData.materials = materials;
      mesh.receiveShadow = true;
      mesh.position.set(...item.offset);
      group.add(mesh);
      // Feature edges for the x-ray view
      const edges = new THREE.LineSegments(new THREE.EdgesGeometry(geo, 25), materials.edges);
      edges.position.set(...item.offset);
      group.add(edges);
    }
  }
  const box = new THREE.Box3().setFromObject(group);
  placeLights(box);
  applyViewMode();
  const sphere = box.getBoundingSphere(new THREE.Sphere());
  // Re-aim the camera only when the model size changes noticeably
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

// ---------- Form built from the Customizer parameters ----------
let params = [], lastItems = null;
let fontFamilies = {};   // { family: { style: file } } from engine/fonts/list.json
let wantedStyle = null;  // style last chosen by the user; restored when the next family has it

// Offer only the styles the selected font family has; keep the current style if possible
function updateStyleOptions() {
  const famSel = form.elements[config.fontParam], styleSel = form.elements[config.styleParam];
  if (!famSel || !styleSel) return;
  const available = Object.keys(fontFamilies[famSel.getValue()] || {});
  const all = params.find((p) => p.name === config.styleParam)?.options || [];
  const current = styleSel.getValue();
  styleSel.innerHTML = "";
  for (const o of all.filter((o) => !available.length || available.includes(o.value))) {
    const opt = document.createElement("option");
    opt.value = JSON.stringify(o.value);
    opt.textContent = o.name;
    styleSel.appendChild(opt);
  }
  wantedStyle ??= current;
  const keep = [wantedStyle, current, "regular"].find((v) => available.includes(v)) ?? available[0];
  if (keep !== undefined) styleSel.value = JSON.stringify(keep);
  famSel.refreshPicker?.();
  if (params.length) saveHash();
}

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
  // Extruder assignment for the 3MF (not an OpenSCAD parameter)
  const fs = groupFor("Multi-material (3MF)");
  for (const part of config.parts) {
    const key = `extruder_${part.id}`;
    const p = {
      name: key, label: `Extruder for ${part.label.toLowerCase()}`, internal: true, initial: part.extruder, type: "number",
      caption: `Extruder (filament slot) that prints the ${part.label.toLowerCase()} in PrusaSlicer. Stored in the 3MF; can be changed in the slicer.`,
      options: Array.from({ length: config.maxExtruders }, (_, i) => ({ name: String(i + 1), value: i + 1 })),
    };
    fs.appendChild(field(p, key in overrides ? overrides[key] : part.extruder));
  }
  form.elements[config.fontParam]?.addEventListener("change", updateStyleOptions);
  form.elements[config.styleParam]?.addEventListener("change", (e) => { wantedStyle = e.target.getValue(); });
  wantedStyle = null;
  updateStyleOptions();
  updateDependencies();
}

// Number fields: apply dynamic limits when the user leaves the field. model.scad applies the same limits,
// so the current model stays valid and no new render is needed (a click on a download button still works).
form.addEventListener("change", (e) => {
  if (e.target.type === "number" && updateDependencies()) saveHash();
});

function field(p, value) {
  const wrap = document.createElement("div");
  wrap.className = "field";
  const id = `f_${p.name}`;
  const head = document.createElement("div");
  head.className = "head";
  const label = document.createElement("label");
  label.htmlFor = id;
  label.textContent = p.label || config.labels?.[p.name] || prettify(p.name);
  head.appendChild(label);
  // Help as a tooltip: shown on hover over the label row, or on focus/tap of the (?) icon
  const tipText = [p.caption, rangeText(p)].filter(Boolean);
  if (tipText.length) {
    const icon = document.createElement("span");
    icon.className = "tip";
    icon.tabIndex = 0;
    icon.setAttribute("role", "button");
    icon.setAttribute("aria-label", `Help for ${label.textContent}`);
    icon.textContent = "?";
    const bubble = document.createElement("span");
    bubble.className = "tip-text";
    bubble.id = `${id}_help`;
    bubble.setAttribute("role", "tooltip");
    for (const t of tipText) {
      const line = document.createElement("span");
      line.textContent = t;
      bubble.appendChild(line);
    }
    head.append(icon, bubble);
  }
  wrap.appendChild(head);
  const row = document.createElement("div");
  row.className = "row";
  wrap.appendChild(row);
  let input;

  if (p.name === config.listParam) {
    input = document.createElement("textarea");
    input.rows = 3;
    input.placeholder = "One name per line";
    input.value = String(value);
    input.getValue = () => input.value;
  } else if (p.options) {
    input = document.createElement("select");
    for (const o of p.options) {
      const opt = document.createElement("option");
      opt.value = JSON.stringify(o.value);
      opt.textContent = o.name;
      input.appendChild(opt);
    }
    input.value = JSON.stringify(value);
    if (input.selectedIndex < 0) input.value = JSON.stringify(p.initial);   // unknown value, e.g. from an old link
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
      range.setAttribute("aria-label", label.textContent);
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
  input.id = id;
  input.name = p.name;
  if (p.caption || rangeText(p)) input.setAttribute("aria-describedby", `${id}_help`);
  input.dataset.internal = p.internal ? "1" : "";
  const live = ["text", "number", "textarea"].includes(input.type) || input.tagName === "TEXTAREA";
  input.addEventListener(live ? "input" : "change", p.internal ? saveHash : changed);
  row.appendChild(input);
  if (p.name === config.fontParam && Object.keys(fontFamilies).length) fontPicker(input, row);
  return wrap;
}

// ---------- Font picker with preview of the first name ----------
const previewFonts = new Map();  // file -> Promise<css family name>
let pickerAbort = null;          // removes the listeners of a previous picker when the form is rebuilt
function previewFamily(file) {
  if (!previewFonts.has(file)) {
    const name = `pv-${file.replace(/[^\w]/g, "_")}`;
    const face = new FontFace(name, `url(engine/fonts/${encodeURIComponent(file)})`);
    previewFonts.set(file, face.load().then((f) => { document.fonts.add(f); return name; }).catch(() => null));
  }
  return previewFonts.get(file);
}
function previewFile(family, style) {
  const styles = fontFamilies[family] || {};
  return styles[style] || styles.regular || Object.values(styles)[0];
}
function previewText() {
  const names = listOf(values());
  return names[0] || "Name";
}
function applyPreviewFont(el, file) {
  if (!file) return;
  previewFamily(file).then((name) => { if (name) el.style.fontFamily = `"${name}", system-ui, sans-serif`; });
}

function fontPicker(select, row) {
  select.hidden = true;
  const picker = document.createElement("div");
  picker.className = "fontpicker";
  const button = document.createElement("button");
  button.type = "button";
  button.className = "fp-current";
  button.setAttribute("aria-haspopup", "listbox");
  button.setAttribute("aria-expanded", "false");
  const list = document.createElement("div");
  list.className = "fp-list";
  list.setAttribute("role", "listbox");
  list.hidden = true;
  picker.append(button, list);
  row.appendChild(picker);

  const families = [...select.options].map((o) => JSON.parse(o.value));
  const rows = families.map((family) => {
    const item = document.createElement("div");
    item.className = "fp-item";
    item.setAttribute("role", "option");
    item.dataset.family = family;
    const sample = document.createElement("span");
    sample.className = "fp-sample";
    const label = document.createElement("span");
    label.className = "fp-label";
    label.textContent = family;
    item.append(sample, label);
    item.addEventListener("click", () => choose(family));
    list.appendChild(item);
    return item;
  });

  // Load preview fonts only for rows that become visible
  const observer = new IntersectionObserver((entries) => {
    for (const e of entries) {
      if (!e.isIntersecting) continue;
      observer.unobserve(e.target);
      applyPreviewFont(e.target.querySelector(".fp-sample"), previewFile(e.target.dataset.family, "regular"));
    }
  }, { root: list });

  function refresh() {
    const text = previewText();
    const family = select.getValue();
    button.innerHTML = "";
    const sample = document.createElement("span");
    sample.className = "fp-sample";
    sample.textContent = text;
    const label = document.createElement("span");
    label.className = "fp-label";
    label.textContent = family;
    button.append(sample, label);
    const style = form.elements[config.styleParam]?.getValue?.();
    applyPreviewFont(sample, previewFile(family, style));
    for (const r of rows) {
      r.querySelector(".fp-sample").textContent = text;
      r.setAttribute("aria-selected", String(r.dataset.family === family));
    }
  }
  function open(show) {
    list.hidden = !show;
    button.setAttribute("aria-expanded", String(show));
    if (show) {
      rows.forEach((r) => observer.observe(r));
      rows.find((r) => r.dataset.family === select.getValue())?.scrollIntoView({ block: "nearest" });
    }
  }
  function choose(family) {
    open(false);
    if (family === select.getValue()) return;
    select.value = JSON.stringify(family);
    select.dispatchEvent(new Event("change"));
    refresh();
    button.focus();
  }

  button.addEventListener("click", () => open(list.hidden));
  button.addEventListener("keydown", (e) => {
    const i = families.indexOf(select.getValue());
    if (e.key === "ArrowDown" || e.key === "ArrowUp") {
      e.preventDefault();
      const j = Math.min(families.length - 1, Math.max(0, i + (e.key === "ArrowDown" ? 1 : -1)));
      choose(families[j]);
      if (!list.hidden) rows[j].scrollIntoView({ block: "nearest" });
    } else if (e.key === "Escape") open(false);
  });
  pickerAbort?.abort();
  pickerAbort = new AbortController();
  const signal = pickerAbort.signal;
  document.addEventListener("click", (e) => { if (!picker.contains(e.target)) open(false); }, { signal });
  form.addEventListener("input", (e) => { if (e.target.name === config.listParam) refresh(); }, { signal });
  form.addEventListener("change", (e) => { if (e.target.name === config.styleParam) refresh(); }, { signal });
  select.refreshPicker = refresh;
  refresh();
}

function rangeText(p) {
  if (p.options || p.type !== "number" || p.min == null) return "";
  return `Range: ${p.min} to ${p.max}${p.step != null ? `, step ${p.step}` : ""}`;
}

// Enable/disable fields and restrict select options according to config.dependencies
function updateDependencies() {
  let adjusted = false;
  const v = values();
  // Two passes, so rules that depend on a value changed by another rule see the new value
  for (const [name, dep] of [...Object.entries(config.dependencies || {}), ...Object.entries(config.dependencies || {})]) {
    const el = form.elements[name];
    if (!el) continue;
    if (dep.options && el.tagName === "SELECT") {
      const allowed = dep.options(v);
      const all = params.find((p) => p.name === name)?.options || [];
      const current = el.getValue();
      const shown = [...el.options].map((o) => JSON.parse(o.value));
      if (JSON.stringify(shown) !== JSON.stringify(all.filter((o) => allowed.includes(o.value)).map((o) => o.value))) {
        el.innerHTML = "";
        for (const o of all.filter((o) => allowed.includes(o.value))) {
          const opt = document.createElement("option");
          opt.value = JSON.stringify(o.value);
          opt.textContent = o.name;
          el.appendChild(opt);
        }
      }
      const next = allowed.includes(current) ? current : (allowed.includes(dep.mapTo?.[current]) ? dep.mapTo[current] : allowed[0]);
      el.value = JSON.stringify(next);
      v[name] = next;
    }
    if ((dep.min || dep.max) && el.type === "number") {
      // Dynamic limits: correct the value if it is outside, and keep the slider in step
      const p = params.find((q) => q.name === name);
      const min = dep.min ? Math.max(dep.min(v), p?.min ?? -Infinity) : p?.min;
      const max = dep.max ? Math.min(dep.max(v), p?.max ?? Infinity) : p?.max;
      const range = el.closest(".row")?.querySelector("input[type=range]");
      if (min != null) { el.min = min; if (range) range.min = min; }
      if (max != null) { el.max = max; if (range) range.max = Math.max(max, min ?? max); }
      if (range && dep.min && p?.max != null && min > p.max) range.max = min;
      // Do not correct while the user is still typing in this field (corrected on change/blur)
      if (document.activeElement !== el) {
        const val = Number(el.value);
        const next = min != null && val < min ? min : max != null && val > max ? max : val;
        if (next !== val) { el.value = next; if (range) range.value = next; adjusted = true; }
      }
    }
    if (dep.enabled) {
      const on = !!dep.enabled(v);
      const field = el.closest(".field");
      if (field) field.hidden = !on;
    }
  }
  return adjusted;
}

// All form values; internal=true returns only the generator settings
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

const listOf = (vals) => String(vals[config.listParam] ?? "").split(/\r?\n/).map((s) => s.trim()).filter(Boolean);

// ---------- Rendering (one run at a time, latest state wins) ----------
let busy = false, again = false, timer = null;

function changed() {
  updateDependencies();
  saveHash();
  setExportEnabled(false);
  if (chkAuto.checked) { clearTimeout(timer); timer = setTimeout(render, 600); }
}

async function render() {
  if (busy) { again = true; return; }
  busy = true; again = false;
  btnRender.disabled = true;
  const vals = values();
  const names = listOf(vals);
  if (!names.length) {
    setStatus("Enter at least one name.", true);
    busy = false; btnRender.disabled = false;
    return;
  }
  const t0 = performance.now();
  const items = [], logs = [];
  let error = null;
  for (const [i, name] of names.entries()) {
    setStatus(names.length > 1 ? `Generating ${i + 1} of ${names.length} …` : "Generating …");
    const parts = [];
    for (const part of config.parts.filter((p) => !p.when || p.when(vals))) {
      const res = await call({
        type: "render",
        values: { ...vals, [config.listParam]: name, [config.partParam]: part.id },
        fontFamily: vals[config.fontParam],
      });
      if (!res.ok) { error = `${name} / ${part.label}: ${res.error}`; break; }
      logs.push(`--- ${name} / ${part.label} ---`, ...res.log);
      parts.push({ part, stl: res.stl });
    }
    if (error) break;
    items.push({ name, parts });
  }
  if (!error) {
    layout(items);
    lastItems = items;
    showItems(items, vals);
    logEl.textContent = logs.join("\n");
    const warn = logs.filter((l) => /^WARNING/.test(l));
    // Base shape letters: the letters must touch, otherwise the topper falls apart
    const loose = vals.base_shape === "letters"
      ? items.filter((it) => countBodies(it.parts[0].stl) > 1).map((it) => it.name) : [];
    const n = items.length > 1 ? `${items.length} toppers, ` : "";
    setStatus(`Done: ${n}${((performance.now() - t0) / 1000).toFixed(1)} s` + (warn.length ? ` – ${warn.length} warning(s), see log` : ""));
    if (loose.length) {
      setStatus(`Letters not connected in: ${loose.join(", ")}. Reduce the letter spacing (or use a heavier font) until they touch.`, true);
    }
    setExportEnabled(true);
  } else {
    logEl.textContent = error;
    setStatus(error.split("\n").find((l) => /ERROR|error/.test(l)) || error, true);
  }
  busy = false;
  btnRender.disabled = false;
  if (again) render();
}

function setStatus(text, error = false) {
  statusEl.textContent = text;
  statusEl.className = error ? "error" : "";
}

// Bounding box of a binary STL
function stlBounds(buffer) {
  const dv = new DataView(buffer);
  const n = dv.getUint32(80, true);
  const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
  for (let t = 0; t < n; t++) {
    for (let k = 0; k < 3; k++) {
      const o = 84 + t * 50 + 12 + k * 12;
      for (let a = 0; a < 3; a++) {
        const v = dv.getFloat32(o + a * 4, true);
        if (v < min[a]) min[a] = v;
        if (v > max[a]) max[a] = v;
      }
    }
  }
  return { min, max };
}

// Number of separate bodies in a binary STL (union-find over shared vertices)
function countBodies(buffer) {
  const { verts, tris } = stlToIndexed(buffer, [0, 0, 0]);
  const parent = new Int32Array(verts.length / 3).map((_, i) => i);
  const find = (i) => { while (parent[i] !== i) { parent[i] = parent[parent[i]]; i = parent[i]; } return i; };
  for (let t = 0; t < tris.length; t += 3) {
    const a = find(tris[t]), b = find(tris[t + 1]), c = find(tris[t + 2]);
    parent[b] = a; parent[find(c)] = a;
  }
  const roots = new Set();
  for (let i = 0; i < parent.length; i++) roots.add(find(i));
  return roots.size;
}

// Place the toppers behind each other: each starts at x=0, z=0, separated by listGap in y
function layout(items) {
  let y = 0;
  for (const item of items) {
    const min = [Infinity, Infinity, Infinity], max = [-Infinity, -Infinity, -Infinity];
    for (const r of item.parts) {
      const b = stlBounds(r.stl);
      for (let a = 0; a < 3; a++) { min[a] = Math.min(min[a], b.min[a]); max[a] = Math.max(max[a], b.max[a]); }
    }
    const height = max[1] - min[1];
    item.offset = [-min[0], y - height - min[1], -min[2]];
    y -= height + config.listGap;
  }
  // Shift everything to positive coordinates (first name at the back, last at y=0)
  const shift = -(y + config.listGap);
  for (const item of items) item.offset[1] += shift;
}

// ---------- Export ----------
const safe = (s) => String(s).replace(/[^\p{L}\p{N}.-]+/gu, "-").replace(/^-+|-+$/g, "").slice(0, 60);
function baseName(items) {
  if (items.length === 1) return `${config.fileName}_${safe(items[0].name)}`;
  return `${config.fileName}_${items.length}-names`;
}

function save(data, name, type) {
  const a = document.createElement("a");
  a.href = URL.createObjectURL(new Blob([data], { type }));
  a.download = name;
  a.click();
  setTimeout(() => URL.revokeObjectURL(a.href), 1000);
}

// Merge binary STL files into one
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

// Binary STL -> indexed triangles (vertices merged per part), shifted by offset
function stlToIndexed(buffer, offset) {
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
      if (idx === undefined) { idx = verts.length / 3; map.set(key, idx); verts.push(x + offset[0], y + offset[1], z + offset[2]); }
      tris[t * 3 + k] = idx;
    }
  }
  return { verts, tris };
}

const xmlEsc = (s) => String(s).replace(/[<>&"]/g, (c) => ({ "<": "&lt;", ">": "&gt;", "&": "&amp;", '"': "&quot;" }[c]));
const num = (v) => String(Math.round(v * 1e5) / 1e5);

// 3MF with one object per name, each made of several parts (volumes).
// Extruder per part in Metadata/Slic3r_PE_model.config (format as in PrusaSlicer 2.9, src/libslic3r/Format/3mf.cpp).
function build3mf(items, extruders) {
  const objects = [], configObjects = [];
  items.forEach((item, idx) => {
    const id = idx + 1;
    const v = [], t = [], ranges = [];
    let vOff = 0, tOff = 0;
    for (const r of item.parts) {
      const m = stlToIndexed(r.stl, item.offset);
      for (let i = 0; i < m.verts.length; i += 3) v.push(`<vertex x="${num(m.verts[i])}" y="${num(m.verts[i + 1])}" z="${num(m.verts[i + 2])}"/>`);
      for (let i = 0; i < m.tris.length; i += 3) t.push(`<triangle v1="${m.tris[i] + vOff}" v2="${m.tris[i + 1] + vOff}" v3="${m.tris[i + 2] + vOff}"/>`);
      const nt = m.tris.length / 3;
      ranges.push([tOff, tOff + nt - 1]);
      tOff += nt;
      vOff += m.verts.length / 3;
    }
    const name = xmlEsc(item.name);
    objects.push(`  <object id="${id}" name="${name}" type="model">
   <mesh>
    <vertices>
${v.join("\n")}
    </vertices>
    <triangles>
${t.join("\n")}
    </triangles>
   </mesh>
  </object>`);
    const volumes = item.parts.map((r, i) => `  <volume firstid="${ranges[i][0]}" lastid="${ranges[i][1]}">
   <metadata type="volume" key="name" value="${xmlEsc(r.part.label)}"/>
   <metadata type="volume" key="extruder" value="${extruders[r.part.id]}"/>
  </volume>`).join("\n");
    configObjects.push(` <object id="${id}" instances_count="1">
  <metadata type="object" key="name" value="${name}"/>
${volumes}
 </object>`);
  });

  const model = `<?xml version="1.0" encoding="UTF-8"?>
<model unit="millimeter" xml:lang="en-US" xmlns="http://schemas.microsoft.com/3dmanufacturing/core/2015/02">
 <metadata name="Title">${xmlEsc(baseName(items))}</metadata>
 <metadata name="Application">${xmlEsc(config.title)} (OpenSCAD web generator)</metadata>
 <resources>
${objects.join("\n")}
 </resources>
 <build>
${items.map((_, i) => `  <item objectid="${i + 1}"/>`).join("\n")}
 </build>
</model>
`;
  const modelConfig = `<?xml version="1.0" encoding="UTF-8"?>
<config>
${configObjects.join("\n")}
</config>
`;
  const contentTypes = `<?xml version="1.0" encoding="UTF-8"?>
<Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
 <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
 <Default Extension="model" ContentType="application/vnd.ms-package.3dmanufacturing-3dmodel+xml"/>
 <Default Extension="config" ContentType="text/xml"/>
</Types>
`;
  const rels = `<?xml version="1.0" encoding="UTF-8"?>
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

function current3mf() {
  const ints = values(true);
  const extruders = Object.fromEntries(config.parts.map((p) => [p.id, ints[`extruder_${p.id}`] ?? p.extruder]));
  return build3mf(lastItems, extruders);
}
btn3mf.onclick = () => {
  if (!lastItems) return;
  save(current3mf(), baseName(lastItems) + ".3mf", "model/3mf");
};
setupPrusaButtons({
  getFile: () => lastItems ? new File([current3mf()], baseName(lastItems) + ".3mf", { type: "model/3mf" }) : null,
  sourceName: config.title,
  setStatus,
});
btnStl.onclick = () => {
  if (!lastItems) return;
  if (lastItems.length === 1) {
    save(mergeStl(lastItems[0].parts.map((r) => r.stl)), baseName(lastItems) + ".stl", "model/stl");
    return;
  }
  const files = {}, used = new Set();
  for (const item of lastItems) {
    let n = `${config.fileName}_${safe(item.name) || "name"}`, k = 2;
    while (used.has(n)) n = `${config.fileName}_${safe(item.name)}_${k++}`;
    used.add(n);
    files[`${n}.stl`] = mergeStl(item.parts.map((r) => r.stl));
  }
  save(zipSync(files, { level: 6 }), baseName(lastItems) + "_stl.zip", "application/zip");
};
btnRender.onclick = render;
btnReset.onclick = () => { fitRadius = 0; history.replaceState(null, "", location.pathname); buildForm(params, {}); render(); };

// ---------- Start ----------
(async () => {
  setStatus("Loading OpenSCAD engine (about 10 MB) …");
  const res = await call({ type: "params" });
  if (!res.ok) { setStatus(res.error, true); form.innerHTML = ""; return; }
  params = res.params.parameters.filter((p) => p.name !== config.partParam);
  // Font families come from fonts.json (via engine/fonts/list.json), not from the dropdown in model.scad
  fontFamilies = res.families || {};
  const famParam = params.find((p) => p.name === config.fontParam);
  if (famParam && Object.keys(fontFamilies).length) {
    famParam.options = Object.keys(fontFamilies).sort((a, b) => a.localeCompare(b)).map((f) => ({ name: f, value: f }));
  }
  buildForm(params, readHash());
  btnRender.disabled = false;
  render();
})();
