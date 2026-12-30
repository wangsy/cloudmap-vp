// 네 클라우드의 자원 종류와 블록 모양. 역할(role)이 모양과 기호를 정하고, 클라우드가 이름과 색을 정한다.
export type P2 = [number, number]
export interface Prism { base: P2[]; z0: number; z1: number; top?: number; color: string; topColor?: string; smooth?: boolean }
export interface KindDef { role: string; label: string; desc: string; cat: string; shape: string; color: string; accent: string; glyph: string; tier: number }

const rgb = (h: string) => [1, 3, 5].map((i) => parseInt(h.slice(i, i + 2), 16))
const mix = (a: string, b: string, t: number) => { const A = rgb(a), B = rgb(b); return '#' + A.map((v, i) => Math.round(v + (B[i] - v) * t).toString(16).padStart(2, '0')).join('') }
const shade = (c: string, f: number) => (f <= 1 ? mix('#000000', c, f) : mix(c, '#ffffff', Math.min(1, f - 1)))
const box = (w: number, d: number, x = 0, y = 0): P2[] => [[x - w / 2, y - d / 2], [x + w / 2, y - d / 2], [x + w / 2, y + d / 2], [x - w / 2, y + d / 2]]
const ngon = (n: number, r: number, rot = 0): P2[] => Array.from({ length: n }, (_, i) => { const a = rot + (i / n) * Math.PI * 2; return [+(Math.cos(a) * r).toFixed(4), +(Math.sin(a) * r).toFixed(4)] as P2 })

export function look(shape: string, c: string, a: string): { prisms: Prism[]; glyphZ: number; extra?: string } {
  const layers = (base: P2[], h: number, gap: number, smooth = false): Prism[] => [0, 1, 2].flatMap((i) => [
    { base, z0: i * (h + gap), z1: i * (h + gap) + h, color: c, smooth },
    ...(i < 2 ? [{ base: base.map(([x, y]) => [x * 0.93, y * 0.93] as P2), z0: i * (h + gap) + h, z1: (i + 1) * (h + gap), color: shade(c, 0.6), smooth }] : []),
  ])
  switch (shape) {
    case 'box': return { prisms: [{ base: box(1.16, 1.16), z0: 0, z1: 0.58, color: c }], glyphZ: 0.58 }
    case 'cube': return { prisms: [{ base: box(1, 1), z0: 0, z1: 0.86, color: c }], glyphZ: 0.86 }
    case 'octa': return { prisms: [{ base: ngon(8, 0.62, Math.PI / 8), z0: 0, z1: 0.62, color: c }], glyphZ: 0.62 }
    case 'lambda': return { prisms: layers(ngon(8, 0.6, Math.PI / 8), 0.24, 0.045), glyphZ: 0.81 }
    case 'cyl': return { prisms: layers(ngon(28, 0.5), 0.31, 0.05, true), glyphZ: 1.03 }
    case 'redis': return { prisms: layers(box(1, 1), 0.25, 0.05), glyphZ: 0.85 }
    case 'disc': return { prisms: [{ base: ngon(28, 0.66), z0: 0, z1: 0.26, color: c, smooth: true }, { base: ngon(28, 0.5), z0: 0.26, z1: 0.5, color: mix(c, a, 0.16), smooth: true }], glyphZ: 0.5 }
    case 'bucket': return { prisms: [{ base: box(0.62, 0.62), z0: 0, z1: 0.98, top: 1.72, color: c, topColor: shade(c, 0.62) }], glyphZ: 0.98, extra: 'rim' }
    case 'queue': return { prisms: [0, 1, 2, 3].map((i) => ({ base: box(0.26, 0.92, -0.51 + i * 0.34, 0), z0: 0, z1: 0.3, color: i === 3 ? a : c })), glyphZ: 0.3 }
    case 'gateway': return { prisms: [{ base: box(0.46, 1.02, -0.32), z0: 0, z1: 0.62, color: c }, { base: box(0.46, 1.02, 0.32), z0: 0, z1: 0.62, color: c }], glyphZ: 0.62 }
    case 'wall': return { prisms: [{ base: ngon(8, 0.65, Math.PI / 8), z0: 0, z1: 0.14, color: c }, { base: box(1.02, 0.26, 0, -0.16), z0: 0.14, z1: 0.92, color: a }], glyphZ: 0.14 }
    case 'stack': return { prisms: [0, 1, 2].map((i) => ({ base: box(1.06, 1.06), z0: i * 0.31, z1: i * 0.31 + 0.17, color: shade(c, 0.84 + i * 0.12) })), glyphZ: 0.79 }
    case 'disk': return { prisms: [{ base: box(0.86, 0.86), z0: 0, z1: 0.22, color: c }], glyphZ: 0.22 }
    default: throw new Error(`모르는 모양 ${shape}`)
  }
}

