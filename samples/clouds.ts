// 가상의 회사 Acme 가 네 클라우드에서 쓰는 자원. 이름, 주소, 금액이 모두 지어낸 것이다.
export interface System {
  /** 계정(구독, 프로젝트, compartment)과 네트워크의 이름 */
  acc: string; vpc?: string; env?: string
  /** 들어오는 길: CDN, 웹 방화벽, 로드밸런서 */
  cdn?: string; waf?: string; lb?: string[]; nat?: boolean; bastion?: boolean
  /** [이름, 대수, 사양] */
  web?: [string, number, string]; app?: [string, number, string]; batch?: [string, number, string]
  sql?: string[]; cache?: string[]; search?: string; disks?: number
  k8s?: { name: string; nodes: number; type: string; pods: string[] }
  /** 네트워크 밖의 서비스. flow 는 API → 함수 → 큐 → 함수 → 테이블 로 이어지는 처리의 이름이다 */
  flow?: string[]; obj?: string[]; dw?: string; ml?: string[]; vault?: string; registry?: string[]; dns?: string[]; topic?: string
}
export interface Cloud {
  id: string; label: string; tenancy: string; home: string; seed: number; cluster: string
  names: Record<'account' | 'vpc' | 'subnet' | 'sg', string>
  /** 사양마다 한 대의 한 달 값(달러) */
  types: Record<string, number>
  systems: System[]
  /** 계정을 넘는 연결 [어디서, 어디로] */
  links: [string, string][]
}

