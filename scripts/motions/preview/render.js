// Desenhista 3D das animações próprias (prévia em canvas). O app faz o mesmo em SwiftUI Canvas
// (apple/HeavyFactor/Views/Training/MotionFigure.swift): mudou aqui, mude lá.
//
// Boneco "homem músculo": cada segmento é um cilindro com músculos por cima, posicionados por ângulo
// em volta do osso. Assim o mesmo desenho funciona de qualquer ângulo de câmera. O músculo principal do
// exercício fica vermelho forte; os auxiliares, rosa claro; os demais, cinza claro.

export const PALETTE = {
  bg: '#F3F4F6', floor: '#E4E7EC', contact: '#B9C0CB',
  gap: '#6B7382', gapFar: '#8E95A2',
  base: '#DDE1E7', baseFar: '#C3C8D1',
  hi: '#E0312B', hiFar: '#C34A44', hi2: '#F5ADA5', hi2Far: '#DDA29B',
  steel: '#2B2F36', plate: '#2B2F36', plateHub: '#9AA1AC', pad: '#262A31', frame: '#AEB5BF', cable: '#59606C', band: '#3BA55C', hand: '#C9CED6',
};
export const PITCH = 10; // câmera um pouco acima, olhando para baixo (graus)

// Raio de cada segmento ao longo do comprimento (u = 0, .25, .5, .75, 1)
const RAD = {
  uarm: [5.8, 5.6, 5.0, 4.6, 4.2], farm: [4.6, 4.4, 3.8, 3.2, 2.8],
  thigh: [8.8, 8.2, 7.4, 6.4, 5.6], shin: [5.6, 5.4, 4.8, 3.8, 3.2],
};
// Tronco: profundidade (rA) e meia largura (rL) em u = −0.15 … 1.08 (0 = quadril, 1 = ombros)
const TORSO_U = [-0.15, 0, 0.25, 0.5, 0.75, 0.95, 1.08];
const TORSO_A = [9, 10, 9.5, 10.5, 12, 11, 7];
const TORSO_L = [13, 15, 13.5, 14.5, 17.5, 19, 9];

// Músculos: [id, segmento, u0, u1, ângulo central, meia largura (graus), estufado]
// Ângulo 0 = frente do segmento; nos membros 90 = para fora; no tronco 90 = lado direito da pessoa.
export const MUSCLES = [
  ['peito', 'torso', 0.62, 0.97, 36, 36, 0.12], ['peito', 'torso', 0.62, 0.97, -36, 36, 0.12],
  ['abdomen', 'torso', 0.06, 0.6, 0, 24, 0.06, 'abs'],
  ['abdomen', 'torso', 0.08, 0.58, 64, 20, 0.04], ['abdomen', 'torso', 0.08, 0.58, -64, 20, 0.04],
  ['costas', 'torso', 0.36, 0.88, 120, 34, 0.1], ['costas', 'torso', 0.36, 0.88, -120, 34, 0.1],
  ['lombar', 'torso', 0.04, 0.44, 166, 13, 0.08], ['lombar', 'torso', 0.04, 0.44, -166, 13, 0.08],
  ['trapezio', 'torso', 0.62, 1.1, 180, 40, 0.08],
  ['ombros', 'uarm', -0.22, 0.44, 90, 95, 0.18],
  ['biceps', 'uarm', 0.28, 0.96, 0, 50, 0.16], ['triceps', 'uarm', 0.2, 0.97, 180, 62, 0.12],
  ['antebraco', 'farm', 0.0, 0.78, 0, 75, 0.12], ['antebraco', 'farm', 0.0, 0.78, 180, 75, 0.1],
  ['quadriceps', 'thigh', 0.06, 0.97, 14, 72, 0.1], ['adutores', 'thigh', 0.02, 0.62, -92, 34, 0.05],
  ['posteriores', 'thigh', 0.14, 0.95, 180, 56, 0.08],
  ['panturrilha', 'shin', 0.03, 0.66, 150, 36, 0.24], ['panturrilha', 'shin', 0.03, 0.62, -150, 36, 0.2],
  ['tibial', 'shin', 0.08, 0.86, 40, 30, 0.06],
];
// Glúteos ficam numa peça própria (atrás do quadril), para aparecerem por cima das coxas vistos de costas.
const GLUTES = [['gluteos', 'torso', -0.16, 0.2, 145, 33, 0.1], ['gluteos', 'torso', -0.16, 0.2, -145, 33, 0.1]];

