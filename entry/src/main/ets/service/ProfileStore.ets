import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { fileIo } from '@kit.CoreFileKit';
import { http } from '@kit.NetworkKit';
import { util } from '@kit.ArkTS';
import libMihuNapi from 'libmihu_napi.so';
import {
  AppSettings,
  AppSplitConfig,
  ConvertLinksResult,
  CoreStatusResult,
  CustomRuleItem,
  DelayResult,
  PresetHarmonyApp,
  ProfileItem,
  ProxiesResponse,
  ProxyNodeInfo,
  RuleProviderItem,
  RulesConfig,
  ThemePreference
} from '../model/Models';

const PREF_NAME = 'mihu_store';
const KEY_PROFILES = 'profiles_json';
const KEY_SETTINGS = 'settings_json';
const KEY_SELECTED_NODES = 'selected_nodes_json';

export const PRESET_HARMONY_APPS: PresetHarmonyApp[] = [
  { name: '微信', bundleName: 'com.tencent.wechat' },
  { name: '支付宝', bundleName: 'com.alipay.mobile.client' },
  { name: '淘宝', bundleName: 'com.taobao.taobao4hmos' },
  { name: '京东', bundleName: 'com.jd.hm.mall' },
  { name: '抖音', bundleName: 'com.ss.hm.ugc.aweme' },
  { name: '哔哩哔哩', bundleName: 'yylx.danmaku.bili' },
  { name: '高德地图', bundleName: 'com.amap.hmapp' },
  { name: '美团', bundleName: 'com.sankuai.hmeituan' },
  { name: '拼多多', bundleName: 'com.xunmeng.pinduoduo' },
  { name: '小红书', bundleName: 'com.xingin.xhs_hos' },
  { name: '招商银行', bundleName: 'cmb.pb' },
  { name: '中国工商银行', bundleName: 'com.icbc.harmonyclient' },
  { name: '云闪付', bundleName: 'com.unionpay.hmos.wallet' },
  { name: '华为浏览器', bundleName: 'com.huawei.hmos.browser' }
];

export function createPresetRuleProviders(presetId: string): RuleProviderItem[] {
  if (presetId === 'loyalsoldier_github') {
    return [
      {
        id: 'private',
        name: 'private',
        behavior: 'domain',
        url: 'https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/private.txt',
        policy: 'DIRECT',
        enabled: true
      },
      {
        id: 'direct',
        name: 'direct',
        behavior: 'domain',
        url: 'https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/direct.txt',
        policy: 'DIRECT',
        enabled: true
      },
      {
        id: 'proxy',
        name: 'proxy',
        behavior: 'domain',
        url: 'https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/proxy.txt',
        policy: 'PROXY',
        enabled: true
      },
      {
        id: 'lancidr',
        name: 'lancidr',
        behavior: 'ipcidr',
        url: 'https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/lancidr.txt',
        policy: 'DIRECT',
        enabled: true
      },
      {
        id: 'cncidr',
        name: 'cncidr',
        behavior: 'ipcidr',
        url: 'https://raw.githubusercontent.com/Loyalsoldier/clash-rules/release/cncidr.txt',
        policy: 'DIRECT',
        enabled: true
      }
    ];
  }
  if (presetId === 'metacubex_cdn') {
    return [
      {
        id: 'mcx_private_site',
        name: 'private_domain',
        behavior: 'domain',
        url: 'https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/private.yaml',
        policy: 'DIRECT',
        enabled: true
      },
      {
        id: 'mcx_cn_site',
        name: 'cn_domain',
        behavior: 'domain',
        url: 'https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/cn.yaml',
        policy: 'DIRECT',
        enabled: true
      },
      {
        id: 'mcx_proxy_site',
        name: 'geolocation_not_cn',
        behavior: 'domain',
        url: 'https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geosite/geolocation-!cn.yaml',
        policy: 'PROXY',
        enabled: true
      },
      {
        id: 'mcx_private_ip',
        name: 'private_ip',
        behavior: 'ipcidr',
        url: 'https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geoip/private.yaml',
        policy: 'DIRECT',
        enabled: true
      },
      {
        id: 'mcx_cn_ip',
        name: 'cn_ip',
        behavior: 'ipcidr',
        url: 'https://testingcf.jsdelivr.net/gh/MetaCubeX/meta-rules-dat@meta/geo/geoip/cn.yaml',
        policy: 'DIRECT',
        enabled: true
      }
    ];
  }
  return [
    {
      id: 'private',
      name: 'private',
      behavior: 'domain',
      url: 'https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/private.txt',
      policy: 'DIRECT',
      enabled: true
    },
    {
      id: 'direct',
      name: 'direct',
      behavior: 'domain',
      url: 'https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/direct.txt',
      policy: 'DIRECT',
      enabled: true
    },
    {
      id: 'proxy',
      name: 'proxy',
      behavior: 'domain',
      url: 'https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/proxy.txt',
      policy: 'PROXY',
      enabled: true
    },
    {
      id: 'lancidr',
      name: 'lancidr',
      behavior: 'ipcidr',
      url: 'https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/lancidr.txt',
      policy: 'DIRECT',
      enabled: true
    },
    {
      id: 'cncidr',
      name: 'cncidr',
      behavior: 'ipcidr',
      url: 'https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/cncidr.txt',
      policy: 'DIRECT',
      enabled: true
    }
  ];
}

