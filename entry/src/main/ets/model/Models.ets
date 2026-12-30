export enum ThemePreference {
  SYSTEM = 'system',
  LIGHT = 'light',
  DARK = 'dark'
}

export enum ProxyModeValue {
  RULE = 'rule',
  GLOBAL = 'global',
  DIRECT = 'direct'
}

export interface ProfileItem {
  id: string;
  name: string;
  url: string;
  isSubscription: boolean;
  updatedAt: number;
  uploadBytes: number;
  downloadBytes: number;
  totalBytes: number;
  expireTimestamp: number;
}

export interface AppSettings {
  theme: string;
  ipv6: boolean;
  mtu: number;
  dnsHijack: boolean;
  dnsMode: string;
  testUrl: string;
  activeProfileId: string;
}

export interface ProxyNodeInfo {
  name: string;
  type: string;
  delay: number;
}

export interface ProxiesResponse {
  mode: string;
  activeGroup: string;
  currentProxy: string;
  nodes: ProxyNodeInfo[];
}

export interface TrafficSnapshot {
  up: number;
  down: number;
  upTotal: number;
  downTotal: number;
  memory: number;
}

export interface ConnectionMetadata {
  network: string;
  type: string;
  sourceIP: string;
  destinationIP: string;
  sourcePort: string;
  destinationPort: string;
  host: string;
  process: string;
}

export interface ConnectionItem {
  id: string;
  metadata: ConnectionMetadata;
  upload: number;
  download: number;
  start: string;
  chains: string[];
  rule: string;
  rulePayload: string;
}

export interface ConnectionsSnapshot {
  downloadTotal: number;
  uploadTotal: number;
  connections: ConnectionItem[];
  memory: number;
}

export interface LogEntry {
  id?: number;
  time: string;
  level: string;
  payload: string;
}

export interface CustomRuleItem {
  id: string;
  enabled: boolean;
  ruleType: string; // DOMAIN-SUFFIX | DOMAIN | DOMAIN-KEYWORD | IP-CIDR
  value: string;
  policy: string; // PROXY | DIRECT | REJECT
}

export interface RuleProviderItem {
  id: string;
  name: string;
  behavior: string; // domain | ipcidr | classical
  url: string;
  policy: string; // DIRECT | PROXY | REJECT
  enabled: boolean;
}

export interface RulesConfig {
  customRules: CustomRuleItem[];
  ruleProviders: RuleProviderItem[];
  finalPolicy: string; // PROXY | DIRECT
  dnsMode?: string;
}

export interface AppSplitConfig {
  mode: string; // 'all' | 'bypass' | 'only'
  apps: string[];
}

export interface PresetHarmonyApp {
  name: string;
  bundleName: string;
}

export interface CoreStatusResult {
  ok: boolean;
  error?: string;
}

export interface ConvertLinksResult {
  ok: boolean;
  yaml?: string;
  count?: number;
  firstName?: string;
  error?: string;
}

export interface DelayResult {
  ok: boolean;
  delay: number;
  error?: string;
}

export interface IpcRequest {
  id: number;
  method: string;
  params: string[];
}

export interface IpcResponse {
  id: number;
  ok: boolean;
  data: string;
  error: string;
}

export function formatBytes(bytes: number): string {
  if (!Number.isFinite(bytes) || bytes <= 0) {
    return '0 B';
  }
  const units: string[] = ['B', 'KB', 'MB', 'GB', 'TB'];
  let val = bytes;
  let idx = 0;
  while (val >= 1024 && idx < units.length - 1) {
    val /= 1024;
    idx++;
  }
  const fixed = idx === 0 ? val.toFixed(0) : val.toFixed(val >= 100 ? 0 : 1);
  return `${fixed} ${units[idx]}`;
}

export function formatSpeed(bytesPerSec: number): string {
  return `${formatBytes(bytesPerSec)}/s`;
}

export function formatDuration(seconds: number): string {
  const s = Math.max(0, Math.floor(seconds));
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const rem = s % 60;
  const pad = (n: number): string => (n < 10 ? `0${n}` : `${n}`);
  if (h > 0) {
    return `${pad(h)}:${pad(m)}:${pad(rem)}`;
  }
  return `${pad(m)}:${pad(rem)}`;
}