// ---------- vetores ----------
const add = (a, b, k = 1) => [a[0] + b[0] * k, a[1] + b[1] * k, a[2] + b[2] * k];
const sub = (a, b) => [a[0] - b[0], a[1] - b[1], a[2] - b[2]];
const mul = (a, k) => [a[0] * k, a[1] * k, a[2] * k];
const dot = (a, b) => a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
const cross = (a, b) => [a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0]];
const norm = (a) => { const l = Math.hypot(...a) || 1e-9; return [a[0] / l, a[1] / l, a[2] / l]; };
const perp = (v, d) => { const p = sub(v, mul(d, dot(v, d))); return Math.hypot(...p) < 1e-6 ? norm(cross(d, [0, 0, 1])) : norm(p); };
const mix = (a, b, t) => [a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, a[2] + (b[2] - a[2]) * t];
const rad = (d) => (d * Math.PI) / 180;
function table(xs, ys, x) {
  if (x <= xs[0]) return ys[0];
  for (let i = 1; i < xs.length; i++) if (x <= xs[i]) return ys[i - 1] + ((ys[i] - ys[i - 1]) * (x - xs[i - 1])) / (xs[i] - xs[i - 1]);
  return ys[ys.length - 1];
}
const UL = [0, 0.25, 0.5, 0.75, 1];

// ---------- quadros ----------
function pts(m, i) {
  const f = m.frames[i], o = {};
  m.names.forEach((n, k) => { o[n] = [f[3 * k], f[3 * k + 1], f[3 * k + 2]]; });
  for (const [k, p] of Object.entries(m.fixed)) o[k] = p;
  return o;
}
export function pose(m, time) {
  const n = m.frames.length, x = ((((time % m.dur) + m.dur) % m.dur) / m.dur) * n, i = Math.floor(x) % n, t = x - Math.floor(x);
  const a = pts(m, i), b = pts(m, (i + 1) % n), o = {};
  for (const k in a) o[k] = mix(a[k], b[k], t);
  return o;
}

// ---------- câmera ----------
export function camera(theta) {
  const th = rad(theta), ph = rad(PITCH);
  const right = [Math.cos(th), 0, -Math.sin(th)];
  const up = [-Math.sin(ph) * Math.sin(th), Math.cos(ph), -Math.sin(ph) * Math.cos(th)];
  const toCam = [Math.cos(ph) * Math.sin(th), Math.sin(ph), Math.cos(ph) * Math.cos(th)];
  return { right, up, toCam, p: (q) => [dot(q, right), dot(q, up)], depth: (q) => dot(q, toCam) };
}

// ---------- desenho 2D ----------
function polyPath(c, q, smooth) {
  const n = q.length;
  c.beginPath();
  if (!smooth) { q.forEach((p, i) => (i ? c.lineTo(p[0], p[1]) : c.moveTo(p[0], p[1]))); c.closePath(); return; }
  const m0 = [(q[n - 1][0] + q[0][0]) / 2, (q[n - 1][1] + q[0][1]) / 2];
  c.moveTo(m0[0], m0[1]);
  for (let i = 0; i < n; i++) { const p = q[i], r = q[(i + 1) % n]; c.quadraticCurveTo(p[0], p[1], (p[0] + r[0]) / 2, (p[1] + r[1]) / 2); }
  c.closePath();
}
function capsule2(c, a, b, ra, rb, fill) {
  const dx = b[0] - a[0], dy = b[1] - a[1], l = Math.hypot(dx, dy) || 1e-6, nx = -dy / l, ny = dx / l;
  c.fillStyle = fill; c.beginPath();
  c.moveTo(a[0] + nx * ra, a[1] + ny * ra); c.lineTo(b[0] + nx * rb, b[1] + ny * rb);
  c.lineTo(b[0] - nx * rb, b[1] - ny * rb); c.lineTo(a[0] - nx * ra, a[1] - ny * ra); c.closePath(); c.fill();
  c.beginPath(); c.arc(a[0], a[1], ra, 0, 7); c.fill(); c.beginPath(); c.arc(b[0], b[1], rb, 0, 7); c.fill();
}
function circle(c, p, r, fill, stroke, lw) {
  c.beginPath(); c.arc(p[0], p[1], r, 0, 7); c.fillStyle = fill; c.fill();
  if (stroke) { c.strokeStyle = stroke; c.lineWidth = lw; c.stroke(); }
}

