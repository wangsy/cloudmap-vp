// 자원을 판 위에 겹치지 않게 놓는다. 이어진 것은 흐름 방향으로 세우고, 홀로 선 같은 종류는 격자로 모은다.
export interface CNode { id: string; name: string; kind: string; tier: number; account: string; vpc?: string; subnet?: string; cluster?: string; head?: boolean }
export interface CEdge { id: string; from: string; to: string }
export interface Rect { x: number; y: number; w: number; h: number }
export type Box = Rect
export type PlateLevel = 'account' | 'vpc' | 'subnet' | 'cluster'
export interface Plate { id: string; level: PlateLevel; label: string; rect: Rect; depth: number; members: string[] }
export interface Layout { pos: Record<string, Box>; plates: Plate[] }
const FOOT = { w: 2, h: 2 }

interface Item { w: number; h: number; place: (x: number, y: number) => void; tier: number; key: string }

/** 빈 모서리 후보 중 전체 외곽(w+h)을 가장 적게 늘리는 자리에 놓는다. 아이소메트릭 화면 폭은 w+h에 비례한다. */
function pack(items: Item[], gap: number): { w: number; h: number } {
  const order = [...items].sort((a, b) => b.w * b.h - a.w * a.h || a.tier - b.tier || (a.key < b.key ? -1 : 1));
  const placed: Rect[] = [];
  let W = 0, H = 0;
  for (const it of order) {
    const cand: [number, number][] = [[0, 0]];
    for (const p of placed) {
      cand.push([p.x + p.w + gap, p.y], [p.x, p.y + p.h + gap], [p.x + p.w + gap, 0], [0, p.y + p.h + gap]);
    }
    let best: [number, number] | null = null, bs = Infinity;
    for (const [x, y] of cand) {
      if (placed.some((p) => x < p.x + p.w + gap - 1e-6 && x + it.w + gap - 1e-6 > p.x && y < p.y + p.h + gap - 1e-6 && y + it.h + gap - 1e-6 > p.y)) continue;
      const w = Math.max(W, x + it.w), h = Math.max(H, y + it.h);
      const s = (w + h) * 4 + Math.abs(w - h * 1.25) * 0.9 + (x + y) * 0.12;
      if (s < bs) { bs = s; best = [x, y]; }
    }
    const [x, y] = best!;
    placed.push({ x, y, w: it.w, h: it.h });
    W = Math.max(W, x + it.w); H = Math.max(H, y + it.h);
    it.place(x, y);
  }
  return { w: W, h: H };
}

interface Group { id: string; level?: PlateLevel; label: string; kids: Map<string, Group>; leaves: CNode[] }
const PAD: Record<PlateLevel, number> = { account: 1.5, vpc: 1.5, subnet: 1, cluster: 1 };

/** 연결된 잎 노드를 흐름 방향(x축)으로 층층이 세운다. */
function components(leaves: CNode[], edges: CEdge[]): CNode[][] {
  const ids = new Set(leaves.map((n) => n.id));
  const parent = new Map(leaves.map((n) => [n.id, n.id]));
  const find = (a: string): string => { while (parent.get(a) !== a) a = parent.get(a)!; return a; };
  for (const e of edges) if (ids.has(e.from) && ids.has(e.to)) parent.set(find(e.from), find(e.to));
  const by = new Map<string, CNode[]>();
  for (const n of leaves) { const k = find(n.id); by.set(k, [...(by.get(k) ?? []), n]); }
  return [...by.values()];
}

export function autoLayout(nodes: CNode[], edges: CEdge[]): Layout {
  const byId = new Map(nodes.map((n) => [n.id, n]));
  const root: Group = { id: '', label: '', kids: new Map(), leaves: [] };
  const levels = ['account', 'vpc', 'subnet'] as const;

  for (const n of nodes) {
    const host = n.cluster ? byId.get(n.cluster) : n.head ? n : undefined;
    const ref = host ?? n;
    let g = root;
    for (const l of levels) {
      const v = ref[l];
      if (!v) continue;
      const id = `${g.id}/${l}:${v}`;
      if (!g.kids.has(id)) g.kids.set(id, { id, level: l, label: v, kids: new Map(), leaves: [] });
      g = g.kids.get(id)!;
    }
    if (host) {
      const id = `${g.id}/cluster:${host.id}`;
      if (!g.kids.has(id)) g.kids.set(id, { id, level: 'cluster', label: host.name, kids: new Map(), leaves: [] });
      g = g.kids.get(id)!;
    }
    g.leaves.push(n);
  }

  const pos: Record<string, Box> = {};
  const plates: Plate[] = [];

  const lay = (g: Group, depth: number): { w: number; h: number; place: (x: number, y: number) => void; tier: number; members: string[] } => {
    const items: Item[] = [];
    const members: string[] = [];
    let tier = 9;
    for (const k of g.kids.values()) {
      const r = lay(k, depth + 1);
      items.push({ ...r, key: k.id });
      members.push(...r.members);
      tier = Math.min(tier, r.tier);
    }
    const singles: CNode[] = [];
    for (const comp of components(g.leaves, edges)) {
      if (comp.length === 1) { singles.push(comp[0]); continue; }
      items.push(layered(comp, edges, pos));
    }
    // 서로 이어지지 않은 같은 종류는 밀집 격자로 모은다
    const kinds = new Map<string, CNode[]>();
    for (const n of singles) { const k = n.kind; kinds.set(k, [...(kinds.get(k) ?? []), n]); }
    for (const list of kinds.values()) {
      if (list.length < 4) for (const n of list) items.push(leaf(n, pos));
      else items.push(grid(list, pos));
    }
    for (const n of g.leaves) { members.push(n.id); tier = Math.min(tier, n.tier); }
    const gap = g.level === 'cluster' ? 0.5 : g.level === undefined ? 3 : g.level === 'account' ? 2 : 1;
    const inner = pack(items, gap);
    const pad = g.level ? PAD[g.level] : 0;
    return {
      w: inner.w + pad * 2, h: inner.h + pad * 2, tier, members,
      place: (x, y) => {
        // pack()이 상대 좌표로 놓은 자식들을 절대 좌표로 옮긴다
        const kids = new Set(members);
        for (const id of kids) { const b = pos[id]; b.x += x + pad; b.y += y + pad; }
        for (const p of plates) if (p.id.startsWith(g.id + '/')) { p.rect.x += x + pad; p.rect.y += y + pad; }
        if (g.level) plates.push({ id: g.id, level: g.level, label: g.label, rect: { x, y, w: inner.w + pad * 2, h: inner.h + pad * 2 }, depth, members });
      },
    };
  };
  lay(root, 0).place(0, 0);
  plates.sort((a, b) => a.depth - b.depth);
  return { pos, plates };
}