export function createDefaultRulesConfig(): RulesConfig {
  return {
    customRules: [],
    ruleProviders: createPresetRuleProviders('loyalsoldier_cdn'),
    finalPolicy: 'PROXY',
    dnsMode: 'redir-host'
  };
}

export const DEFAULT_CLASH_YAML: string = `mixed-port: 7890
allow-lan: false
mode: rule
unified-delay: true
log-level: info
ipv6: false

dns:
  enable: true
  enhanced-mode: redir-host
  respect-rules: true
  default-nameserver:
    - 223.5.5.5
    - 119.29.29.29
  direct-nameserver:
    - 223.5.5.5
    - 119.29.29.29
  proxy-server-nameserver:
    - 223.5.5.5
    - 119.29.29.29
  nameserver:
    - 223.5.5.5#DIRECT
    - 119.29.29.29#DIRECT
  nameserver-policy:
    "+.cn":
      - 223.5.5.5#DIRECT
      - 119.29.29.29#DIRECT
    "+.jsdelivr.net":
      - 223.5.5.5#DIRECT
      - 119.29.29.29#DIRECT
    "rule-set:direct":
      - 223.5.5.5#DIRECT
      - 119.29.29.29#DIRECT
    "rule-set:proxy":
      - https://dns.cloudflare.com/dns-query
      - https://dns.google/dns-query

sniffer:
  enable: true
  force-dns-mapping: true
  parse-pure-ip: true
  sniff:
    HTTP:
      ports: [80, 8080-8880]
    TLS:
      ports: [443, 8443]
    QUIC:
      ports: [443, 8443]

proxy-groups:
  - name: "PROXY"
    type: select
    proxies:
      - DIRECT

rule-providers:
  private:
    type: http
    behavior: domain
    url: "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/private.txt"
    path: ./ruleset/private.yaml
    interval: 86400
  lancidr:
    type: http
    behavior: ipcidr
    url: "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/lancidr.txt"
    path: ./ruleset/lancidr.yaml
    interval: 86400
  direct:
    type: http
    behavior: domain
    url: "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/direct.txt"
    path: ./ruleset/direct.yaml
    interval: 86400
  cncidr:
    type: http
    behavior: ipcidr
    url: "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/cncidr.txt"
    path: ./ruleset/cncidr.yaml
    interval: 86400
  proxy:
    type: http
    behavior: domain
    url: "https://testingcf.jsdelivr.net/gh/Loyalsoldier/clash-rules@release/proxy.txt"
    path: ./ruleset/proxy.yaml
    interval: 86400

rules:
  - DOMAIN-SUFFIX,jsdelivr.net,DIRECT
  - RULE-SET,private,DIRECT
  - RULE-SET,direct,DIRECT
  - RULE-SET,proxy,PROXY
  - RULE-SET,lancidr,DIRECT,no-resolve
  - RULE-SET,cncidr,DIRECT
  - MATCH,PROXY
`;