// Envoltória convexa (cadeia monótona)
function hull(pts) {
  const p = pts.slice().sort((a, b) => a[0] - b[0] || a[1] - b[1]);
  const cr = (o, a, b) => (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0]);
  const lo = [], up = [];
  for (const q of p) { while (lo.length >= 2 && cr(lo[lo.length - 2], lo[lo.length - 1], q) <= 0) lo.pop(); lo.push(q); }
  for (let i = p.length - 1; i >= 0; i--) { const q = p[i]; while (up.length >= 2 && cr(up[up.length - 2], up[up.length - 1], q) <= 0) up.pop(); up.push(q); }
  return lo.slice(0, -1).concat(up.slice(0, -1));
}

// Superfície de um segmento: ponto (u, ângulo) e janela visível
function surface(S, u, a, bul) {
  const k = 1 + bul;
  const C = S.ctr ? S.ctr(u) : add(S.a, S.d, u * S.len), ca = Math.cos(rad(a)), sa = Math.sin(rad(a));
  const F = S.front ? S.front(u) : S.f;
  const Rv = S.front ? norm(cross(F, S.dir ? S.dir(u) : S.d)) : S.r;
  return add(add(C, F, ca * S.rA(u) * k), Rv, sa * S.rL(u) * k);
}
function patch(c, S, cam, mus, tone, gap) {
  const [id, , u0, u1, a0, hw, bul, kind] = mus;
  if (hw <= 0) return;
  const um = (u0 + u1) / 2;
  const F = S.front ? S.front(um) : S.f, Rv = S.front ? norm(cross(F, S.dir ? S.dir(um) : S.d)) : S.r;
  const beta = (Math.atan2(dot(Rv, cam.toCam) / S.rL(um), dot(F, cam.toCam) / S.rA(um)) * 180) / Math.PI;
  let d = a0 - beta; d = ((d + 540) % 360) - 180;
  const N = 8, left = [], right = [];
  let widest = 0;
  for (let i = 0; i <= N; i++) {
    const t = i / N, u = u0 + (u1 - u0) * t, half = hw * Math.pow(Math.sin(Math.PI * t), 0.5);
    let lo = Math.max(d - half, -88), hi = Math.min(d + half, 88);
    if (lo > hi) { if (d > 0) { lo = hi = 88; } else { lo = hi = -88; } } else widest = Math.max(widest, hi - lo);
    // estufado some perto da borda da silhueta, para o músculo não "vazar" do contorno
    const b = bul * Math.sin(Math.PI * t) * Math.max(0, Math.cos(rad((lo + hi) / 2)));
    left.push(cam.p(surface(S, u, beta + lo, b))); right.push(cam.p(surface(S, u, beta + hi, b)));
  }
  // perto da borda o músculo some aos poucos (antes sumia de uma vez e piscava)
  const alpha = clamp01((widest - 4) / 16);
  if (alpha <= 0) return;
  const q = left.concat(right.reverse());
  c.globalAlpha = alpha;
  polyPath(c, q, true); c.fillStyle = tone(id); c.fill(); c.strokeStyle = gap; c.lineWidth = 0.7; c.stroke();
  if (kind === 'abs') {
    c.strokeStyle = gap; c.lineWidth = 0.8; c.beginPath();
    for (const u of [0.2, 0.33, 0.46]) {
      const lo = Math.max(d - hw * 0.85, -86), hi = Math.min(d + hw * 0.85, 86);
      if (hi <= lo) continue;
      const p1 = cam.p(surface(S, u, beta + lo, bul)), p2 = cam.p(surface(S, u, beta + hi, bul));
      c.moveTo(p1[0], p1[1]); c.lineTo(p2[0], p2[1]);
    }
    if (Math.abs(d) < 86) { const p1 = cam.p(surface(S, 0.08, beta + d, bul)), p2 = cam.p(surface(S, 0.58, beta + d, bul)); c.moveTo(p1[0], p1[1]); c.lineTo(p2[0], p2[1]); }
    c.stroke();
  }
  c.globalAlpha = 1;
}

