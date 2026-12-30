// 샘플 넷을 짓는다.  node samples/make.ts   (Node 23.6 이상, 다른 것은 깔지 않는다)
// 난수의 씨앗과 날짜가 정해져 있어 언제 돌려도 같은 파일이 나온다.
import { writeFileSync } from 'node:fs'
import { CLOUDS, type Cloud } from './clouds.ts'
import { kindsOf, look, LEVEL_COLOR } from './kinds.ts'
import { autoLayout, type CEdge, type CNode } from './layout.ts'
import { routeEdges } from './routing.ts'

type Sev = 'CRITICAL' | 'HIGH' | 'MEDIUM' | 'LOW'
interface Finding { id: string; rule: string; sev: Sev; title: string; desc: string; steps: string[] }
interface Bill { label: string; qty: number; unit: string; amount: number }
interface Node extends CNode {
  role: string; region: string; env: string; type?: string; sg?: string; service?: string; findings: Finding[]; cpu: number; mem: number; cpuMax?: number; gb?: number
  created: number; state?: 'ok' | 'stopped'; bill: Bill[]; daily: number[]; series?: Record<string, [number, number][]>; info: [string, string | number][]; cost: number
}
interface Edge extends CEdge { port: string; rps: number; p99: number; src: 'lb' | 'rule' }

const END = Date.UTC(2026, 11, 30), DAY = 86_400_000, HOUR = 3_600_000
const RANK: Record<Sev, number> = { CRITICAL: 4, HIGH: 3, MEDIUM: 2, LOW: 1 }
const RULES: Record<string, [Sev, string, string, string[]]> = {
  ssh: ['CRITICAL', 'SSH 22 인터넷 전체 개방', '방화벽이 22 포트를 0.0.0.0/0 에 열어 두었습니다. 무차별 대입 공격이 바로 닿습니다.', ['0.0.0.0/0 에서 오는 22 포트 규칙을 지웁니다.', '관리형 접속 서비스나 VPN 으로만 들어오게 합니다.']],
  cve: ['HIGH', '패치 안 된 OpenSSL', '로드밸런서 뒤에서 외부 요청을 받는 서버에 고위험 취약점이 있는 OpenSSL 이 깔려 있습니다.', ['이미지의 OpenSSL 을 최신 패치로 올립니다.', '서버를 하나씩 새 이미지로 바꿉니다.']],
  noauth: ['HIGH', '캐시에 인증 없음', '암호 없이 접속할 수 있어 앞단이 뚫리면 세션을 그대로 읽을 수 있습니다.', ['인증 토큰과 전송 암호화를 켭니다.', '들어오는 규칙을 앱 서브넷으로만 좁힙니다.']],
  public: ['HIGH', '버킷이 공개되어 있음', '누구나 목록을 보고 파일을 내려받을 수 있습니다.', ['공개 접근을 막습니다.', '밖에 줄 파일은 기한이 있는 주소로만 줍니다.']],
  meta: ['MEDIUM', '옛 메타데이터 서비스 허용', '옛 방식의 인스턴스 메타데이터가 켜져 있습니다. SSRF 취약점이 있으면 자격 증명이 샐 수 있습니다.', ['앱이 새 방식을 쓰는지 확인합니다.', '옛 방식을 끕니다.']],
  runtime: ['MEDIUM', '지원이 끝난 런타임', '보안 패치가 더 나오지 않는 런타임을 씁니다.', ['지원되는 버전으로 올립니다.', '일부에만 먼저 배포해 확인합니다.']],
  guard: ['MEDIUM', '삭제 보호 꺼짐', '실수 한 번으로 운영 데이터베이스가 지워질 수 있습니다.', ['삭제 보호를 켭니다.', 'IaC 에도 같은 값을 적습니다.']],
  root: ['MEDIUM', '권한이 너무 큰 컨테이너', '컨테이너가 노드 전체의 권한을 갖습니다.', ['privileged 를 끕니다.', '파드 보안 기준을 restricted 로 둡니다.']],
  version: ['LOW', '버전 관리 꺼짐', '지우거나 덮어쓴 파일을 되살릴 수 없습니다.', ['버전 관리를 켭니다.', '옛 버전을 지울 기한을 정합니다.']],
  tls: ['LOW', '옛 TLS 허용', 'TLS 1.0 과 1.1 을 아직 받습니다.', ['TLS 1.2 이상만 받게 바꿉니다.']],
  rotate: ['LOW', '열쇠를 바꾼 지 오래됨', '1년 넘게 같은 열쇠를 씁니다.', ['자동 교체를 켭니다.']],
}
// 역할마다 [기본 값, GB 값, 붙을 수 있는 지적과 그 확률]
const PRICE: Record<string, [number, number, [string, number][]]> = {
  vm: [0, 0.08, [['meta', 0.2]]], k8s: [73, 0, []], pod: [0, 0, [['root', 0.18]]], fn: [38, 0, [['runtime', 0.35]]], lb: [92, 0, [['tls', 0.45]]], waf: [64, 0, []], igw: [0, 0, []], nat: [118, 0, []],
  cdn: [410, 0, []], dns: [2, 0, []], api: [58, 0, []], sql: [420, 0.12, [['guard', 0.4]]], nosql: [165, 0.25, []], cache: [160, 0, []], search: [390, 0.12, []], dw: [1480, 0.02, []], obj: [0, 0.022, [['version', 0.4]]],
  disk: [0, 0.08, []], registry: [14, 0.1, []], queue: [21, 0, []], topic: [9, 0, []], vault: [6, 0, [['rotate', 0.4]]], ml: [560, 0, []],
}
const PORT: Record<string, string> = { vm: '8080 TCP', pod: '8080 TCP', sql: '5432 TCP', cache: '6379 TCP', search: '9200 TCP', disk: 'NVMe', k8s: '6443 TCP' }