export class ProfileStore {
  private static instance: ProfileStore | undefined;
  private pref: preferences.Preferences | undefined;
  private filesDir: string = '';
  private profilesDir: string = '';
  private profiles: ProfileItem[] = [];
  private selectedNodes: Record<string, string> = {};
  private rulesFilePath: string = '';
  private rulesConfig: RulesConfig = createDefaultRulesConfig();
  private appSplitFilePath: string = '';
  private appSplitConfig: AppSplitConfig = { mode: 'all', apps: [] };
  private settings: AppSettings = {
    theme: ThemePreference.SYSTEM,
    ipv6: false,
    mtu: 1400,
    dnsHijack: true,
    dnsMode: 'redir-host',
    testUrl: 'https://www.gstatic.com/generate_204',
    activeProfileId: ''
  };

  static getInstance(): ProfileStore {
    if (!ProfileStore.instance) {
      ProfileStore.instance = new ProfileStore();
    }
    return ProfileStore.instance;
  }

  init(context: common.Context): void {
    this.filesDir = context.filesDir;
    this.profilesDir = `${this.filesDir}/profiles`;
    this.rulesFilePath = `${this.filesDir}/rules_config.json`;
    this.appSplitFilePath = `${this.filesDir}/app_split_config.json`;
    try {
      if (!fileIo.accessSync(this.profilesDir)) {
        fileIo.mkdirSync(this.profilesDir, true);
      }
    } catch {
      // Ignore if exists
    }
    try {
      libMihuNapi.initCore(`${this.filesDir}/mihomo_ui`);
    } catch {
      // Ignore if already initialized
    }

    this.pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const rawSettings = this.pref.getSync(KEY_SETTINGS, '') as string;
    if (rawSettings) {
      try {
        const parsed = JSON.parse(rawSettings) as AppSettings;
        this.settings = {
          theme: parsed.theme || ThemePreference.SYSTEM,
          ipv6: parsed.ipv6 ?? false,
          mtu: parsed.mtu || 1400,
          dnsHijack: parsed.dnsHijack ?? true,
          dnsMode: parsed.dnsMode === 'fake-ip' ? 'fake-ip' : 'redir-host',
          testUrl: parsed.testUrl || 'https://www.gstatic.com/generate_204',
          activeProfileId: parsed.activeProfileId || ''
        };
      } catch {
        // Keep defaults
      }
    }

    const rawProfiles = this.pref.getSync(KEY_PROFILES, '') as string;
    if (rawProfiles) {
      try {
        this.profiles = JSON.parse(rawProfiles) as ProfileItem[];
      } catch {
        this.profiles = [];
      }
    }

    const rawSelectedNodes = this.pref.getSync(KEY_SELECTED_NODES, '') as string;
    if (rawSelectedNodes) {
      try {
        this.selectedNodes = JSON.parse(rawSelectedNodes) as Record<string, string>;
      } catch {
        this.selectedNodes = {};
      }
    }

    if (this.profiles.length === 0) {
      this.createDefaultProfile();
    }
    if (!this.settings.activeProfileId && this.profiles.length > 0) {
      this.settings.activeProfileId = this.profiles[0].id;
      this.saveSettings();
    }
    this.loadRulesConfigFromFile();
    if (this.rulesConfig.dnsMode !== this.settings.dnsMode) {
      this.rulesConfig.dnsMode = this.settings.dnsMode;
      this.writeRulesConfigFile();
    }
    this.loadAppSplitConfigFromFile();
  }

  private loadAppSplitConfigFromFile(): void {
    try {
      if (fileIo.accessSync(this.appSplitFilePath)) {
        const stat = fileIo.statSync(this.appSplitFilePath);
        if (stat.size > 0) {
          const file = fileIo.openSync(this.appSplitFilePath, fileIo.OpenMode.READ_ONLY);
          const buf = new ArrayBuffer(stat.size);
          fileIo.readSync(file.fd, buf);
          fileIo.closeSync(file);
          const decoder = new util.TextDecoder('utf-8');
          const raw = decoder.decodeToString(new Uint8Array(buf));
          const parsed = JSON.parse(raw) as AppSplitConfig;
          const mode = (parsed.mode === 'bypass' || parsed.mode === 'only') ? parsed.mode : 'all';
          this.appSplitConfig = {
            mode: mode,
            apps: parsed.apps ?? []
          };
          return;
        }
      }
    } catch {
      // Fallback to default
    }
    this.appSplitConfig = { mode: 'all', apps: [] };
    this.writeAppSplitConfigFile();
  }