// ---------- boneco ----------
function bodyPieces(P, cam, muscles, out) {
  const S = PALETTE, prim = muscles.primary || [], sec = muscles.secondary || [];
  const center = cam.depth(P.hip) * 0.5 + cam.depth(P.sh) * 0.5;
  // 0 = perto, 1 = longe: rampa (não degrau) para a cor não piscar quando o membro cruza o meio do corpo
  const farT = (z) => clamp01((center - 3 - z) / 8);
  const tone = (n, f, t) => mixHex(S[n], S[f], t);
  const toneFor = (t) => (id) => prim.includes(id) ? tone('hi', 'hiFar', t) : sec.includes(id) ? tone('hi2', 'hi2Far', t) : tone('base', 'baseFar', t);

  const limb = (name, a, b, mk, side) => {
    const d = norm(sub(b, a)), len = Math.hypot(...sub(b, a)), f = perp(sub(P[mk], a), d);
    const r = mul(cross(d, f), side), rr = (u) => table(UL, RAD[name], u);
    const Sg = { a, d, len, f, r, rA: rr, rL: rr };
    const z = cam.depth(mix(a, b, 0.5));
    out.push({ z, draw: (c) => {
      const t = farT(z), gap = tone('gap', 'gapFar', t);
      capsule2(c, cam.p(a), cam.p(b), rr(0), rr(1), gap);
      for (const m of MUSCLES) if (m[1] === name) patch(c, Sg, cam, m, toneFor(t), gap);
    } });
  };
  for (const [s, sd] of [['R', 1], ['L', -1]]) {
    limb('uarm', P['sh' + s], P['el' + s], 'au' + s, sd);
    limb('farm', P['el' + s], P['ha' + s], 'af' + s, sd);
    limb('thigh', P['hp' + s], P['kn' + s], 'at' + s, sd);
    limb('shin', P['kn' + s], P['an' + s], 'as' + s, sd);
    const hz = cam.depth(P['ha' + s]);
    out.push({ z: hz + 0.5, draw: (c) => { const t = farT(hz); circle(c, cam.p(P['ha' + s]), 4.3, tone('base', 'baseFar', t), tone('gap', 'gapFar', t), 1.4); } });
    const fz = cam.depth(mix(P['he' + s], P['to' + s], 0.5));
    out.push({ z: fz, draw: (c) => {
      const t = farT(fz), g = tone('gap', 'gapFar', t), he = P['he' + s], to = P['to' + s], ba = P['ba' + s] || mix(he, to, 0.68);
      capsule2(c, cam.p(P['an' + s]), cam.p(mix(he, ba, 0.4)), 3.4, 3.6, g);
      capsule2(c, cam.p(he), cam.p(ba), 3.6, 3.1, g);
      capsule2(c, cam.p(ba), cam.p(to), 2.8, 2.3, g);
      // articulações do pé: calcanhar, bola do pé e ponta (ficam claras para ver onde o pé apoia)
      for (const [q, r] of [[he, 2.0], [ba, 1.9], [to, 1.5]]) circle(c, cam.p(q), r, tone('base', 'baseFar', t));
    } });
  }
  // tronco
  const hip = P.hip, sh = P.sh, T = norm(sub(sh, hip)), len = Math.hypot(...sub(sh, hip));
  // coluna curva (abdominal): eixo do tronco é uma curva que passa pela lombar ("lo") no meio
  const lo = P.lo || mix(hip, sh, 0.5), Q = sub(mul(lo, 2), mix(hip, sh, 0.5));
  const ctr = (u) => add(add(mul(hip, (1 - u) * (1 - u)), Q, 2 * u * (1 - u)), sh, u * u);
  const dir = (u) => norm(add(mul(sub(Q, hip), 2 * (1 - u)), sub(sh, Q), 2 * u));
  const Fh = perp(sub(P.aT, hip), dir(0)), Fs = perp(sub(P.aS, sh), dir(1));
  const front = (u) => perp(mix(Fh, Fs, Math.max(0, Math.min(1, u))), dir(u));
  const St = { a: hip, d: T, len, ctr, dir, front, rA: (u) => table(TORSO_U, TORSO_A, u), rL: (u) => table(TORSO_U, TORSO_L, u) };
  const tz = (center) - 3;
  out.push({ z: tz, draw: (c) => {
    // pescoço e silhueta do tronco (fatias elípticas)
    capsule2(c, cam.p(sh), cam.p(P.neck), 5, 4.6, S.gap);
    // silhueta única: envoltória convexa das fatias (fatias soltas deixavam frestas vistas de lado)
    const all = [];
    for (let u = -0.15; u <= 1.081; u += 0.0825) for (let a = 0; a < 360; a += 15) all.push(cam.p(surface(St, u, a, 0.02)));
    c.fillStyle = S.gap; polyPath(c, hull(all), false); c.fill();
    for (const m of MUSCLES) if (m[1] === 'torso') patch(c, St, cam, m, toneFor(0), S.gap);
  } });
  const gz = cam.depth(add(hip, Fh, -9));
  out.push({ z: Math.max(gz, tz + 0.1), draw: (c) => { for (const m of GLUTES) patch(c, St, cam, m, toneFor(0), S.gap); } });
  const headZ = cam.depth(P.head);
  out.push({ z: Math.max(headZ, tz + 0.2), draw: (c) => { circle(c, cam.p(P.head), 10.6, S.base, S.gap, 1.6); } });
  return center;
}