function rng(seed: number) {
  let a = seed >>> 0
  return () => { a = (a + 0x6d2b79f5) >>> 0; let t = a; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296 }
}
const cut = (v: number, d = 2) => +v.toFixed(d)

function make(c: Cloud) {
  const r = rng(c.seed), kinds = kindsOf(c.id), nodes: Node[] = [], edges: Edge[] = [], at = new Map<string, Node>()
  const between = (a: number, b: number) => a + r() * (b - a)
  let count = 0
  const flag = (n: Node, key: string) => { const [sev, title, desc, steps] = RULES[key]; n.findings.push({ id: `${c.id}-f${++count}`, rule: `sample-${key}`, sev, title, desc, steps }) }

  function node(role: string, name: string, where: Partial<Node> & { account: string }, x: Partial<Node> = {}): Node {
    if (at.has(name)) throw new Error(`${c.id}: 이름이 겹친다 ${name}`)
    const kind = role === 'internet' ? role : `${c.id}-${role}`, [base, perGb, risks] = PRICE[role] ?? [0, 0, []], busy = ['vm', 'sql', 'cache', 'search', 'k8s'].includes(role)
    const gb = x.gb ?? (perGb ? Math.round(role === 'vm' ? between(50, 200) : role === 'obj' ? between(200, 14000) : between(80, 1800)) : undefined)
    const n: Node = {
      id: name === 'Internet' ? 'internet' : `${c.id}:${name}`, name, kind, role, tier: kinds[kind].tier, region: role === 'internet' ? '' : c.home, env: 'prod', findings: [], cpu: -1, mem: -1,
      created: END - Math.round(between(40, 900)) * DAY, bill: [], daily: [], info: [], cost: 0, ...where, ...x, gb,
    }
    const bill = (label: string, qty: number, unit: string, amount: number) => { if (amount > 0) n.bill.push({ label, qty: cut(qty), unit, amount: cut(amount) }) }
    if (n.state !== 'stopped') { if (n.type) bill(n.type, 720, '시간', c.types[n.type]); bill('기본 요금', 1, '개월', base * between(0.7, 1.5)) }
    bill(role === 'obj' ? '저장 공간' : '스토리지', gb ?? 0, 'GB', (gb ?? 0) * perGb)
    n.cost = cut(n.bill.reduce((a, b) => a + b.amount, 0))
    const wave = Array.from({ length: 30 }, (_, i) => (1 + Math.sin(i / 7 * Math.PI * 2) * 0.12) * between(0.85, 1.15)), sum = wave.reduce((a, b) => a + b, 0)
    n.daily = n.cost > 0 ? wave.map((w) => cut(n.cost * w / sum, 3)) : []
    if (busy && role !== 'k8s') {
      n.state ??= 'ok'
      if (n.state === 'ok') {
        const line = (mid: number, swing: number): [number, number][] => Array.from({ length: 84 }, (_, i) => { const t = END - (84 - i) * 2 * HOUR; return [t, cut(Math.min(98, Math.max(1, mid + Math.sin((i / 12) * Math.PI * 2) * swing + between(-3, 3))), 1)] })
        n.series = { cpu: line(between(12, 68), between(4, 18)), mem: line(between(30, 78), 3) }
        const mean = (p: [number, number][]) => cut(p.reduce((a, v) => a + v[1], 0) / p.length, 1)
        n.cpu = mean(n.series.cpu); n.mem = mean(n.series.mem); n.cpuMax = cut(Math.min(100, Math.max(...n.series.cpu.map((p) => p[1])) + between(2, 15)), 1)
      }
    }
    if (n.subnet && role !== 'igw') n.info.push(['사설 IP', `10.${c.seed}.${Math.floor(between(1, 60))}.${Math.floor(between(4, 250))}`])
    if (role === 'vm') n.info.push(['운영체제', r() < 0.7 ? 'Linux' : 'Windows Server'])
    if (role === 'sql') n.info.push(['백업 보관', `${Math.floor(between(7, 35))}일`])
    for (const [k, p] of risks) if (r() < p) flag(n, k)
    nodes.push(n); at.set(name, n)
    return n
  }
  function edge(a: Node, b: Node, src: 'lb' | 'rule' = 'rule', port = PORT[b.role] ?? '443 HTTPS') { edges.push({ id: `${a.id}>${b.id}`, from: a.id, to: b.id, port, rps: Math.round(between(5, 900)), p99: Math.round(between(3, 240)), src }) }

  const net = node('internet', 'Internet', { account: '' })
  for (const s of c.systems) {
    const A = { account: s.acc, env: s.env ?? 'prod' }, V = { ...A, vpc: s.vpc }, sub = (n: string) => ({ ...V, subnet: `${s.vpc!.replace(/-?(vpc|vcn|net)$/, '')}-${n}`, sg: `${s.acc}-${n}` })
    const many = (what: [string, number, string], where: string): Node[] => Array.from({ length: what[1] }, (_, i) => node('vm', `${what[0]}-${i + 1}`, sub(where), { type: what[2], service: what[0], state: (s.env && s.env !== 'ops' ? r() < 0.4 : r() < 0.03) ? 'stopped' : 'ok' }))
    let gate: Node | undefined
    if (s.vpc && (s.lb || s.bastion)) { gate = node('igw', `${s.acc}-gw`, V); edge(net, gate) }
    let front = gate
    if (s.cdn) { const n = node('cdn', s.cdn, A); edge(net, n); front = n }
    if (s.waf) { const n = node('waf', s.waf, A); edge(front ?? net, n); front = n }
    const lbs = (s.lb ?? []).map((n) => { const b = node('lb', n, sub('public')); edge(front!, b); return b })
    if (s.nat) node('nat', `${s.acc}-nat`, sub('public'))
    const web = s.web ? many(s.web, 'web') : [], app = s.app ? many(s.app, 'app') : [], batch = s.batch ? many(s.batch, 'batch') : []
    const sql = (s.sql ?? []).map((n) => node('sql', n, sub('data'))), cache = (s.cache ?? []).map((n) => node('cache', n, sub('data'))), found = s.search ? node('search', s.search, sub('data')) : undefined
    if (s.bastion) { const b = node('vm', `${s.acc}-bastion`, sub('public'), { type: Object.keys(c.types)[0], state: 'ok' }); b.findings = []; flag(b, 'ssh'); edge(gate!, b, 'rule', '22 SSH'); if (sql[0]) edge(b, sql[0]) }
    const outer = web.length ? web : app, inner = app.length ? app : web
    for (const n of outer) if (lbs[0]) edge(lbs[0], n, 'lb')
    if (web.length && app.length) { if (lbs[1]) for (const n of app) edge(lbs[1], n, 'lb'); web.forEach((n, i) => edge(n, app[i % app.length])) }
    inner.forEach((n, i) => { const to = [sql[0], cache[0], sql[2] ?? sql[0], cache[1] ?? cache[0]].filter(Boolean); if (to.length) edge(n, to[i % to.length]) })
    if (sql[1]) edge(sql[0], sql[1])
    if (found && outer[0]) edge(outer[0], found)
    if (s.k8s) {
      const k = node('k8s', s.k8s.name, sub('k8s'), { head: true })
      const inside = { ...sub('k8s'), cluster: k.id }, pods = s.k8s.pods.map((n) => node('pod', n, inside, { service: n }))
      for (let i = 0; i < s.k8s.nodes; i++) node('vm', `${s.k8s.name}-node-${i + 1}`, inside, { type: s.k8s.type, state: 'ok' })
      const lb = lbs[lbs.length - 1]
      if (lb) pods.slice(0, 2).forEach((p) => edge(lb, p, 'lb'))
      pods.slice(2).forEach((p, i) => edge(pods[i % 2], p))
      if (cache[0]) edge(pods[0], cache[0]); if (sql[0]) edge(pods[1], sql[0])
    }
    for (let i = 0; i < (s.disks ?? 0); i++) { const d = node('disk', `${s.acc}-vol-${i + 1}`, sub('batch')); if (batch[i]) edge(batch[i], d) }
    if (sql[0]) batch.slice(0, 3).forEach((n) => edge(n, sql[0]))
    const obj = (s.obj ?? []).map((n) => node('obj', n, A)), dw = s.dw ? node('dw', s.dw, A) : undefined, ml = (s.ml ?? []).map((n) => node('ml', n, A)), topic = s.topic ? node('topic', s.topic, A) : undefined
    ;(s.flow ?? []).forEach((f, i) => {
      const F = { ...A, service: f }, api = node('api', `${f}-api`, F), a = node('fn', `${f}-accept`, F), q = node('queue', `${f}-queue`, F), b = node('fn', `${f}-work`, F), t = node('nosql', `${f}-state`, F)
      edge(api, a); edge(a, q); edge(q, b); edge(b, t)
      if (obj[i]) edge(b, obj[i]); if (topic && !i) edge(b, topic); if (dw && !i) edge(b, dw); if (ml[0] && !i) edge(b, ml[0])
    })
    if (dw && batch[0]) edge(batch[0], dw)
    if (obj[0]) { const from = inner[0] ?? batch[1]; if (from) edge(from, obj[0]) }
    if (s.vault) node('vault', s.vault, A)
    for (const n of s.registry ?? []) node('registry', n, A)
    for (const n of s.dns ?? []) node('dns', n, A)
  }
  for (const [a, b] of c.links) { const x = at.get(a), y = at.get(b); if (!x || !y) throw new Error(`${c.id}: 연결 ${a} → ${b}`); edge(x, y) }

  // 크게 눈에 띄는 지적은 이야기가 되는 곳에만 붙인다
  const lead = c.systems.filter((s) => s.lb && !s.env)
  for (const s of lead.slice(0, 3)) { const t = at.get(`${(s.web ?? s.app)?.[0]}-2`) ?? at.get(s.k8s?.pods[0] ?? ''); if (t) flag(t, 'cve') }
  for (const n of nodes.filter((n) => n.role === 'cache').slice(0, 2)) flag(n, 'noauth')
  flag(nodes.filter((n) => n.role === 'obj')[1], 'public')

  const { pos, plates } = autoLayout(nodes, edges), routes = routeEdges(nodes, edges, pos)
  const x1 = Math.max(...plates.map((p) => p.rect.x + p.rect.w), ...Object.values(pos).map((b) => b.x + 1)), y1 = Math.max(...plates.map((p) => p.rect.y + p.rect.h), ...Object.values(pos).map((b) => b.y + 1))
  const used = new Set(nodes.map((n) => n.kind)), total = cut(nodes.reduce((a, n) => a + n.cost, 0))
  return {
    v: 1, sample: true, syncedAt: END, from: END - 30 * DAY, to: END, tenancy: c.tenancy, home: c.home, currency: 'USD', total,
    cfg: { currency: 'USD', per: '/월', heat: [150, 400, 1000], level: { account: c.names.account.toLowerCase(), vpc: c.names.vpc.toLowerCase(), subnet: 'subnet' }, names: c.names, cluster: c.cluster },
    levelColors: LEVEL_COLOR,
    kinds: Object.fromEntries(Object.entries(kinds).filter(([k]) => used.has(k)).map(([k, { role: _r, tier: _t, ...d }]) => [k, { ...d, ...look(d.shape, d.color, d.accent) }])),
    bounds: { x: 0, y: 0, w: x1, h: y1 }, plates,
    nodes: nodes.map(({ role: _r, tier: _t, head: _h, ...n }) => ({ ...n, pos: pos[n.id] })),
    edges: edges.map((e) => { const q = routes.get(e.id)!; return { ...e, route: { pts: q.pts.map((p) => p.map((v) => cut(v, 3))), len: cut(q.len), mid: q.mid.map((v) => cut(v, 3)) } } }),
    attackPaths: attacks(nodes, edges),
  }
}

