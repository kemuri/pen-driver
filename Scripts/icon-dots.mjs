#!/usr/bin/env node
// Builds Icon Composer documents (.icon) for the dot-grid app icon.
//
// A square grid of dots seen in perspective, with a hill in the centre.
// Every few dots one is bigger. Dots hidden behind the hill are left out,
// and a dot that would touch a nearer one is dropped.
//
// Each document has two layers, "Big dots" and "Small dots", so their
// colour, glass and opacity can be tuned separately in Icon Composer.
//
//   node Scripts/icon-dots.mjs            writes every variant into Design/
//   node Scripts/icon-dots.mjs L4         writes one variant

import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

const CANVAS = 1024;

// The variants picked in Figma (page v2). Units are world units: the grid
// spans 2 units across the icon at the camera distance D.
//   n      dots across the icon        tilt  camera angle, 0 = from above
//   D      camera distance             h, sig  hill height and width
//   r      dot radius per grid step    major big dot every n-th step
//   minor  "all" or "centre" (one small dot in the middle of each square)
//   yaw    grid rotation in degrees    grow  dots grow with hill height
//   fade   [start, end] radial fade, as a fraction of the half width
const VARIANTS = {
  L4: { n: 25, tilt: 15, D: 3.4, h: 0.75, sig: 0.34, r: 0.15, grow: 0.2, major: 4, minor: "centre", fade: [0.5, 1] },
  G3: { n: 25, tilt: 30, D: 4, h: 0.6, sig: 0.33, r: 0.15, yaw: 45 },
};

function dots(p, B) {
  const a = (p.tilt * Math.PI) / 180, ca = Math.cos(a), sa = Math.sin(a);
  const yw = ((p.yaw ?? 0) * Math.PI) / 180, cyw = Math.cos(yw), syw = Math.sin(yw);
  const D = p.D, f = (B / 2) * D;
  const s = 2 / (p.n - 1), m = Math.round(3.6 / s), every = p.major ?? 5;
  const hill = (x, z) => p.h * Math.exp(-((x * x + z * z) / (p.sig * p.sig)) / 2);
  const cam = [0, D * ca, -D * sa];
  const mod = (v) => ((v % every) + every) % every;
  const pts = [];
  for (let i = -m; i <= m; i++) for (let j = -m; j <= m; j++) {
    const major = mod(i) === 0 && mod(j) === 0;
    if (!major && p.minor === "centre" && !(mod(i) === every / 2 && mod(j) === every / 2)) continue;
    const gx = i * s, gz = j * s;
    const x = gx * cyw - gz * syw, z = gx * syw + gz * cyw, y = hill(x, z);
    const up = z * ca + y * sa, depth = D + z * sa - y * ca;
    if (depth < 0.3) continue;
    const sx = B / 2 + (f * x) / depth, sy = B / 2 + (p.dy ?? 0) * B - (f * up) / depth;
    const r = ((p.r * s * f) / depth) * (1 + ((p.grow ?? 0) * y) / p.h) * (major ? p.majorScale ?? 1.9 : 1);
    if (sx < -r || sx > B + r || sy < -r || sy > B + r) continue;
    let alpha = 1;
    if (p.fade) {
      const d = Math.hypot(sx - B / 2, sy - B / 2) / (B / 2);
      alpha = Math.min(1, Math.max(0, (p.fade[1] - d) / (p.fade[1] - p.fade[0])));
      if (alpha < 0.03) continue;
    }
    // March towards the camera; the dot is hidden if the hill rises above the ray.
    let hidden = false;
    for (let t = 0.03; t < 0.97; t += 0.03) {
      const px = x + (cam[0] - x) * t, py = y + (cam[1] - y) * t, pz = z + (cam[2] - z) * t;
      if (hill(px, pz) > py + 0.004) { hidden = true; break; }
      if (py > p.h * 1.05) break;
    }
    if (!hidden) pts.push({ sx, sy, r, depth, major, alpha });
  }
  // Big dots first, then nearest first; drop a dot that would touch a kept one.
  pts.sort((a, b) => b.major - a.major || a.depth - b.depth);
  const cell = 24 * (B / 824), grid = new Map(), kept = [];
  for (const d of pts) {
    const gx = Math.floor(d.sx / cell), gy = Math.floor(d.sy / cell);
    let ok = true;
    for (let u = -2; u <= 2 && ok; u++) for (let v = -2; v <= 2 && ok; v++) {
      for (const k of grid.get(`${gx + u},${gy + v}`) ?? []) {
        if (Math.hypot(k.sx - d.sx, k.sy - d.sy) < (k.r + d.r) * 1.25) { ok = false; break; }
      }
    }
    if (ok) {
      kept.push(d);
      const key = `${gx},${gy}`;
      if (!grid.has(key)) grid.set(key, []);
      grid.get(key).push(d);
    }
  }
  return kept;
}