// ---------- aparelhos ----------
function propPieces(m, P, cam, center, out) {
  const S = PALETTE;
  const at = (n) => P[n];
  for (const p of m.props) {
    const zfix = p.z === 'back' ? -1e6 : p.z === 'front' ? 1e6 : null;
    if (p.k === 'tube') {
      for (let i = 0; i + 1 < p.p.length; i++) {
        const a = at(p.p[i]), b = at(p.p[i + 1]);
        const z = zfix ?? cam.depth(mix(a, b, 0.5));
        out.push({ z, draw: (c) => capsule2(c, cam.p(a), cam.p(b), p.r, p.r, S[p.c || 'frame']) });
      }
    } else if (p.k === 'slab') {
      const a = at(p.a), b = at(p.b), ax = norm(sub(b, a)), Z = [0, 0, 1], tn = norm(cross(ax, Z));
      const h = p.t / 2, w = p.w / 2;
      const corner = (e, s, q) => add(add(e, tn, s * h), Z, q * w);
      const C = [corner(a, -1, -1), corner(a, 1, -1), corner(a, 1, 1), corner(a, -1, 1), corner(b, -1, -1), corner(b, 1, -1), corner(b, 1, 1), corner(b, -1, 1)];
      const faces = [[[0, 1, 2, 3], mul(ax, -1)], [[4, 5, 6, 7], ax], [[1, 5, 6, 2], tn], [[0, 4, 7, 3], mul(tn, -1)], [[2, 6, 7, 3], Z], [[0, 4, 5, 1], mul(Z, -1)]];
      const z = zfix ?? cam.depth(mix(a, b, 0.5));
      out.push({ z, draw: (c) => {
        for (const [ix, n] of faces) {
          const k = dot(n, cam.toCam); if (k <= 0) continue;
          const shade = 0.78 + 0.22 * Math.max(0, n[1]) + 0.1 * k;
          c.fillStyle = shadeColor(S[p.c || 'pad'], shade);
          polyPath(c, ix.map((i) => cam.p(C[i])), false); c.fill();
        }
      } });
    } else if (p.k === 'disc') {
      const ctr = at(p.at), n = p.n ? norm(sub(at(p.n[1]), at(p.n[0]))) : [0, 0, 1];
      const e1 = perp([0, 1, 0], n), e2 = cross(n, e1);
      const ring = (o, r) => { const q = []; for (let k = 0; k < 24; k++) { const t = (k / 24) * Math.PI * 2; q.push(cam.p(add(add(o, e1, Math.cos(t) * r), e2, Math.sin(t) * r))); } return q; };
      const z = zfix ?? cam.depth(ctr);
      out.push({ z, draw: (c) => {
        c.globalAlpha = p.ghost ? 1 - 0.68 * clamp01((z - center - 8) / 8) : 1;
        const s = dot(n, cam.toCam) > 0 ? 1 : -1, th = p.r > 10 ? 2.2 : 1.2;
        polyPath(c, ring(add(ctr, n, -s * th), p.r), false); c.fillStyle = shadeColor(S[p.c || 'plate'], 0.75); c.fill();
        polyPath(c, ring(add(ctr, n, s * th), p.r), false); c.fillStyle = S[p.c || 'plate']; c.fill();
        if (p.hub) { polyPath(c, ring(add(ctr, n, s * th), p.hub), false); c.fillStyle = S.plateHub; c.fill(); }
        c.globalAlpha = 1;
      } });
    } else if (p.k === 'ball') {
      const ctr = at(p.at), z = zfix ?? cam.depth(ctr);
      out.push({ z, draw: (c) => circle(c, cam.p(ctr), p.r, S[p.c || 'pad']) });
    }
  }
}
// mistura de duas cores (perto → longe), para a cor mudar aos poucos e não piscar
function mixHex(a, b, t) {
  const A = parseInt(a.slice(1), 16), B = parseInt(b.slice(1), 16);
  const ch = (n, s) => (n >> s) & 255, f = (s) => Math.round(ch(A, s) + (ch(B, s) - ch(A, s)) * t);
  return `rgb(${f(16)},${f(8)},${f(0)})`;
}
const clamp01 = (x) => Math.max(0, Math.min(1, x));
function shadeColor(hex, k) {
  const n = parseInt(hex.slice(1), 16), r = (n >> 16) & 255, g = (n >> 8) & 255, b = n & 255;
  const f = (x) => Math.max(0, Math.min(255, Math.round(x * k)));
  return `rgb(${f(r)},${f(g)},${f(b)})`;
}

