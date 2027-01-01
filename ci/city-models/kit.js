// Детали объёмных картинок Торганы (tools/icons3d/kit.js), облегчённые: в городе их десятки сразу.
import * as THREE from 'three';
import { RoundedBoxGeometry } from 'three/addons/geometries/RoundedBoxGeometry.js';
export const C = { blue: '#3f69cf', navy: '#4c5675', dark: '#4a5163', white: '#e2e7f1', red: '#d65f55', yellow: '#e6b440', orange: '#dd8646', green: '#63ae80', teal: '#3fa698', violet: '#8068c8', steel: '#a5aec0', sky: '#82b3e6', brown: '#a06f49', sand: '#e2bd85' }; // 24.12, владелец: «3D, но не слишком яркие», затем «получше видимость»
const mat = (c, o = {}) => new THREE.MeshStandardMaterial({ color: C[c] || c, ...o });
export const K = (g) => {
  const add = (geo, c, [x, y, z] = [0, 0, 0], [a, b, d] = [0, 0, 0], o) => { const m = new THREE.Mesh(geo, mat(c, o)); m.position.set(x, y, z); m.rotation.set(a, b, d); m.castShadow = m.receiveShadow = true; g.add(m); return m; };
  const lathe = (r, h, e, n = 16) => { e = Math.min(e, h / 2, r); const p = [new THREE.Vector2(0, -h / 2)]; for (let i = 0; i <= 2; i++) { const t = -Math.PI / 2 + i / 2 * Math.PI / 2; p.push(new THREE.Vector2(r - e + Math.cos(t) * e, -h / 2 + e + Math.sin(t) * e)); } for (let i = 0; i <= 2; i++) { const t = i / 2 * Math.PI / 2; p.push(new THREE.Vector2(r - e + Math.cos(t) * e, h / 2 - e + Math.sin(t) * e)); } p.push(new THREE.Vector2(0, h / 2)); return new THREE.LatheGeometry(p, n); };
  return {
    THREE, add,
    box: (w, h, d, c, p, r, e = .12) => add(new RoundedBoxGeometry(w, h, d, 1, Math.min(e, w / 2.01, h / 2.01, d / 2.01)), c, p, r),
    cyl: (rad, h, c, p, r, e = .06) => add(lathe(rad, h, e), c, p, r),
    ball: (rad, c, p, s = [1, 1, 1]) => { const m = add(new THREE.SphereGeometry(rad, 14, 10), c, p); m.scale.set(...s); return m; },
    ring: (R, t, c, p, r, arc = Math.PI * 2) => add(new THREE.TorusGeometry(R, t, 6, 22, arc), c, p, r),
    tube: (pts, t, c) => { const cv = new THREE.CatmullRomCurve3(pts.map((q) => new THREE.Vector3(...q)), false, 'catmullrom', .3); add(new THREE.TubeGeometry(cv, 14, t, 6), c); [pts[0], pts.at(-1)].forEach((q) => add(new THREE.SphereGeometry(t, 8, 6), c, q)); },
    lath: (pts, c, p, r, o) => add(new THREE.LatheGeometry(new THREE.SplineCurve(pts.map((q) => new THREE.Vector2(...q))).getPoints(14), 18), c, p, r, { side: THREE.DoubleSide, ...o }),
    dome: (rad, c, p, s = [1, 1, 1], r) => { const m = add(new THREE.SphereGeometry(rad, 16, 7, 0, Math.PI * 2, 0, Math.PI / 2), c, p, r, { side: THREE.DoubleSide }); m.scale.set(...s); return m; },
    cone: (r1, r2, h, c, p, r) => add(new THREE.CylinderGeometry(r1, r2, h, 22), c, p, r),
    plate: (w, h, d, c, p, r, q = .2, e = .04) => { const s = new THREE.Shape(); const a = w / 2 - e, b = h / 2 - e; q = Math.min(q, a, b); s.moveTo(-a + q, -b); s.absarc(a - q, -b + q, q, -Math.PI / 2, 0); s.absarc(a - q, b - q, q, 0, Math.PI / 2); s.absarc(-a + q, b - q, q, Math.PI / 2, Math.PI); s.absarc(-a + q, -b + q, q, Math.PI, Math.PI * 1.5 - .03); const g2 = new THREE.ExtrudeGeometry(s, { depth: Math.max(.001, d - 2 * e), bevelEnabled: true, bevelSize: e, bevelThickness: Math.min(e, d / 2), bevelSegments: 1, curveSegments: 4 }); g2.translate(0, 0, -d / 2 + e); return add(g2, c, p, r); },
    star: (R1, R2, d, c, p, r, n = 5) => { const s = new THREE.Shape(); for (let i = 0; i < n * 2; i++) { const a = Math.PI / 2 + i * Math.PI / n; const q = i % 2 ? R2 : R1; s[i ? 'lineTo' : 'moveTo'](Math.cos(a) * q, Math.sin(a) * q); } const g2 = new THREE.ExtrudeGeometry(s, { depth: d, bevelEnabled: true, bevelSize: .04, bevelThickness: .04, bevelSegments: 1 }); return add(g2, c, p, r); },
    at: (p, r, fn, sc = 1) => { const q = new THREE.Group(); q.position.set(...p); q.rotation.set(...(r || [0, 0, 0])); q.scale.setScalar(sc); g.add(q); fn(K(q)); },
    // выдавленный контур в плоскости xy
    ext: (pts, d, c, p, r, e = .06) => { const s = new THREE.Shape(); if (typeof pts === 'function') pts(s); else pts.forEach(([x, y], i) => (i ? s.lineTo(x, y) : s.moveTo(x, y))); const q = new THREE.ExtrudeGeometry(s, { depth: d - 2 * e, bevelEnabled: true, bevelSize: e, bevelThickness: e, bevelSegments: 1, curveSegments: 6 }); q.translate(0, 0, -d / 2 + e); return add(q, c, p, r); },
    wheel: (x, y, z, rad, w, hub = 'white') => { add(lathe(rad, w, w * .35), 'dark', [x, y, z], [Math.PI / 2, 0, 0]); add(lathe(rad * .56, w + .05, .03), hub, [x, y, z], [Math.PI / 2, 0, 0]); }
  };
};