// 역할: 설명, 분류, 모양, 기호, 흐름의 층(0 들어오는 곳 → 4 쌓아 두는 곳)
const ROLE: Record<string, [string, string, string, string, number]> = {
  internet: ['외부 사용자 트래픽', 'Networking', 'disc', 'globe', 0],
  vm: ['가상 서버', 'Compute', 'box', 'type', 2],
  k8s: ['관리형 Kubernetes 클러스터', 'Compute', 'octa', 'k8s', 2],
  pod: ['Kubernetes Deployment', 'Compute', 'cube', 'POD', 2],
  fn: ['이벤트로 도는 함수', 'Compute', 'lambda', 'fx', 2],
  lb: ['로드밸런서', 'Networking', 'octa', 'lb', 1],
  waf: ['웹 방화벽', 'Security', 'wall', 'flame', 0],
  igw: ['외부로 나가고 들어오는 문', 'Networking', 'octa', 'gate', 0],
  nat: ['안쪽 서브넷이 밖으로 나가는 길', 'Networking', 'octa', 'swap', 0],
  cdn: ['콘텐츠 전송망', 'Networking', 'disc', 'globe', 0],
  dns: ['도메인 이름 풀이', 'Networking', 'disc', 'globe', 0],
  api: ['API 들어오는 곳', 'Networking', 'gateway', 'code', 1],
  sql: ['관계형 데이터베이스', 'Database', 'cyl', 'SQL', 3],
  nosql: ['키-값 데이터베이스', 'Database', 'cyl', 'bolt', 3],
  cache: ['메모리 캐시', 'Database', 'redis', 'star', 3],
  search: ['검색·로그 분석', 'Database', 'cube', 'search', 3],
  dw: ['데이터 웨어하우스', 'Database', 'stack', '', 4],
  obj: ['오브젝트 스토리지', 'Storage', 'bucket', 'bucket', 4],
  disk: ['블록 스토리지', 'Storage', 'disk', 'disk', 4],
  registry: ['컨테이너 이미지 저장소', 'Storage', 'stack', '', 4],
  queue: ['메시지 큐', 'Integration', 'queue', '', 3],
  topic: ['알림 토픽', 'Integration', 'cube', 'bell', 3],
  vault: ['비밀 값과 열쇠', 'Security', 'cube', 'KEY', 4],
  ml: ['모델 서빙', 'Compute', 'cube', 'AI', 2],
}
const W = '#eef0f4', RED = '#d13a34'
type Skin = Record<string, [string, string, string]>
const SKIN: Record<string, Skin> = {
  aws: {
    vm: ['EC2', W, '#d9771a'], k8s: ['EKS', '#fdf0e2', '#d9771a'], fn: ['Lambda', '#3f3b47', '#f6b23c'], lb: ['ALB', W, '#7b61d8'], waf: ['WAF', '#f0f1f4', '#e5711f'],
    igw: ['Internet Gateway', '#efeafc', '#7b61d8'], nat: ['NAT Gateway', '#efeafc', '#7b61d8'], cdn: ['CloudFront', '#8b6fe0', '#ffffff'], dns: ['Route 53', '#8b6fe0', '#ffffff'], api: ['API Gateway', '#4a4552', '#f6b23c'],
    sql: ['RDS', W, '#2f6fd0'], nosql: ['DynamoDB', '#4a6fd8', '#ffffff'], cache: ['ElastiCache', RED, '#ffffff'], search: ['OpenSearch', '#e8ecf5', '#5b4fd0'], dw: ['Redshift', '#4a6fd8', '#ffffff'],
    obj: ['S3', '#5f9c4b', '#e5f5df'], disk: ['EBS', '#dfe5ee', '#5f9c4b'], registry: ['ECR', '#e8a35c', '#ffffff'], queue: ['SQS', '#d9d3cb', '#c2477f'], topic: ['SNS', '#f6dfe9', '#c2477f'], vault: ['KMS', '#3c2430', '#ff8fa3'], ml: ['SageMaker', '#12806f', '#ffffff'],
  },
  azure: {
    vm: ['Virtual Machine', W, '#0078d4'], k8s: ['AKS', '#e9eefb', '#3569d6'], fn: ['Function App', '#1f5fa8', '#ffc83d'], lb: ['Application Gateway', W, '#57a300'], waf: ['WAF Policy', '#f0f1f4', '#0078d4'],
    igw: ['Public IP', '#e6f2fc', '#0078d4'], nat: ['NAT Gateway', '#e6f2fc', '#0078d4'], cdn: ['Front Door', '#1f86d8', '#ffffff'], dns: ['DNS Zone', '#1f86d8', '#ffffff'], api: ['API Management', '#33507f', '#7fd6ff'],
    sql: ['SQL Database', '#1f86d8', '#ffffff'], nosql: ['Cosmos DB', '#33507f', '#7fd6ff'], cache: ['Cache for Redis', RED, '#ffffff'], search: ['AI Search', '#e6f2fc', '#0078d4'], dw: ['Synapse', '#2f6fd0', '#ffffff'],
    obj: ['Blob Storage', '#2f9fd6', '#e2f4ff'], disk: ['Managed Disk', '#dfe5ee', '#0078d4'], registry: ['Container Registry', '#5a8fd8', '#ffffff'], queue: ['Service Bus', '#d6d2ee', '#7b61d8'], topic: ['Event Grid', '#e9e2fb', '#7b61d8'], vault: ['Key Vault', '#26303f', '#ffd75e'], ml: ['Azure ML', '#0f6fb8', '#ffffff'],
  },
  gcp: {
    vm: ['Compute Engine', W, '#4285f4'], k8s: ['GKE', '#e9eefb', '#4285f4'], fn: ['Cloud Run', '#2b57b8', '#9fc4ff'], lb: ['Cloud Load Balancing', W, '#34a853'], waf: ['Cloud Armor', '#f0f1f4', '#ea4335'],
    igw: ['Cloud Router', '#e8f0fe', '#4285f4'], nat: ['Cloud NAT', '#e8f0fe', '#4285f4'], cdn: ['Cloud CDN', '#34a853', '#ffffff'], dns: ['Cloud DNS', '#4285f4', '#ffffff'], api: ['API Gateway', '#2d3b55', '#9fc4ff'],
    sql: ['Cloud SQL', W, '#4285f4'], nosql: ['Firestore', '#f0a020', '#ffffff'], cache: ['Memorystore', RED, '#ffffff'], search: ['Vertex Search', '#e6eefc', '#4285f4'], dw: ['BigQuery', '#5b8def', '#ffffff'],
    obj: ['Cloud Storage', '#5b8def', '#e8f0ff'], disk: ['Persistent Disk', '#dfe5ee', '#4285f4'], registry: ['Artifact Registry', '#7aa7f5', '#ffffff'], queue: ['Pub/Sub', '#d5e2fb', '#4285f4'], topic: ['Eventarc', '#e0f2e5', '#34a853'], vault: ['Secret Manager', '#2b3242', '#fbbc04'], ml: ['Vertex AI', '#1a73e8', '#ffffff'],
  },
  oci: {
    vm: ['Compute VM', W, '#c74634'], k8s: ['OKE', '#fbeeec', '#c74634'], fn: ['Functions', '#4a3a38', '#f3b0a4'], lb: ['Load Balancer', W, '#c74634'], waf: ['WAF', '#f0f1f4', '#c74634'],
    igw: ['Internet Gateway', '#efeafc', '#7b61d8'], nat: ['NAT Gateway', '#efeafc', '#7b61d8'], cdn: ['CDN', '#8b6fe0', '#ffffff'], dns: ['DNS Zone', '#8b6fe0', '#ffffff'], api: ['API Gateway', '#4a3a38', '#f3b0a4'],
    sql: ['Autonomous DB', '#c74634', '#ffffff'], nosql: ['NoSQL Table', '#8c4a3f', '#ffd9d2'], cache: ['OCI Cache', RED, '#ffffff'], search: ['Search with OpenSearch', '#fbeeec', '#c74634'], dw: ['Data Warehouse', '#b85a4a', '#ffffff'],
    obj: ['Object Storage', '#a9594c', '#ffe9e5'], disk: ['Block Volume', '#e8e2df', '#a9594c'], registry: ['Container Registry', '#cdd9e4', '#5b6480'], queue: ['Queue', '#e2d6d2', '#c2477f'], topic: ['Notifications', '#fae3e8', '#c2477f'], vault: ['Vault', '#26242b', '#f1b64a'], ml: ['Generative AI', '#2d2b33', '#f1b64a'],
  },
}
/** 종류의 열쇠는 `aws-vm` 같은 꼴이다 */
export function kindsOf(p: string): Record<string, KindDef> {
  const skin: Skin = { ...SKIN[p], internet: ['Internet', '#f4f7fc', '#2f6fd0'], pod: ['K8s Deployment', '#f3f6fd', '#3569d6'] }
  return Object.fromEntries(Object.entries(ROLE).map(([role, [desc, cat, shape, glyph, tier]]) => {
    const [label, color, accent] = skin[role]
    return [role === 'internet' ? role : `${p}-${role}`, { role, label, desc, cat, shape, color, accent, glyph, tier }]
  }))
}
export const LEVEL_COLOR = {
  account: { bg: '#4f46c8', fg: '#ffffff', line: '#7f79d8' }, region: { bg: '#7b61d8', fg: '#ffffff', line: '#a78be6' }, vpc: { bg: '#0d7f6b', fg: '#ffffff', line: '#2fae8e' },
  service: { bg: '#4a69ad', fg: '#ffffff', line: '#9db1de' }, sg: { bg: '#2563c0', fg: '#ffffff', line: '#3d86ea' }, subnet: { bg: '#a84d0c', fg: '#ffffff', line: '#e08a3c' }, cluster: { bg: '#f1cc6a', fg: '#2b2205', line: '#c6ab9b' },
}