// ---------- quadro inteiro ----------
// m: animação; P: pontos do instante; theta: ângulo da câmera (0 = de lado, 90 = de frente)
export function draw(c, m, P, muscles, size, theta) {
  const S = PALETTE, cam = camera(theta ?? m.cam), [x0, y0, z0, x1, y1, z1] = m.bound;
  // enquadramento: projeta os 8 cantos da caixa (muda suave ao girar)
  let sx0 = 1e9, sy0 = 1e9, sx1 = -1e9, sy1 = -1e9;
  for (const x of [x0, x1]) for (const y of [y0, y1]) for (const z of [z0, z1]) {
    const q = cam.p([x, y, z]); sx0 = Math.min(sx0, q[0]); sx1 = Math.max(sx1, q[0]); sy0 = Math.min(sy0, q[1]); sy1 = Math.max(sy1, q[1]);
  }
  const sc = (size * 0.94) / Math.max(sx1 - sx0, sy1 - sy0);
  c.save(); c.fillStyle = S.bg; c.fillRect(0, 0, size, size);
  c.translate(size / 2, size / 2); c.scale(sc, -sc); c.translate(-(sx0 + sx1) / 2, -(sy0 + sy1) / 2);
  // piso: elipse sob a área do exercício
  const cx = (x0 + x1) / 2, cz = (z0 + z1) / 2, rx = (x1 - x0) / 2, rz = (z1 - z0) / 2;
  const fl = []; for (let k = 0; k < 40; k++) { const t = (k / 40) * Math.PI * 2; fl.push(cam.p([cx + Math.cos(t) * rx, 0, cz + Math.sin(t) * rz])); }
  polyPath(c, fl, false); c.fillStyle = S.floor; c.fill();
  // pontos de apoio no chão (pé, joelho, mão, cotovelo): marca escura sob o que encosta no piso
  for (const k of ['he', 'ba', 'to', 'kn', 'ha', 'el']) for (const sd of ['R', 'L']) {
    const q = P[k + sd]; if (!q || q[1] > 8) continue;
    c.globalAlpha = clamp01((8 - q[1]) / 3);
    const ring = []; for (let i = 0; i < 16; i++) { const t = (i / 16) * Math.PI * 2; ring.push(cam.p([q[0] + Math.cos(t) * 4.5, 0, q[2] + Math.sin(t) * 4.5])); }
    polyPath(c, ring, false); c.fillStyle = S.contact; c.fill();
  }
  c.globalAlpha = 1;
  const pieces = [];
  const center = bodyPieces(P, cam, muscles, pieces);
  propPieces(m, P, cam, center, pieces);
  pieces.sort((a, b) => a.z - b.z).forEach((p) => p.draw(c));
  c.restore();
}

// Figura parada para o mapa muscular (de frente e de costas)
export function drawStill(c, m, muscles, size, theta, x0 = 0) {
  draw(c, m, pose(m, 0), muscles, size, theta);
}