function leaf(n: CNode, pos: Record<string, Box>): Item {
  const f = FOOT;
  return { ...f, tier: n.tier, key: n.id, place: (x, y) => { pos[n.id] = { x: x + f.w / 2, y: y + f.h / 2, ...f }; } };
}

function grid(list: CNode[], pos: Record<string, Box>): Item {
  const f = list.map(() => FOOT);
  const w = Math.max(...f.map((a) => a.w)), h = Math.max(...f.map((a) => a.h));
  const cols = Math.ceil(Math.sqrt((list.length * h) / w));
  return {
    w: cols * w, h: Math.ceil(list.length / cols) * h, tier: list[0].tier, key: list[0].id,
    place: (x, y) => list.forEach((n, i) => { pos[n.id] = { x: x + (i % cols) * w + w / 2, y: y + Math.floor(i / cols) * h + h / 2, ...f[i] }; }),
  };
}

function layered(comp: CNode[], edges: CEdge[], pos: Record<string, Box>): Item {
  const ids = new Map(comp.map((n) => [n.id, n]));
  const inner = edges.filter((e) => ids.has(e.from) && ids.has(e.to) && e.from !== e.to);
  const depth = new Map(comp.map((n) => [n.id, 0]));
  for (let k = 0; k < comp.length; k++) {
    let moved = false;
    for (const e of inner) {
      const d = depth.get(e.from)! + 1;
      if (d > depth.get(e.to)! && d < comp.length) { depth.set(e.to, d); moved = true; }
    }
    if (!moved) break;
  }
  const used = [...new Set(depth.values())].sort((a, b) => a - b);
  const cols: CNode[][] = used.map((d) => comp.filter((n) => depth.get(n.id) === d));
  // 부모의 평균 위치로 정렬해 선 교차를 줄인다
  const rank = new Map<string, number>();
  cols.forEach((c) => {
    c.sort((a, b) => bary(a) - bary(b));
    c.forEach((n, i) => rank.set(n.id, i - (c.length - 1) / 2));
  });
  function bary(n: CNode) {
    const ps = inner.filter((e) => e.to === n.id && rank.has(e.from)).map((e) => rank.get(e.from)!);
    return ps.length ? ps.reduce((a, b) => a + b, 0) / ps.length : 0;
  }
  const foot = new Map(comp.map((n) => [n.id, FOOT]));
  const gapX = 1;
  const colW = cols.map((c) => Math.max(...c.map((n) => foot.get(n.id)!.w)));
  const colH = cols.map((c) => c.reduce((a, n) => a + foot.get(n.id)!.h, 0));
  const w = colW.reduce((a, b) => a + b, 0) + gapX * (cols.length - 1), h = Math.max(...colH);
  return {
    w, h, tier: Math.min(...comp.map((n) => n.tier)), key: comp[0].id,
    place: (x, y) => {
      let cx = x;
      cols.forEach((c, i) => {
        let cy = y + Math.floor((h - colH[i]) / 2);
        for (const n of c) {
          const f = foot.get(n.id)!;
          pos[n.id] = { x: cx + colW[i] / 2, y: cy + f.h / 2, ...f };
          cy += f.h;
        }
        cx += colW[i] + gapX;
      });
    },
  };
}

export function boundsOf(l: Layout): Rect {
  let x0 = Infinity, y0 = Infinity, x1 = -Infinity, y1 = -Infinity;
  const add = (x: number, y: number, w: number, h: number) => { x0 = Math.min(x0, x); y0 = Math.min(y0, y); x1 = Math.max(x1, x + w); y1 = Math.max(y1, y + h); };
  for (const p of l.plates) add(p.rect.x, p.rect.y, p.rect.w, p.rect.h);
  for (const b of Object.values(l.pos)) add(b.x - b.w / 2, b.y - b.h / 2, b.w, b.h);
  return x0 === Infinity ? { x: -8, y: -8, w: 16, h: 16 } : { x: x0, y: y0, w: x1 - x0, h: y1 - y0 };
}
