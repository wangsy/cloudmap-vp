// 연결선을 격자 축을 따라 놓는다. 블록을 피하고, 같은 길을 쓰는 선은 차선을 나눈다.
import type { Box, CEdge, CNode } from './layout.ts'

type Seg = { h: boolean; k: number };
export interface Route { id: string; pts: [number, number][]; mid: [number, number]; len: number }

const extent: [number, number] = [0.62, 0.62]

const G = 2; // 0.5칸 해상도 점유 격자

/**
 * 격자 축만 따라가는 직교 라우팅.
 * 후보 경로(L·Z·5구간)를 만들어 장애물 통과·꺾임·길이로 점수를 매기고,
 * 같은 통로를 쓰는 구간에는 차선을 나눠 평행 버스처럼 정렬한다.
 */
export function routeEdges(nodes: CNode[], edges: CEdge[], pos: Record<string, Box>): Map<string, Route> {
  const out = new Map<string, Route>();
  const live = nodes.filter((n) => pos[n.id]);
  if (!live.length) return out;
  const byId = new Map(live.map((n) => [n.id, n]));
  let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
  for (const n of live) { const b = pos[n.id]; x0 = Math.min(x0, b.x - b.w); y0 = Math.min(y0, b.y - b.h); x1 = Math.max(x1, b.x + b.w); y1 = Math.max(y1, b.y + b.h); }
  x0 = Math.floor(x0) - 6; y0 = Math.floor(y0) - 6;
  const W = Math.ceil((x1 + 6 - x0) * G), H = Math.ceil((y1 + 6 - y0) * G);
  const occ = new Uint16Array(W * H);
  const idx = new Map<string, number>();
  live.forEach((n, i) => {
    idx.set(n.id, i + 1);
    const b = pos[n.id];
    const [ex, ey] = extent;
    for (let gx = Math.ceil((b.x - ex - x0) * G); gx <= Math.floor((b.x + ex - x0) * G); gx++)
      for (let gy = Math.ceil((b.y - ey - y0) * G); gy <= Math.floor((b.y + ey - y0) * G); gy++)
        if (gx >= 0 && gy >= 0 && gx < W && gy < H) occ[gy * W + gx] = i + 1;
  });
  const hits = (h: boolean, k: number, a: number, b: number, s: number, t: number) => {
    const lo = Math.min(a, b), hi = Math.max(a, b);
    const kk = Math.round((k - (h ? y0 : x0)) * G);
    let c = 0, last = 0;
    for (let v = Math.ceil((lo - (h ? x0 : y0)) * G); v <= Math.floor((hi - (h ? x0 : y0)) * G); v++) {
      const o = h ? occ[kk * W + v] : occ[v * W + kk];
      if (o && o !== s && o !== t && o !== last) c++;
      last = o ?? 0;
    }
    return c;
  };

  const chosen: { e: CEdge; segs: Seg[]; A: Box; B: Box; ea: [number, number]; eb: [number, number] }[] = [];
  for (const e of edges) {
    const a = byId.get(e.from), b = byId.get(e.to);
    if (!a || !b || a === b) continue;
    const A = pos[a.id], B = pos[b.id];
    const ea = extent, eb = extent;
    const s = idx.get(a.id)!, t = idx.get(b.id)!;
    const cands: Seg[][] = [];
    const r5 = (v: number) => Math.round(v * 2) / 2;
    if (Math.abs(A.y - B.y) < 0.3) cands.push([{ h: true, k: A.y }]);
    if (Math.abs(A.x - B.x) < 0.3) cands.push([{ h: false, k: A.x }]);
    cands.push([{ h: true, k: A.y }, { h: false, k: B.x }], [{ h: false, k: A.x }, { h: true, k: B.y }]);
    const xs = new Set([r5((A.x + B.x) / 2), A.x + A.w / 2, A.x - A.w / 2, B.x + B.w / 2, B.x - B.w / 2, r5((A.x + B.x) / 2) + 1, r5((A.x + B.x) / 2) - 1].map(r5));
    const ys = new Set([r5((A.y + B.y) / 2), A.y + A.h / 2, A.y - A.h / 2, B.y + B.h / 2, B.y - B.h / 2, r5((A.y + B.y) / 2) + 1, r5((A.y + B.y) / 2) - 1].map(r5));
    for (const m of xs) cands.push([{ h: true, k: A.y }, { h: false, k: m }, { h: true, k: B.y }]);
    for (const m of ys) cands.push([{ h: false, k: A.x }, { h: true, k: m }, { h: false, k: B.x }]);
    for (const ya of [A.y - A.h / 2, A.y + A.h / 2]) for (const yb of [B.y - B.h / 2, B.y + B.h / 2]) for (const m of xs) cands.push([{ h: false, k: A.x }, { h: true, k: r5(ya) }, { h: false, k: m }, { h: true, k: r5(yb) }, { h: false, k: B.x }]);
    for (const xa of [A.x - A.w / 2, A.x + A.w / 2]) for (const xb of [B.x - B.w / 2, B.x + B.w / 2]) for (const m of ys) cands.push([{ h: true, k: A.y }, { h: false, k: r5(xa) }, { h: true, k: m }, { h: false, k: r5(xb) }, { h: true, k: B.y }]);
    let best = cands[0], bs = Infinity;
    for (const c of cands) {
      const v = verts(A, B, c);
      let len = 0, bad = 0, dup = 0;
      for (let i = 0; i < c.length; i++) {
        const [p, q] = [v[i], v[i + 1]];
        const l = c[i].h ? Math.abs(p[0] - q[0]) : Math.abs(p[1] - q[1]);
        if (l < 0.3 && c.length > 1) dup++;
        len += l;
        bad += c[i].h ? hits(true, c[i].k, p[0], q[0], s, t) : hits(false, c[i].k, p[1], q[1], s, t);
        // 되돌아 나가는 경로 금지
        if (i > 1 && c.length > 2) {
          const o = v[i - 2];
          const u = c[i - 2].h ? Math.sign(v[i - 1][0] - o[0]) : Math.sign(v[i - 1][1] - o[1]);
          const w = c[i].h ? Math.sign(q[0] - p[0]) : Math.sign(q[1] - p[1]);
          if (u && w && u !== w) dup += 0.35;
        }
      }
      const score = bad * 9 + len * 0.55 + c.length * 1.5 + dup * 6;
      if (score < bs - 1e-9) { bs = score; best = c; }
    }
    chosen.push({ e, segs: best.map((g) => ({ ...g })), A, B, ea, eb });
  }

  // 차선 배정
  const lanes = new Map<string, { c: number; i: number; lo: number; hi: number }[]>();
  chosen.forEach((c, ci) => {
    const v = verts(c.A, c.B, c.segs);
    c.segs.forEach((g, i) => {
      const lo = g.h ? Math.min(v[i][0], v[i + 1][0]) : Math.min(v[i][1], v[i + 1][1]);
      const hi = g.h ? Math.max(v[i][0], v[i + 1][0]) : Math.max(v[i][1], v[i + 1][1]);
      const key = `${g.h ? 'h' : 'v'}${Math.round(g.k * 4)}`;
      (lanes.get(key) ?? lanes.set(key, []).get(key)!).push({ c: ci, i, lo, hi });
    });
  });
  for (const list of lanes.values()) {
    if (list.length < 2) continue;
    list.sort((a, b) => a.lo - b.lo || a.hi - b.hi);
    // 겹치는 구간끼리 묶은 뒤 묶음 안에서만 간격을 벌린다
    let group: typeof list = [], end = -Infinity;
    const flush = () => {
      if (group.length > 1) {
        const ends: number[] = [];
        const lane = group.map((g) => { let l = ends.findIndex((v) => v < g.lo - 0.2); if (l < 0) { l = ends.length; ends.push(0); } ends[l] = g.hi; return l; });
        const n = ends.length, step = Math.min(0.17, 0.95 / n);
        group.forEach((g, i) => { chosen[g.c].segs[g.i].k += (lane[i] - (n - 1) / 2) * step; });
      }
      group = [];
    };
    for (const g of list) { if (g.lo > end + 0.05) flush(); group.push(g); end = Math.max(end, g.hi); if (group.length === 1) end = g.hi; }
    flush();
  }

  for (const c of chosen) {
    const v = verts(c.A, c.B, c.segs, true);
    trim(v, 0, c.segs[0], c.A, c.ea);
    trim(v, v.length - 1, c.segs[c.segs.length - 1], c.B, c.eb);
    let len = 0, bi = 0, bl = -1;
    for (let i = 1; i < v.length; i++) { const l = Math.abs(v[i][0] - v[i - 1][0]) + Math.abs(v[i][1] - v[i - 1][1]); len += l; if (l > bl) { bl = l; bi = i; } }
    out.set(c.e.id, { id: c.e.id, pts: v, len, mid: [(v[bi][0] + v[bi - 1][0]) / 2, (v[bi][1] + v[bi - 1][1]) / 2] });
  }
  return out;
}

function verts(A: Box, B: Box, segs: Seg[], laned = false): [number, number][] {
  const v: [number, number][] = [];
  const f = segs[0], l = segs[segs.length - 1];
  v.push(f.h ? [A.x, laned ? f.k : A.y] : [laned ? f.k : A.x, A.y]);
  for (let i = 0; i < segs.length - 1; i++) v.push(segs[i].h ? [segs[i + 1].k, segs[i].k] : [segs[i].k, segs[i + 1].k]);
  v.push(l.h ? [B.x, laned ? l.k : B.y] : [laned ? l.k : B.x, B.y]);
  return v;
}

function trim(v: [number, number][], i: number, s: Seg, b: Box, e: [number, number]) {
  const o = v[i === 0 ? 1 : i - 1];
  const gap = i === 0 ? 0.04 : 0.14;
  if (s.h) { const d = Math.sign(o[0] - b.x) || 1; v[i][0] = b.x + d * Math.min(e[0] + gap, Math.abs(o[0] - b.x)); }
  else { const d = Math.sign(o[1] - b.y) || 1; v[i][1] = b.y + d * Math.min(e[1] + gap, Math.abs(o[1] - b.y)); }
}