  private writeAppSplitConfigFile(): void {
    if (!this.appSplitFilePath) {
      return;
    }
    try {
      const file = fileIo.openSync(
        this.appSplitFilePath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      const encoder = new util.TextEncoder();
      const bytes = encoder.encodeInto(JSON.stringify(this.appSplitConfig));
      fileIo.writeSync(file.fd, bytes.buffer);
      fileIo.closeSync(file);
    } catch {
      // Ignore write error
    }
  }

  getAppSplitConfig(): AppSplitConfig {
    const appsCopy: string[] = [];
    for (let i = 0; i < this.appSplitConfig.apps.length; i++) {
      appsCopy.push(this.appSplitConfig.apps[i]);
    }
    return {
      mode: this.appSplitConfig.mode,
      apps: appsCopy
    };
  }

  saveAppSplitConfig(next: AppSplitConfig): void {
    const mode = (next.mode === 'bypass' || next.mode === 'only') ? next.mode : 'all';
    const seen = new Set<string>();
    const cleanApps: string[] = [];
    for (let i = 0; i < next.apps.length; i++) {
      const b = next.apps[i].trim();
      if (b && !seen.has(b)) {
        seen.add(b);
        cleanApps.push(b);
      }
    }
    this.appSplitConfig = {
      mode: mode,
      apps: cleanApps
    };
    this.writeAppSplitConfigFile();
  }

  private createDefaultProfile(): void {
    const id = 'default_starter';
    const item: ProfileItem = {
      id: id,
      name: '默认示例配置',
      url: '',
      isSubscription: false,
      updatedAt: Date.now(),
      uploadBytes: 0,
      downloadBytes: 0,
      totalBytes: 0,
      expireTimestamp: 0
    };
    this.writeYamlFile(id, DEFAULT_CLASH_YAML);
    this.profiles = [item];
    this.settings.activeProfileId = id;
    this.saveProfiles();
    this.saveSettings();
  }

  private loadRulesConfigFromFile(): void {
    try {
      if (fileIo.accessSync(this.rulesFilePath)) {
        const stat = fileIo.statSync(this.rulesFilePath);
        if (stat.size > 0) {
          const file = fileIo.openSync(this.rulesFilePath, fileIo.OpenMode.READ_ONLY);
          const buf = new ArrayBuffer(stat.size);
          fileIo.readSync(file.fd, buf);
          fileIo.closeSync(file);
          const decoder = new util.TextDecoder('utf-8');
          const raw = decoder.decodeToString(new Uint8Array(buf));
          const parsed = JSON.parse(raw) as RulesConfig;
          this.rulesConfig = {
            customRules: parsed.customRules ?? [],
            ruleProviders: parsed.ruleProviders ?? createPresetRuleProviders('loyalsoldier_cdn'),
            finalPolicy: parsed.finalPolicy === 'DIRECT' ? 'DIRECT' : 'PROXY',
            dnsMode: parsed.dnsMode === 'fake-ip' ? 'fake-ip' : 'redir-host'
          };
          return;
        }
      }
    } catch {
      // Fallback to defaults
    }
    this.rulesConfig = createDefaultRulesConfig();
    this.writeRulesConfigFile();
  }

  private writeRulesConfigFile(): void {
    if (!this.rulesFilePath) {
      return;
    }
    this.rulesConfig.dnsMode = this.settings.dnsMode === 'fake-ip' ? 'fake-ip' : 'redir-host';
    try {
      const file = fileIo.openSync(
        this.rulesFilePath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      const encoder = new util.TextEncoder();
      const bytes = encoder.encodeInto(JSON.stringify(this.rulesConfig));
      fileIo.writeSync(file.fd, bytes.buffer);
      fileIo.closeSync(file);
    } catch {
      // Ignore write error
    }
  }

  getRulesConfig(): RulesConfig {
    const customRules: CustomRuleItem[] = [];
    for (let i = 0; i < this.rulesConfig.customRules.length; i++) {
      const r = this.rulesConfig.customRules[i];
      const item: CustomRuleItem = {
        id: r.id,
        enabled: r.enabled,
        ruleType: r.ruleType,
        value: r.value,
        policy: r.policy
      };
      customRules.push(item);
    }
    const ruleProviders: RuleProviderItem[] = [];
    for (let i = 0; i < this.rulesConfig.ruleProviders.length; i++) {
      const rp = this.rulesConfig.ruleProviders[i];
      const item: RuleProviderItem = {
        id: rp.id,
        name: rp.name,
        behavior: rp.behavior,
        url: rp.url,
        policy: rp.policy,
        enabled: rp.enabled
      };
      ruleProviders.push(item);
    }
    return {
      customRules: customRules,
      ruleProviders: ruleProviders,
      finalPolicy: this.rulesConfig.finalPolicy,
      dnsMode: this.rulesConfig.dnsMode === 'fake-ip' ? 'fake-ip' : 'redir-host'
    };
  }

  saveRulesConfig(next: RulesConfig): void {
    this.rulesConfig = {
      customRules: next.customRules,
      ruleProviders: next.ruleProviders,
      finalPolicy: next.finalPolicy === 'DIRECT' ? 'DIRECT' : 'PROXY',
      dnsMode: this.settings.dnsMode === 'fake-ip' ? 'fake-ip' : 'redir-host'
    };
    this.writeRulesConfigFile();
  }

  addQuickCustomRule(ruleType: string, value: string, policy: string): RulesConfig {
    const trimmed = value.trim();
    if (!trimmed) {
      return this.getRulesConfig();
    }
    const nextRules: CustomRuleItem[] = [];
    const newItem: CustomRuleItem = {
      id: `cr_${Date.now()}`,
      enabled: true,
      ruleType: ruleType,
      value: trimmed,
      policy: policy
    };
    nextRules.push(newItem);
    for (let i = 0; i < this.rulesConfig.customRules.length; i++) {
      const r = this.rulesConfig.customRules[i];
      if (r.ruleType === ruleType && r.value.toLowerCase() === trimmed.toLowerCase()) {
        continue;
      }
      nextRules.push(r);
    }
    this.saveRulesConfig({
      customRules: nextRules,
      ruleProviders: this.rulesConfig.ruleProviders,
      finalPolicy: this.rulesConfig.finalPolicy
    });
    return this.getRulesConfig();
  }

  getFilesDir(): string {
    return this.filesDir;
  }

  getProfiles(): ProfileItem[] {
    return [...this.profiles];
  }

  getSettings(): AppSettings {
    return {
      theme: this.settings.theme,
      ipv6: this.settings.ipv6,
      mtu: this.settings.mtu,
      dnsHijack: this.settings.dnsHijack,
      dnsMode: this.settings.dnsMode,
      testUrl: this.settings.testUrl,
      activeProfileId: this.settings.activeProfileId
    };
  }

  updateSettings(next: AppSettings): void {
    const nextDnsMode = next.dnsMode === 'fake-ip' ? 'fake-ip' : 'redir-host';
    this.settings = {
      theme: next.theme,
      ipv6: next.ipv6,
      mtu: next.mtu,
      dnsHijack: next.dnsHijack,
      dnsMode: nextDnsMode,
      testUrl: next.testUrl,
      activeProfileId: next.activeProfileId
    };
    this.saveSettings();
    if (this.rulesFilePath) {
      this.rulesConfig.dnsMode = nextDnsMode;
      this.writeRulesConfigFile();
    }
  }

  getActiveProfile(): ProfileItem | undefined {
    const found = this.profiles.find((p: ProfileItem) => p.id === this.settings.activeProfileId);
    return found ?? (this.profiles.length > 0 ? this.profiles[0] : undefined);
  }

  setActiveProfile(id: string): void {
    this.settings.activeProfileId = id;
    this.saveSettings();
  }

  getSelectedNode(profileId: string): string {
    if (!profileId) {
      return '';
    }
    return this.selectedNodes[profileId] ?? '';
  }

  setSelectedNode(profileId: string, proxyName: string): void {
    if (!profileId || !proxyName) {
      return;
    }
    this.selectedNodes[profileId] = proxyName;
    this.saveSelectedNodes();
  }

  parseProfileProxies(profileId: string): ProxiesResponse {
    const emptyResp: ProxiesResponse = {
      mode: 'rule',
      activeGroup: 'PROXY',
      currentProxy: '',
      nodes: []
    };
    if (!profileId) {
      return emptyResp;
    }
    const yamlText = this.readProfileYaml(profileId);
    if (!yamlText) {
      return emptyResp;
    }
    try {
      const raw = libMihuNapi.parseProxies(yamlText);
      const parsed = JSON.parse(raw) as ProxiesResponse;
      const nodes: ProxyNodeInfo[] = parsed.nodes ?? [];
      let currentProxy = parsed.currentProxy || '';
      const saved = this.getSelectedNode(profileId);
      if (saved && nodes.some((n: ProxyNodeInfo) => n.name === saved)) {
        currentProxy = saved;
      }
      return {
        mode: parsed.mode || 'rule',
        activeGroup: parsed.activeGroup || 'PROXY',
        currentProxy: currentProxy,
        nodes: nodes
      };
    } catch {
      return emptyResp;
    }
  }

  async testOfflineDelayWithYaml(
    yamlText: string,
    proxyName: string,
    testUrl: string,
    timeoutMs: number
  ): Promise<DelayResult> {
    if (!yamlText) {
      return { ok: false, delay: 0, error: '配置内容为空' };
    }
    try {
      const raw = await libMihuNapi.testOfflineDelay(yamlText, proxyName, testUrl, timeoutMs);
      return JSON.parse(raw) as DelayResult;
    } catch (e) {
      const err = e as Error;
      return { ok: false, delay: 0, error: err.message };
    }
  }

  async testOfflineDelay(
    profileId: string,
    proxyName: string,
    testUrl: string,
    timeoutMs: number
  ): Promise<DelayResult> {
    const yamlText = this.readProfileYaml(profileId);
    return await this.testOfflineDelayWithYaml(yamlText, proxyName, testUrl, timeoutMs);
  }

  getProfileYamlPath(id: string): string {
    return `${this.profilesDir}/${id}.yaml`;
  }

  readProfileYaml(id: string): string {
    const filePath = `${this.profilesDir}/${id}.yaml`;
    try {
      const stat = fileIo.statSync(filePath);
      if (stat.size <= 0) {
        return '';
      }
      const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      const decoder = new util.TextDecoder('utf-8');
      return decoder.decodeToString(new Uint8Array(buf));
    } catch {
      return '';
    }
  }

  writeYamlFile(id: string, yamlText: string): void {
    const filePath = `${this.profilesDir}/${id}.yaml`;
    const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    const encoder = new util.TextEncoder();
    const bytes = encoder.encodeInto(yamlText);
    fileIo.writeSync(file.fd, bytes.buffer);
    fileIo.closeSync(file);
  }

  validateYaml(yamlText: string): CoreStatusResult {
    try {
      const raw = libMihuNapi.validateConfig(yamlText);
      return JSON.parse(raw) as CoreStatusResult;
    } catch (e) {
      const err = e as Error;
      return { ok: false, error: err.message };
    }
  }

  convertShareLinks(rawText: string): ConvertLinksResult {
    try {
      const raw = libMihuNapi.convertLinks(rawText);
      return JSON.parse(raw) as ConvertLinksResult;
    } catch (e) {
      const err = e as Error;
      return { ok: false, error: err.message };
    }
  }

  isShareLinkText(text: string): boolean {
    const lower = text.trim().toLowerCase();
    const prefixes: string[] = [
      'vless://', 'vmess://', 'trojan://', 'ss://', 'ssr://',
      'hysteria://', 'hysteria2://', 'hy2://', 'tuic://', 'anytls://'
    ];
    for (let i = 0; i < prefixes.length; i++) {
      if (lower.includes(prefixes[i])) {
        return true;
      }
    }
    return false;
  }

  addShareLinksProfile(name: string, rawLinks: string): ProfileItem {
    const conv = this.convertShareLinks(rawLinks);
    if (!conv.ok || !conv.yaml) {
      throw new Error(conv.error ?? '节点链接解析失败');
    }
    const id = `node_${Date.now()}`;
    this.writeYamlFile(id, conv.yaml);
    const defaultName = (conv.count && conv.count > 1)
      ? `${conv.firstName ?? '节点'} 等 ${conv.count} 个`
      : (conv.firstName || '节点配置');
    const item: ProfileItem = {
      id: id,
      name: name.trim() || defaultName,
      url: '',
      isSubscription: false,
      updatedAt: Date.now(),
      uploadBytes: 0,
      downloadBytes: 0,
      totalBytes: 0,
      expireTimestamp: 0
    };
    this.profiles.unshift(item);
    this.settings.activeProfileId = id;
    this.saveProfiles();
    this.saveSettings();
    return item;
  }

  addLocalProfile(name: string, yamlText: string): ProfileItem {
    let finalYaml = yamlText;
    if (this.isShareLinkText(yamlText)) {
      const conv = this.convertShareLinks(yamlText);
      if (conv.ok && conv.yaml) {
        finalYaml = conv.yaml;
      }
    }
    const check = this.validateYaml(finalYaml);
    if (!check.ok) {
      const conv = this.convertShareLinks(yamlText);
      if (conv.ok && conv.yaml) {
        finalYaml = conv.yaml;
      } else {
        throw new Error(check.error ?? '配置校验失败');
      }
    }
    const id = `p_${Date.now()}`;
    this.writeYamlFile(id, finalYaml);
    const item: ProfileItem = {
      id: id,
      name: name.trim() || '本地配置',
      url: '',
      isSubscription: false,
      updatedAt: Date.now(),
      uploadBytes: 0,
      downloadBytes: 0,
      totalBytes: 0,
      expireTimestamp: 0
    };
    this.profiles.unshift(item);
    if (!this.settings.activeProfileId) {
      this.settings.activeProfileId = id;
      this.saveSettings();
    }
    this.saveProfiles();
    return item;
  }

  renameProfile(id: string, newName: string): void {
    const trimmed = newName.trim();
    if (!trimmed) {
      throw new Error('名称不能为空');
    }
    this.profiles = this.profiles.map((p: ProfileItem) => {
      if (p.id === id) {
        p.name = trimmed;
      }
      return p;
    });
    this.saveProfiles();
  }

  updateProfileYaml(id: string, name: string, yamlText: string): void {
    const check = this.validateYaml(yamlText);
    if (!check.ok) {
      throw new Error(check.error ?? '配置校验失败');
    }
    this.writeYamlFile(id, yamlText);
    this.profiles = this.profiles.map((p: ProfileItem) => {
      if (p.id === id) {
        p.name = name.trim() || p.name;
        p.updatedAt = Date.now();
      }
      return p;
    });
    this.saveProfiles();
  }

  async addSubscriptionProfile(name: string, url: string): Promise<ProfileItem> {
    const fetched = await this.fetchSubscription(url);
    let finalYaml = fetched.body;
    const check = this.validateYaml(finalYaml);
    if (!check.ok) {
      const conv = this.convertShareLinks(fetched.body);
      if (conv.ok && conv.yaml) {
        finalYaml = conv.yaml;
      } else {
        throw new Error(`订阅内容不是有效的 Clash 配置或节点链接: ${check.error ?? ''}`);
      }
    }
    const id = `sub_${Date.now()}`;
    this.writeYamlFile(id, finalYaml);
    const item: ProfileItem = {
      id: id,
      name: name.trim() || fetched.filename || '订阅配置',
      url: url.trim(),
      isSubscription: true,
      updatedAt: Date.now(),
      uploadBytes: fetched.upload,
      downloadBytes: fetched.download,
      totalBytes: fetched.total,
      expireTimestamp: fetched.expire
    };
    this.profiles.unshift(item);
    this.settings.activeProfileId = id;
    this.saveProfiles();
    this.saveSettings();
    return item;
  }

  async refreshSubscription(id: string): Promise<ProfileItem> {
    const target = this.profiles.find((p: ProfileItem) => p.id === id);
    if (!target || !target.isSubscription || !target.url) {
      throw new Error('该配置不是可刷新的订阅');
    }
    const fetched = await this.fetchSubscription(target.url);
    let finalYaml = fetched.body;
    const check = this.validateYaml(finalYaml);
    if (!check.ok) {
      const conv = this.convertShareLinks(fetched.body);
      if (conv.ok && conv.yaml) {
        finalYaml = conv.yaml;
      } else {
        throw new Error(`订阅校验失败: ${check.error ?? ''}`);
      }
    }
    this.writeYamlFile(id, finalYaml);
    target.updatedAt = Date.now();
    target.uploadBytes = fetched.upload;
    target.downloadBytes = fetched.download;
    target.totalBytes = fetched.total;
    target.expireTimestamp = fetched.expire;
    this.saveProfiles();
    return target;
  }

  deleteProfile(id: string): void {
    this.profiles = this.profiles.filter((p: ProfileItem) => p.id !== id);
    try {
      const filePath = `${this.profilesDir}/${id}.yaml`;
      if (fileIo.accessSync(filePath)) {
        fileIo.unlinkSync(filePath);
      }
    } catch {
      // Ignore
    }
    const nextSelected: Record<string, string> = {};
    const selectedKeys = Object.keys(this.selectedNodes);
    for (let i = 0; i < selectedKeys.length; i++) {
      const k = selectedKeys[i];
      if (k !== id) {
        nextSelected[k] = this.selectedNodes[k];
      }
    }
    this.selectedNodes = nextSelected;
    this.saveSelectedNodes();
    if (this.settings.activeProfileId === id) {
      this.settings.activeProfileId = this.profiles.length > 0 ? this.profiles[0].id : '';
      this.saveSettings();
    }
    this.saveProfiles();
  }

  private async fetchSubscription(url: string): Promise<FetchedSubscription> {
    const client = http.createHttp();
    try {
      const resp = await client.request(url.trim(), {
        method: http.RequestMethod.GET,
        connectTimeout: 15000,
        readTimeout: 20000,
        header: {
          'User-Agent': 'clash-verge/v2.0.0'
        },
        expectDataType: http.HttpDataType.STRING
      });
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        throw new Error(`HTTP ${resp.responseCode}`);
      }
      const body = typeof resp.result === 'string' ? resp.result : '';
      const headers = resp.header as Record<string, string>;
      const userInfo = this.getHeaderCaseInsensitive(headers, 'subscription-userinfo');
      const disp = this.getHeaderCaseInsensitive(headers, 'content-disposition');
      const parsedUsage = this.parseUserInfo(userInfo);
      const filename = this.parseFilename(disp);
      return {
        body: body,
        filename: filename,
        upload: parsedUsage.upload,
        download: parsedUsage.download,
        total: parsedUsage.total,
        expire: parsedUsage.expire
      };
    } finally {
      client.destroy();
    }
  }

  private getHeaderCaseInsensitive(headers: Record<string, string> | undefined, key: string): string {
    if (!headers) {
      return '';
    }
    const keys = Object.keys(headers);
    const lowerTarget = key.toLowerCase();
    for (let i = 0; i < keys.length; i++) {
      if (keys[i].toLowerCase() === lowerTarget) {
        return headers[keys[i]] ?? '';
      }
    }
    return '';
  }

  private parseUserInfo(raw: string): UsageInfo {
    const result: UsageInfo = { upload: 0, download: 0, total: 0, expire: 0 };
    if (!raw) {
      return result;
    }
    const parts = raw.split(';');
    for (let i = 0; i < parts.length; i++) {
      const kv = parts[i].trim().split('=');
      if (kv.length !== 2) {
        continue;
      }
      const k = kv[0].trim().toLowerCase();
      const v = Number(kv[1].trim());
      if (!Number.isFinite(v)) {
        continue;
      }
      if (k === 'upload') {
        result.upload = v;
      } else if (k === 'download') {
        result.download = v;
      } else if (k === 'total') {
        result.total = v;
      } else if (k === 'expire') {
        result.expire = v;
      }
    }
    return result;
  }

  private parseFilename(disp: string): string {
    if (!disp) {
      return '';
    }
    const match = /filename\*?=(?:UTF-8'')?"?([^";]+)"?/i.exec(disp);
    if (match && match[1]) {
      try {
        return decodeURIComponent(match[1].trim());
      } catch {
        return match[1].trim();
      }
    }
    return '';
  }

  private saveProfiles(): void {
    if (this.pref) {
      this.pref.putSync(KEY_PROFILES, JSON.stringify(this.profiles));
      this.pref.flush();
    }
  }

  private saveSettings(): void {
    if (this.pref) {
      this.pref.putSync(KEY_SETTINGS, JSON.stringify(this.settings));
      this.pref.flush();
    }
  }

  private saveSelectedNodes(): void {
    if (this.pref) {
      this.pref.putSync(KEY_SELECTED_NODES, JSON.stringify(this.selectedNodes));
      this.pref.flush();
    }
  }
}

interface UsageInfo {
  upload: number;
  download: number;
  total: number;
  expire: number;
}

interface FetchedSubscription {
  body: string;
  filename: string;
  upload: number;
  download: number;
  total: number;
  expire: number;
}