const n2 = (v) => +v.toFixed(2);
const svg = (list) =>
  `<svg width="${CANVAS}" height="${CANVAS}" viewBox="0 0 ${CANVAS} ${CANVAS}" xmlns="http://www.w3.org/2000/svg">\n` +
  list.map((d) => `<circle cx="${n2(d.sx)}" cy="${n2(d.sy)}" r="${n2(d.r)}" fill="#000000"/>`).join("\n") +
  "\n</svg>\n";

// Icon Composer fills each layer with one colour and ignores opacity inside
// the SVG, so a fade is built from opacity steps: one layer per step, its
// opacity set on the layer (the Opacity slider in Icon Composer).
const STEPS = [1, 0.75, 0.5, 0.25];
const step = (alpha) => STEPS.reduce((best, v) => (Math.abs(v - alpha) < Math.abs(best - alpha) ? v : best));

const solid = (v) => ({ solid: `srgb:${v.toFixed(5)},${v.toFixed(5)},${v.toFixed(5)},1.00000` });
const layer = (name, opacity, glass) => ({
  "fill-specializations": [{ value: solid(0) }, { appearance: "dark", value: solid(1) }],
  glass,
  "image-name": `${name}.svg`,
  name,
  ...(opacity < 1 ? { opacity } : {}),
});
const group = (name, layers) => ({
  name,
  layers,
  shadow: { kind: "neutral", opacity: 0.5 },
  translucency: { enabled: false, value: 0.5 },
});

const root = join(dirname(fileURLToPath(import.meta.url)), "..");
const names = process.argv.slice(2).length ? process.argv.slice(2) : Object.keys(VARIANTS);
for (const name of names) {
  const p = VARIANTS[name];
  if (!p) throw new Error(`Unknown variant ${name}; known: ${Object.keys(VARIANTS).join(", ")}`);
  const list = dots(p, CANVAS);
  const dir = join(root, "Design", `wdrive ${name}.icon`);
  rmSync(dir, { recursive: true, force: true });
  mkdirSync(join(dir, "Assets"), { recursive: true });
  const groups = [];
  for (const [title, major] of [["Big dots", true], ["Small dots", false]]) {
    const layers = [];
    for (const o of STEPS) {
      const part = list.filter((d) => d.major === major && step(d.alpha) === o);
      if (!part.length) continue;
      const layerName = o === 1 ? title : `${title} ${Math.round(o * 100)}%`;
      writeFileSync(join(dir, "Assets", `${layerName}.svg`), svg(part));
      layers.push(layer(layerName, o, major));
    }
    groups.push(group(title, layers));
  }
  const icon = {
    "fill-specializations": [{ value: solid(1) }, { appearance: "dark", value: solid(0) }],
    groups,
    "supported-platforms": { squares: "shared" },
  };
  writeFileSync(join(dir, "icon.json"), JSON.stringify(icon, null, 2) + "\n");
  console.log(`${dir}: ${list.filter((d) => d.major).length} big, ${list.filter((d) => !d.major).length} small, ${groups.reduce((n, g) => n + g.layers.length, 0)} layers`);
}