export const CLOUDS: Cloud[] = [
  {
    id: 'aws', label: 'AWS', tenancy: 'acme-commerce', home: 'us-east-1', seed: 11, cluster: 'eks cluster',
    names: { account: 'Account', vpc: 'VPC', subnet: 'Subnet', sg: 'Security group' },
    types: { 't3.large': 61, 'm7i.xlarge': 147, 'c7g.2xlarge': 212, 'r7i.2xlarge': 386, 'g5.xlarge': 734 },
    systems: [
      { acc: 'shop-prod', vpc: 'shop-prod-vpc', cdn: 'shop-cdn', waf: 'shop-web-acl', lb: ['storefront-alb', 'checkout-alb'], nat: true, bastion: true, web: ['storefront', 6, 'm7i.xlarge'], app: ['checkout', 5, 'c7g.2xlarge'], sql: ['orders-primary', 'orders-replica', 'users-db'], cache: ['cart-cache', 'session-cache'], search: 'catalog-search',
        k8s: { name: 'shop-eks', nodes: 6, type: 'm7i.xlarge', pods: ['ad-server', 'recommend', 'coupon', 'review-api'] }, obj: ['shop-static', 'shop-uploads', 'shop-access-logs', 'shop-backup'], vault: 'shop-kms', registry: ['shop-images'], dns: ['shop.example.com'] },
      { acc: 'orders-prod', flow: ['order-intake', 'order-fulfill'], obj: ['invoice-pdf', 'order-events', 'order-dlq-dump'], topic: 'order-updates', vault: 'orders-kms' },
      { acc: 'payments-prod', vpc: 'payments-vpc', lb: ['payments-nlb'], app: ['payment-api', 4, 'c7g.2xlarge'], sql: ['ledger-primary', 'ledger-standby'], cache: ['idempotency-cache'], vault: 'payments-hsm', obj: ['settlement-files', 'payments-audit'] },
      { acc: 'data-platform', vpc: 'data-vpc', batch: ['spark-worker', 9, 'r7i.2xlarge'], sql: ['airflow-meta'], disks: 6, dw: 'sales-warehouse', obj: ['lake-bronze', 'lake-silver', 'lake-gold', 'lake-exports', 'lake-tmp'], flow: ['clickstream'] },
      { acc: 'ml-research', vpc: 'ml-vpc', batch: ['gpu-train', 4, 'g5.xlarge'], disks: 4, ml: ['ranker-endpoint', 'embed-endpoint'], obj: ['model-registry', 'training-sets'] },
      { acc: 'shop-seoul', vpc: 'seoul-vpc', lb: ['seoul-alb'], web: ['seoul-web', 4, 'm7i.xlarge'], sql: ['seoul-replica'], cache: ['seoul-session'], obj: ['seoul-static', 'seoul-logs'], dns: ['kr.shop.example.com'] },
      { acc: 'shop-staging', env: 'staging', vpc: 'staging-vpc', lb: ['staging-alb'], web: ['staging-web', 2, 't3.large'], sql: ['staging-db'], obj: ['staging-artifacts'] },
      { acc: 'platform-tools', env: 'ops', vpc: 'tools-vpc', bastion: true, app: ['ci-runner', 4, 't3.large'], sql: ['tools-db'], registry: ['base-images', 'charts'], vault: 'tools-kms' },
      { acc: 'security-audit', obj: ['cloudtrail-archive', 'config-history', 'flow-logs'], flow: ['threat-triage'], vault: 'audit-kms' },
      { acc: 'sandbox', env: 'dev', vpc: 'sandbox-vpc', app: ['playground', 3, 't3.large'], obj: ['scratch'] },
    ],
    links: [['checkout-1', 'order-intake-api'], ['checkout-2', 'payments-nlb'], ['orders-primary', 'seoul-replica'], ['recommend', 'ranker-endpoint'], ['order-events', 'lake-bronze'], ['shop-access-logs', 'threat-triage-api'], ['model-registry', 'embed-endpoint']],
  },
  {
    id: 'oci', label: 'OCI', tenancy: 'acme-finance', home: 'ap-seoul-1', seed: 23, cluster: 'oke cluster',
    names: { account: 'Compartment', vpc: 'VCN', subnet: 'Subnet', sg: 'NSG' },
    types: { 'E5.Flex': 117, 'A1.Flex': 45, 'X9.Dense': 498, 'E4.Flex': 88 },
    systems: [
      { acc: 'erp-prod', vpc: 'erp-vcn', waf: 'erp-waf', lb: ['erp-lb', 'erp-api-lb'], nat: true, web: ['erp-portal', 4, 'E5.Flex'], app: ['erp-core', 6, 'E5.Flex'], sql: ['erp-atp', 'erp-atp-standby', 'erp-reporting'], cache: ['erp-session'], obj: ['erp-attachments', 'erp-archive', 'erp-backup'], vault: 'erp-vault', dns: ['erp.example.com'] },
      { acc: 'closing-batch', vpc: 'closing-vcn', k8s: { name: 'closing-oke', nodes: 7, type: 'E5.Flex', pods: ['ledger-close', 'tax-engine', 'fx-rates', 'report-render'] }, lb: ['closing-lb'], sql: ['closing-atp'], obj: ['closing-reports', 'closing-inputs'], registry: ['closing-images'] },
      { acc: 'treasury', vpc: 'treasury-vcn', lb: ['treasury-lb'], bastion: true, app: ['cash-desk', 4, 'X9.Dense'], sql: ['treasury-db', 'market-data'], cache: ['quote-cache'], vault: 'treasury-hsm', obj: ['swift-files'] },
      { acc: 'invoice', flow: ['invoice-ocr', 'invoice-match'], ml: ['doc-understanding'], obj: ['invoice-scans', 'invoice-pdf', 'invoice-rejects'], topic: 'invoice-alerts' },
      { acc: 'analytics', vpc: 'analytics-vcn', batch: ['etl-worker', 8, 'E4.Flex'], disks: 5, dw: 'finance-adw', obj: ['lake-raw', 'lake-curated', 'lake-exports'], flow: ['usage-feed'] },
      { acc: 'hr', vpc: 'hr-vcn', lb: ['hr-lb'], web: ['hr-portal', 3, 'A1.Flex'], sql: ['hr-db'], obj: ['hr-documents'], vault: 'hr-vault' },
      { acc: 'mobile-api', vpc: 'mobile-vcn', lb: ['mobile-lb'], k8s: { name: 'mobile-oke', nodes: 4, type: 'A1.Flex', pods: ['push', 'approval', 'profile'] }, cache: ['mobile-cache'], dns: ['m.example.com'] },
      { acc: 'dr-osaka', vpc: 'dr-vcn', env: 'dr', app: ['erp-dr', 3, 'E5.Flex'], sql: ['erp-dr-standby'], obj: ['dr-archive', 'dr-backup'] },
      { acc: 'dev-test', vpc: 'dev-vcn', env: 'dev', lb: ['dev-lb'], app: ['dev-erp', 4, 'A1.Flex'], sql: ['dev-db'], obj: ['dev-artifacts'] },
      { acc: 'shared', vpc: 'shared-vcn', env: 'ops', app: ['monitoring', 3, 'A1.Flex'], search: 'log-search', registry: ['base-images', 'golden'], obj: ['audit-logs', 'terraform-state'], vault: 'shared-vault' },
    ],
    links: [['erp-core-1', 'ledger-close'], ['erp-core-2', 'invoice-ocr-api'], ['erp-atp', 'erp-dr-standby'], ['erp-archive', 'dr-archive'], ['ledger-close', 'treasury-db'], ['approval', 'erp-api-lb'], ['invoice-pdf', 'lake-raw'], ['report-render', 'closing-reports']],
  },
  {
    id: 'gcp', label: 'Google Cloud', tenancy: 'acme-insights', home: 'us-central1', seed: 37, cluster: 'gke cluster',
    names: { account: 'Project', vpc: 'VPC network', subnet: 'Subnet', sg: 'Firewall' },
    types: { 'e2-medium': 24, 'n2-standard-4': 142, 'n2-standard-8': 284, 'a2-highgpu': 2680, 'c3-standard-4': 161 },
    systems: [
      { acc: 'stream-prod', vpc: 'stream-net', lb: ['collector-lb'], nat: true, k8s: { name: 'stream-gke', nodes: 9, type: 'n2-standard-8', pods: ['router', 'sessionizer', 'enrich', 'dedupe', 'schema-reg', 'sink'] }, cache: ['stream-state', 'geo-cache'], sql: ['stream-meta'], flow: ['event-ingest'], obj: ['events-raw', 'events-late', 'checkpoints'] },
      { acc: 'insights-web', vpc: 'web-net', cdn: 'insights-cdn', waf: 'insights-armor', lb: ['insights-lb'], web: ['dashboard', 5, 'n2-standard-4'], app: ['query-api', 4, 'c3-standard-4'], sql: ['insights-pg', 'insights-pg-ha'], cache: ['query-cache'], search: 'insights-search', obj: ['web-static', 'report-exports'], vault: 'insights-secrets', dns: ['insights.example.com'] },
      { acc: 'warehouse', dw: 'events-warehouse', flow: ['load-hourly', 'compact-daily'], obj: ['bronze', 'silver', 'gold', 'exports', 'staging-load', 'archive'], topic: 'load-status' },
      { acc: 'ml-platform', vpc: 'ml-net', batch: ['trainer', 3, 'a2-highgpu'], disks: 3, ml: ['forecast', 'anomaly', 'embedding'], obj: ['features', 'models'], registry: ['ml-images'] },
      { acc: 'ads-bidding', vpc: 'ads-net', lb: ['bidder-lb'], bastion: true, app: ['bidder', 8, 'c3-standard-4'], cache: ['budget-cache', 'user-cache'], sql: ['campaign-db'], obj: ['bid-logs'] },
      { acc: 'maps-geo', vpc: 'geo-net', lb: ['tiles-lb'], web: ['tile-server', 4, 'n2-standard-4'], disks: 4, sql: ['poi-db'], obj: ['map-tiles', 'geo-dumps'] },
      { acc: 'insights-seoul', vpc: 'seoul-net', lb: ['seoul-lb'], web: ['seoul-dash', 3, 'n2-standard-4'], sql: ['seoul-pg'], cache: ['seoul-cache'], obj: ['seoul-static'] },
      { acc: 'insights-stage', env: 'staging', vpc: 'stage-net', lb: ['stage-lb'], web: ['stage-dash', 2, 'e2-medium'], sql: ['stage-pg'] },
      { acc: 'shared-ops', env: 'ops', vpc: 'ops-net', app: ['build-agent', 5, 'e2-medium'], registry: ['base-images', 'helm'], vault: 'ops-secrets', obj: ['tf-state', 'audit-sink'] },
      { acc: 'billing-export', dw: 'billing-dataset', flow: ['cost-report'], obj: ['billing-raw'] },
    ],
    links: [['sink', 'event-ingest-queue'], ['events-raw', 'bronze'], ['query-api-1', 'events-warehouse'], ['query-api-2', 'anomaly'], ['enrich', 'poi-db'], ['insights-pg', 'seoul-pg'], ['gold', 'features'], ['bid-logs', 'load-hourly-api'], ['bidder-1', 'forecast']],
  },
  {
    id: 'azure', label: 'Azure', tenancy: 'acme-retail', home: 'koreacentral', seed: 53, cluster: 'aks cluster',
    names: { account: 'Resource group', vpc: 'VNet', subnet: 'Subnet', sg: 'NSG' },
    types: { B2ms: 61, D4s_v5: 140, D8s_v5: 280, E4s_v5: 184, NC6s: 912 },
    systems: [
      { acc: 'rg-store-prod', vpc: 'vnet-store', cdn: 'fd-store', waf: 'waf-store', lb: ['agw-store'], nat: true, web: ['vm-store-web', 5, 'D4s_v5'], app: ['vm-store-api', 4, 'D4s_v5'], sql: ['sql-orders', 'sql-orders-geo', 'sql-members'], cache: ['redis-basket'], search: 'srch-catalog', obj: ['stmedia', 'stbackup', 'stlogs'], vault: 'kv-store', dns: ['store.example.com'] },
      { acc: 'rg-inventory', vpc: 'vnet-inventory', lb: ['agw-inventory'], k8s: { name: 'aks-inventory', nodes: 6, type: 'D8s_v5', pods: ['stock-api', 'pricing', 'supplier-sync', 'allocator', 'barcode'] }, sql: ['sql-stock'], cache: ['redis-stock'], registry: ['acrinventory'], obj: ['stmanifests'] },
      { acc: 'rg-pos', vpc: 'vnet-pos', lb: ['agw-pos'], bastion: true, app: ['vm-pos-hub', 6, 'D4s_v5'], sql: ['sql-pos'], cache: ['redis-pos'], flow: ['pos-events'], obj: ['streceipts'] },
      { acc: 'rg-orders', flow: ['func-intake', 'func-fulfill', 'func-refund'], topic: 'evgt-orders', obj: ['storders', 'stlabels'], vault: 'kv-orders' },
      { acc: 'rg-analytics', vpc: 'vnet-analytics', batch: ['vm-etl', 7, 'E4s_v5'], disks: 5, dw: 'syn-retail', obj: ['stlakeraw', 'stlakecurated', 'stlakeserve'], ml: ['mlw-demand'] },
      { acc: 'rg-vision', vpc: 'vnet-vision', batch: ['vm-vision', 3, 'NC6s'], disks: 3, ml: ['mlw-shelf'], obj: ['stframes', 'stweights'] },
      { acc: 'rg-loyalty', vpc: 'vnet-loyalty', lb: ['agw-loyalty'], web: ['vm-loyalty', 3, 'B2ms'], sql: ['sql-loyalty'], obj: ['stcampaign'], vault: 'kv-loyalty' },
      { acc: 'rg-store-dr', env: 'dr', vpc: 'vnet-dr', app: ['vm-store-dr', 3, 'D4s_v5'], sql: ['sql-orders-dr'], obj: ['stbackupdr'] },
      { acc: 'rg-staging', env: 'staging', vpc: 'vnet-staging', lb: ['agw-staging'], web: ['vm-stage', 2, 'B2ms'], sql: ['sql-stage'] },
      { acc: 'rg-hub', env: 'ops', vpc: 'vnet-hub', app: ['vm-hub', 4, 'B2ms'], registry: ['acrbase'], vault: 'kv-hub', obj: ['sttfstate', 'staudit'] },
    ],
    links: [['vm-store-api-1', 'func-intake-api'], ['vm-store-api-2', 'agw-inventory'], ['sql-orders', 'sql-orders-dr'], ['stbackup', 'stbackupdr'], ['stock-api', 'mlw-demand'], ['streceipts', 'stlakeraw'], ['vm-loyalty-1', 'sql-members']],
  },
]
