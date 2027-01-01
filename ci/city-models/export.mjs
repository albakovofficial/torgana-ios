// Объёмные модели разделов (те же, что в прототипе и на картинках) → один файл для приложения: один цвет, меньше точек.
// Запуск: положить рядом models.js, m1.js, m2.js, m3.js (предметы с картинок разделов, сайт: tools/icons3d), `npm i three@0.170`,
// `node export.mjs ../../Torgana/Resources/city-models.bin`.
import * as THREE from 'three'; import { mergeGeometries, mergeVertices } from 'three/addons/utils/BufferGeometryUtils.js';
import zlib from 'zlib'; import fs from 'fs';
import { K, C } from './kit.js'; import { M } from './models.js';
const DARK = new Set([C.navy, C.dark].map((c) => new THREE.Color(c).getHex())); const S = 100; const out = []; let tv = 0, ti = 0; const big = [];
for (const id of Object.keys(M).sort()) {
  const g = new THREE.Group(); const opt = M[id](K(g), g) || {}; g.rotation.y = opt.turn || 0; g.updateMatrixWorld(true); const parts = [];
  g.traverse((m) => { if (!m.isMesh) return; const q = m.geometry.index ? m.geometry.toNonIndexed() : m.geometry.clone(); q.applyMatrix4(m.matrixWorld); for (const a of Object.keys(q.attributes)) if (a !== 'position' && a !== 'normal') q.deleteAttribute(a);
    const k = m.material.color; const lum = k.r * 0.3 + k.g * 0.59 + k.b * 0.11; const v = DARK.has(k.getHex()) ? 0.07 : 0.62 + Math.min(0.5, lum) * 1.1; const n = q.attributes.position.count;
    q.setAttribute('shade', new THREE.BufferAttribute(new Float32Array(n).fill(v), 1)); parts.push(q); });
  let geo = mergeGeometries(parts); geo.computeBoundingBox(); const b = geo.boundingBox; const s = b.getSize(new THREE.Vector3()); const e = b.getCenter(new THREE.Vector3()); geo.translate(-e.x, -b.min.y, -e.z); const q = 1 / Math.max(s.x, s.z, s.y * 0.95); geo.scale(q, q, q);
  // округлить и склеить совпавшие точки
  const p = geo.attributes.position, n = geo.attributes.normal, h = geo.attributes.shade; const key = new Map(); const V = []; const I = [];
  for (let i = 0; i < p.count; i++) { const a = [Math.round(p.getX(i) * 20000), Math.round(p.getY(i) * 20000), Math.round(p.getZ(i) * 20000), ...[n.getX(i), n.getY(i), n.getZ(i)].map((x) => Math.round(Math.max(-1, Math.min(1, x || 0)) * 12) * 10), Math.round(h.getX(i) / 1.2 * 255)]; const k = a.join(); let j = key.get(k); if (j === undefined) { j = V.length; key.set(k, j); V.push(a); } I.push(j); }
  const T = []; for (let i = 0; i < I.length; i += 3) { const [a, b2, c] = [I[i], I[i + 1], I[i + 2]]; if (a !== b2 && b2 !== c && a !== c) T.push(a, b2, c); }
  if (V.length > 65535) throw id; const head = Buffer.alloc(12); head.writeFloatLE(s.y * q, 0); head.writeUInt32LE(V.length, 4); head.writeUInt32LE(T.length, 8); const name = Buffer.from(id);
  const P = Buffer.alloc(V.length * 6), N = Buffer.alloc(V.length * 3), H = Buffer.alloc(V.length), X = Buffer.alloc(T.length * 2); V.forEach((a, i) => { for (let k = 0; k < 3; k++) { P.writeInt16LE(a[k], i * 6 + k * 2); N.writeInt8(a[3 + k], i * 3 + k); } H[i] = Math.min(255, a[6]); }); T.forEach((a, i) => X.writeUInt16LE(a, i * 2));
  out.push(Buffer.from([name.length]), name, head, P, N, H, X); tv += V.length; ti += T.length / 3; big.push([id, T.length / 3]);
}
const raw = Buffer.concat([Buffer.from('TGM1'), (() => { const b = Buffer.alloc(2); b.writeUInt16LE(big.length); return b; })(), ...out]); const z = zlib.deflateRawSync(raw, { level: 9 }); fs.writeFileSync(process.argv[2], z);
console.log(big.length, 'моделей', tv, 'точек', ti, 'треуг.', raw.length, '→', z.length, big.sort((a, b) => b[1] - a[1]).slice(0, 5)); console.log(big.map((x) => x[0]).join(' '));