/** 인터넷에서 닿을 수 있는 HIGH 이상의 자원까지 가장 짧은 길 */
function attacks(nodes: Node[], edges: Edge[]) {
  const prev = new Map<string, Edge | null>([['internet', null]]), q = ['internet']
  while (q.length) { const id = q.shift()!; for (const e of edges) if (e.from === id && !prev.has(e.to)) { prev.set(e.to, e); q.push(e.to) } }
  return nodes.flatMap((n) => {
    const f = [...n.findings].sort((a, b) => RANK[b.sev] - RANK[a.sev])[0]
    if (!prev.get(n.id) || !f || RANK[f.sev] < 3) return []
    const es: string[] = [], ns = [n.id]
    for (let e = prev.get(n.id); e; e = prev.get(e.from)) { es.unshift(e.id); ns.unshift(e.from) }
    return [{ id: `internet→${n.id}`, nodes: ns, edges: es, target: n.id, finding: f, score: RANK[f.sev] * 10 - ns.length }]
  }).sort((a, b) => b.score - a.score)
}

for (const c of CLOUDS) {
  const s = make(c), sev = (v: Sev) => s.nodes.reduce((a, n) => a + n.findings.filter((f) => f.sev === v).length, 0), text = JSON.stringify(s)
  writeFileSync(new URL(`./sample-${c.id}.json`, import.meta.url), text)
  console.log(`${c.label}: 자원 ${s.nodes.length}, 연결 ${s.edges.length}, 판 ${s.plates.length}, 크기 ${s.bounds.w}x${s.bounds.h}, 합계 $${Math.round(s.total)}, 지적 ${sev('CRITICAL')}/${sev('HIGH')}/${sev('MEDIUM')}/${sev('LOW')}, 공격 경로 ${s.attackPaths.length}, ${Math.round(text.length / 1024)}KB`)
}
