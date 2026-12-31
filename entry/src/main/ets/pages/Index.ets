import { promptAction } from '@kit.ArkUI';
import {
  AppSettings,
  AppSplitConfig,
  ConnectionItem,
  ConnectionsSnapshot,
  DelayResult,
  LogEntry,
  ProfileItem,
  ProxyModeValue,
  ProxyNodeInfo,
  RuleProviderItem,
  RulesConfig,
  ThemePreference,
  TrafficSnapshot
} from '../model/Models';
import { ProfileStore } from '../service/ProfileStore';
import { DiagLogger } from '../service/DiagLogger';
import { modeToLabel, WidgetBridge, WidgetState } from '../service/WidgetBridge';
import { VpnController } from '../vpn/VpnController';
import { getPaperPalette, PaperPalette } from '../theme/PaperTheme';
import EntryAbility, {
  STORAGE_BOTTOM_AVOID_VP,
  STORAGE_SYSTEM_DARK,
  STORAGE_TOP_AVOID_VP,
  STORAGE_WIDGET_ACTION,
  STORAGE_WIDGET_ACTION_SEQ
} from '../entryability/EntryAbility';
import { HomeTab } from '../components/HomeTab';
import { NodesTab } from '../components/NodesTab';
import { ConnectionsTab } from '../components/ConnectionsTab';
import { SettingsTab } from '../components/SettingsTab';
import { RulesTab } from '../components/RulesTab';
import { AppSplitTab } from '../components/AppSplitTab';

interface TabItemDef {
  index: number;
  label: string;
  symbol: Resource;
}

@Entry
@Component
struct Index {
  @StorageLink(STORAGE_SYSTEM_DARK) @Watch('onThemeSourceChange') systemDark: boolean = false;
  @StorageLink(STORAGE_TOP_AVOID_VP) topAvoidVp: number = 0;
  @StorageLink(STORAGE_BOTTOM_AVOID_VP) bottomAvoidVp: number = 0;
  @StorageLink(STORAGE_WIDGET_ACTION_SEQ) @Watch('onWidgetActionTriggered') widgetActionSeq: number = 0;

  @State currentTab: number = 0;
  @State subPage: string = ''; // '' | 'monitor' | 'rules'
  @State isConnected: boolean = false;
  @State isConnecting: boolean = false;
  @State isTestingAll: boolean = false;
  @State uptimeSec: number = 0;
  @State currentMode: string = ProxyModeValue.RULE;

  @State settings: AppSettings = ProfileStore.getInstance().getSettings();
  @State profiles: ProfileItem[] = ProfileStore.getInstance().getProfiles();
  @State rulesConfig: RulesConfig = ProfileStore.getInstance().getRulesConfig();
  @State appSplitConfig: AppSplitConfig = ProfileStore.getInstance().getAppSplitConfig();
  @State activeGroup: string = 'PROXY';
  @State currentProxy: string = '';
  @State nodes: ProxyNodeInfo[] = [];
  @State traffic: TrafficSnapshot = { up: 0, down: 0, upTotal: 0, downTotal: 0, memory: 0 };
  @State speedHistory: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  @State connections: ConnectionItem[] = [];
  @State logs: LogEntry[] = [];

  private pollTimer: number = -1;
  private startTimestamp: number = 0;
  private pollInFlight: boolean = false;
  private tickCount: number = 0;
  private consecutivePollErrors: number = 0;

  private readonly tabs: TabItemDef[] = [
    { index: 0, label: '主控', symbol: $r('sys.symbol.house') },
    { index: 1, label: '节点', symbol: $r('sys.symbol.list_bullet') },
    { index: 2, label: '设置', symbol: $r('sys.symbol.gearshape') }
  ];

  aboutToAppear(): void {
    this.reloadLocalState();
    this.loadOfflineNodes();
    EntryAbility.syncSystemBar(this.getPalette().isDark);
    this.syncWidget();
    VpnController.getInstance().setOnDisconnect(() => {
      this.handleExternalDisconnect('ipc_socket_close');
    });
    setTimeout(() => {
      this.consumeWidgetAction();
    }, 50);
  }

  aboutToDisappear(): void {
    this.stopPolling();
  }

  onPageShow(): void {
    EntryAbility.syncSystemBar(this.getPalette().isDark);
    if (this.isConnected) {
      VpnController.getInstance().checkAlive().then((alive: boolean) => {
        if (!alive) {
          this.handleExternalDisconnect('onPageShow_checkAlive_false');
        } else {
          this.pollTick();
        }
      });
    }
  }

  private handleExternalDisconnect(reason: string = 'unknown'): void {
    if (!this.isConnected) {
      return;
    }
    DiagLogger.warn(ProfileStore.getInstance().getFilesDir(), 'UI', `external disconnect: ${reason}`);
    this.stopPolling();
    this.isConnected = false;
    this.isTestingAll = false;
    this.uptimeSec = 0;
    this.connections = [];
    this.logs = [];
    this.traffic = { up: 0, down: 0, upTotal: 0, downTotal: 0, memory: 0 };
    this.loadOfflineNodes();
    this.syncWidget();
    promptAction.showToast({ message: 'VPN 连接已断开' });
  }

  private onWidgetActionTriggered(): void {
    this.consumeWidgetAction();
  }

  private consumeWidgetAction(): void {
    const action = AppStorage.get<string>(STORAGE_WIDGET_ACTION) ?? '';
    if (!action) {
      return;
    }
    AppStorage.setOrCreate(STORAGE_WIDGET_ACTION, '');
    if (action === 'openNodes') {
      this.subPage = '';
      this.currentTab = 1;
    } else if (action === 'toggleVpn') {
      this.subPage = '';
      this.currentTab = 0;
      this.toggleVpn();
    }
  }

  private syncWidget(): void {
    const active = ProfileStore.getInstance().getActiveProfile();
    const nodeName = this.currentProxy || (this.nodes.length > 0 ? this.nodes[0].name : '未选择节点');
    const state: WidgetState = {
      isConnected: this.isConnected,
      mode: this.currentMode,
      modeLabel: modeToLabel(this.currentMode),
      profileName: active ? active.name : 'Mihu',
      nodeName: nodeName,
      isDark: this.getPalette().isDark
    };
    WidgetBridge.syncAndPushAll(ProfileStore.getInstance().getFilesDir(), state);
  }

  onBackPress(): boolean {
    if (this.subPage !== '') {
      this.subPage = '';
      return true;
    }
    return false;
  }

  private openActivityMonitor(): void {
    this.subPage = 'monitor';
    if (this.isConnected) {
      this.pollTick();
    }
  }

  private openRulesPage(): void {
    this.rulesConfig = ProfileStore.getInstance().getRulesConfig();
    this.subPage = 'rules';
  }

  private openAppSplitPage(): void {
    this.appSplitConfig = ProfileStore.getInstance().getAppSplitConfig();
    this.subPage = 'appsplit';
  }

  private onThemeSourceChange(): void {
    EntryAbility.syncSystemBar(this.getPalette().isDark);
    this.syncWidget();
  }

  private getPalette(): PaperPalette {
    let dark = this.systemDark;
    if (this.settings.theme === ThemePreference.DARK) {
      dark = true;
    } else if (this.settings.theme === ThemePreference.LIGHT) {
      dark = false;
    }
    return getPaperPalette(dark);
  }

  private reloadLocalState(): void {
    this.settings = ProfileStore.getInstance().getSettings();
    this.profiles = ProfileStore.getInstance().getProfiles();
    this.rulesConfig = ProfileStore.getInstance().getRulesConfig();
    this.appSplitConfig = ProfileStore.getInstance().getAppSplitConfig();
  }

  private loadOfflineNodes(): void {
    const active = ProfileStore.getInstance().getActiveProfile();
    if (!active) {
      this.activeGroup = 'PROXY';
      this.currentProxy = '';
      this.nodes = [];
      return;
    }
    const resp = ProfileStore.getInstance().parseProfileProxies(active.id);
    this.activeGroup = resp.activeGroup || 'PROXY';
    this.currentProxy = resp.currentProxy || '';
    this.nodes = resp.nodes ?? [];
    this.syncWidget();
  }

  private async toggleVpn(): Promise<void> {
    if (this.isConnecting) {
      return;
    }
    const vpn = VpnController.getInstance();
    if (this.isConnected) {
      this.isConnecting = true;
      try {
        await vpn.stopVpn();
      } catch {
        // Ignore stop errors
      }
      this.stopPolling();
      this.isConnected = false;
      this.isTestingAll = false;
      this.uptimeSec = 0;
      this.connections = [];
      this.traffic = { up: 0, down: 0, upTotal: 0, downTotal: 0, memory: 0 };
      this.loadOfflineNodes();
      this.isConnecting = false;
      return;
    }

    const active = ProfileStore.getInstance().getActiveProfile();
    if (!active) {
      promptAction.showToast({ message: '请先添加或选择一个配置文件' });
      this.currentTab = 1;
      return;
    }
    const yamlText = ProfileStore.getInstance().readProfileYaml(active.id);
    if (!yamlText) {
      promptAction.showToast({ message: '配置文件内容为空' });
      return;
    }

    this.isConnecting = true;
    try {
      const yamlPath = ProfileStore.getInstance().getProfileYamlPath(active.id);
      await vpn.startVpn(yamlPath, this.settings.mtu, this.settings.ipv6);
      this.isConnected = true;
      this.startTimestamp = Date.now();
      this.uptimeSec = 0;
      try {
        await vpn.setMode(this.currentMode);
      } catch {
        // Ignore
      }
      const savedNode = ProfileStore.getInstance().getSelectedNode(active.id);
      if (savedNode) {
        try {
          await vpn.selectProxy(this.activeGroup, savedNode);
        } catch {
          // Ignore if node no longer exists
        }
      }
      await this.refreshRuntimeData();
      this.startPolling();
      this.syncWidget();
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `启动失败: ${err.message}` });
      this.isConnected = false;
    } finally {
      this.isConnecting = false;
    }
  }

  private startPolling(): void {
    this.stopPolling();
    this.tickCount = 0;
    this.pollTimer = setInterval(() => {
      this.pollTick();
    }, 500);
  }

  private stopPolling(): void {
    if (this.pollTimer !== -1) {
      clearInterval(this.pollTimer);
      this.pollTimer = -1;
    }
    this.pollInFlight = false;
  }

  private async pollTick(): Promise<void> {
    if (!this.isConnected || this.pollInFlight) {
      return;
    }
    this.pollInFlight = true;
    this.tickCount++;
    this.uptimeSec = Math.floor((Date.now() - this.startTimestamp) / 1000);
    const vpn = VpnController.getInstance();
    try {
      if (this.subPage === 'monitor') {
        const pTraffic = vpn.getTraffic();
        const pConns = vpn.getConnections();
        const pLogs = vpn.getLogs(150);
        const t = await pTraffic;
        const snap: ConnectionsSnapshot = await pConns;
        const logs = await pLogs;
        this.traffic = t;
        this.connections = snap.connections ?? [];
        this.logs = logs;
        if (this.tickCount % 2 === 0) {
          const nextHist = this.speedHistory.slice(1);
          nextHist.push(t.up + t.down);
          this.speedHistory = nextHist;
        }
      } else if (this.tickCount % 2 === 0) {
        const t = await vpn.getTraffic();
        this.traffic = t;
        const nextHist = this.speedHistory.slice(1);
        nextHist.push(t.up + t.down);
        this.speedHistory = nextHist;
      }
      this.consecutivePollErrors = 0;
    } catch {
      this.consecutivePollErrors++;
      if (!vpn.isConnected() || this.consecutivePollErrors >= 2) {
        this.handleExternalDisconnect(!vpn.isConnected() ? 'poll_not_connected' : 'poll_error_x2');
      }
    } finally {
      this.pollInFlight = false;
    }
  }

  private async refreshRuntimeData(): Promise<void> {
    if (!this.isConnected) {
      return;
    }
    const vpn = VpnController.getInstance();
    try {
      const resp = await vpn.getProxies();
      this.currentMode = resp.mode || ProxyModeValue.RULE;
      this.activeGroup = resp.activeGroup || 'PROXY';
      this.currentProxy = resp.currentProxy || '';
      this.nodes = resp.nodes ?? [];
      const snap = await vpn.getConnections();
      this.connections = snap.connections ?? [];
      this.logs = await vpn.getLogs(120);
      this.syncWidget();
    } catch {
      // Ignore
    }
  }

  private async handleModeChange(mode: string): Promise<void> {
    this.currentMode = mode;
    this.syncWidget();
    if (!this.isConnected) {
      return;
    }
    try {
      const res = await VpnController.getInstance().setMode(mode);
      if (!res.ok) {
        promptAction.showToast({ message: res.error ?? '切换模式失败' });
      }
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: err.message });
    }
  }

  private async handleSelectProxy(groupName: string, proxyName: string): Promise<void> {
    const active = ProfileStore.getInstance().getActiveProfile();
    if (active) {
      ProfileStore.getInstance().setSelectedNode(active.id, proxyName);
    }
    if (!this.isConnected) {
      this.currentProxy = proxyName;
      this.syncWidget();
      promptAction.showToast({ message: `已预选节点: ${proxyName}` });
      return;
    }
    try {
      const res = await VpnController.getInstance().selectProxy(groupName, proxyName);
      if (!res.ok) {
        promptAction.showToast({ message: res.error ?? '切换节点失败' });
        return;
      }
      await this.refreshRuntimeData();
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: err.message });
    }
  }

  private setNodeDelay(proxyName: string, delay: number): void {
    const next: ProxyNodeInfo[] = [];
    for (let i = 0; i < this.nodes.length; i++) {
      const n = this.nodes[i];
      if (n.name === proxyName) {
        const updated: ProxyNodeInfo = { name: n.name, type: n.type, delay: delay };
        next.push(updated);
      } else {
        next.push(n);
      }
    }
    this.nodes = next;
  }

  private async handleTestDelay(proxyName: string): Promise<void> {
    if (!proxyName) {
      return;
    }
    this.setNodeDelay(proxyName, -2);
    try {
      let res: DelayResult;
      if (this.isConnected) {
        res = await VpnController.getInstance().testDelay(proxyName, this.settings.testUrl, 5000);
      } else {
        const active = ProfileStore.getInstance().getActiveProfile();
        if (!active) {
          this.setNodeDelay(proxyName, 0);
          return;
        }
        res = await ProfileStore.getInstance().testOfflineDelay(active.id, proxyName, this.settings.testUrl, 5000);
      }
      const measured = res.ok ? (res.delay > 0 ? res.delay : 1) : -1;
      this.setNodeDelay(proxyName, measured);
      if (!res.ok) {
        promptAction.showToast({ message: `${proxyName}: 超时 (${res.error ?? 'failed'})` });
      } else {
        promptAction.showToast({ message: `${proxyName}: ${measured} ms` });
      }
    } catch (e) {
      const err = e as Error;
      this.setNodeDelay(proxyName, -1);
      promptAction.showToast({ message: err.message });
    }
  }

  private async hotReloadActiveProfile(customToast?: string): Promise<void> {
    if (!this.isConnected) {
      this.loadOfflineNodes();
      return;
    }
    const active = ProfileStore.getInstance().getActiveProfile();
    if (!active) {
      return;
    }
    const yamlText = ProfileStore.getInstance().readProfileYaml(active.id);
    if (!yamlText) {
      return;
    }
    try {
      const res = await VpnController.getInstance().reloadConfig(yamlText);
      if (!res.ok) {
        promptAction.showToast({ message: `重载配置失败: ${res.error ?? ''}` });
        return;
      }
      const savedNode = ProfileStore.getInstance().getSelectedNode(active.id);
      if (savedNode) {
        try {
          await VpnController.getInstance().selectProxy('', savedNode);
        } catch {
          // Ignore
        }
      }
      await this.refreshRuntimeData();
      promptAction.showToast({ message: customToast ?? `已切换至「${active.name}」，节点已更新` });
    } catch (e) {
      const err = e as Error;
      promptAction.showToast({ message: `重载失败: ${err.message}` });
    }
  }

  private async handleSaveRules(next: RulesConfig): Promise<void> {
    ProfileStore.getInstance().saveRulesConfig(next);
    this.rulesConfig = ProfileStore.getInstance().getRulesConfig();
    if (this.isConnected) {
      await this.hotReloadActiveProfile('分流规则已更新并热重载生效');
    } else {
      promptAction.showToast({ message: '分流规则已保存，连接后生效' });
    }
  }

  private async handleQuickAddRule(target: string, isIp: boolean, policy: string): Promise<void> {
    const ruleType = isIp ? 'IP-CIDR' : 'DOMAIN';
    this.rulesConfig = ProfileStore.getInstance().addQuickCustomRule(ruleType, target, policy);
    if (this.isConnected) {
      await this.hotReloadActiveProfile(`已添加规则: ${target} → ${policy}`);
    } else {
      promptAction.showToast({ message: `已添加规则: ${target} → ${policy}` });
    }
  }

  private getEnabledProviderCount(): number {
    let count = 0;
    for (let i = 0; i < this.rulesConfig.ruleProviders.length; i++) {
      const rp: RuleProviderItem = this.rulesConfig.ruleProviders[i];
      if (rp.enabled) {
        count++;
      }
    }
    return count;
  }

  private handleSaveAppSplit(next: AppSplitConfig): void {
    ProfileStore.getInstance().saveAppSplitConfig(next);
    this.appSplitConfig = ProfileStore.getInstance().getAppSplitConfig();
    if (this.isConnected) {
      promptAction.showToast({ message: '应用分流已保存，重新连接 VPN 后生效' });
    } else {
      promptAction.showToast({ message: '应用分流已保存' });
    }
  }

  private getAppSplitSummary(): string {
    if (this.appSplitConfig.mode === 'bypass') {
      return `绕过 ${this.appSplitConfig.apps.length} 个应用`;
    }
    if (this.appSplitConfig.mode === 'only') {
      return `仅代理 ${this.appSplitConfig.apps.length} 个应用`;
    }
    return '全部代理';
  }

  private async handleTestAll(): Promise<void> {
    if (this.isTestingAll || this.nodes.length === 0) {
      return;
    }
    const useVpn = this.isConnected;
    let offlineYaml = '';
    if (!useVpn) {
      const active = ProfileStore.getInstance().getActiveProfile();
      offlineYaml = active ? ProfileStore.getInstance().readProfileYaml(active.id) : '';
      if (!offlineYaml) {
        promptAction.showToast({ message: '当前配置文件内容为空' });
        return;
      }
    }

    this.isTestingAll = true;
    const vpn = VpnController.getInstance();
    const store = ProfileStore.getInstance();
    const targets: string[] = [];
    const pendingNodes: ProxyNodeInfo[] = [];
    for (let i = 0; i < this.nodes.length; i++) {
      const n = this.nodes[i];
      targets.push(n.name);
      const item: ProxyNodeInfo = { name: n.name, type: n.type, delay: -2 };
      pendingNodes.push(item);
    }
    this.nodes = pendingNodes;

    try {
      const concurrency = 4;
      let cursor = 0;
      const runWorker = async (): Promise<void> => {
        while (cursor < targets.length) {
          const idx = cursor++;
          const name = targets[idx];
          try {
            const res = (useVpn && this.isConnected)
              ? await vpn.testDelay(name, this.settings.testUrl, 4000)
              : await store.testOfflineDelayWithYaml(offlineYaml, name, this.settings.testUrl, 4000);
            const measured = res.ok ? (res.delay > 0 ? res.delay : 1) : -1;
            this.setNodeDelay(name, measured);
          } catch {
            this.setNodeDelay(name, -1);
          }
        }
      };

      const workers: Promise<void>[] = [];
      const workerCount = Math.min(concurrency, targets.length);
      for (let i = 0; i < workerCount; i++) {
        workers.push(runWorker());
      }
      await Promise.all(workers);
    } finally {
      this.isTestingAll = false;
      if (this.isConnected) {
        await this.refreshRuntimeData();
      } else {
        this.loadOfflineNodes();
      }
      promptAction.showToast({ message: '全部节点测速完成' });
    }
  }

  build() {
    Column() {
      if (this.subPage === 'monitor') {
        ConnectionsTab({
          pal: this.getPalette(),
          isConnected: this.isConnected,
          connections: this.connections,
          logs: this.logs,
          traffic: this.traffic,
          bottomAvoidVp: this.bottomAvoidVp,
          filesDir: ProfileStore.getInstance().getFilesDir(),
          onCloseConnection: async (id: string) => {
            await VpnController.getInstance().closeConnection(id);
            await this.pollTick();
          },
          onCloseAll: async () => {
            await VpnController.getInstance().closeAllConnections();
            await this.pollTick();
          },
          onRefresh: () => { this.pollTick(); },
          onBack: () => { this.subPage = ''; },
          onQuickAddRule: (target: string, isIp: boolean, policy: string) => {
            this.handleQuickAddRule(target, isIp, policy);
          }
        })
          .layoutWeight(1)
          .width('100%')
          .padding({ top: this.topAvoidVp })
      } else if (this.subPage === 'rules') {
        RulesTab({
          pal: this.getPalette(),
          rulesConfig: this.rulesConfig,
          bottomAvoidVp: this.bottomAvoidVp,
          onSaveRules: (next: RulesConfig) => { this.handleSaveRules(next); },
          onBack: () => { this.subPage = ''; }
        })
          .layoutWeight(1)
          .width('100%')
          .padding({ top: this.topAvoidVp })
      } else if (this.subPage === 'appsplit') {
        AppSplitTab({
          pal: this.getPalette(),
          appSplitConfig: this.appSplitConfig,
          bottomAvoidVp: this.bottomAvoidVp,
          onSaveAppSplit: (next: AppSplitConfig) => { this.handleSaveAppSplit(next); },
          onBack: () => { this.subPage = ''; }
        })
          .layoutWeight(1)
          .width('100%')
          .padding({ top: this.topAvoidVp })
      } else {
        Stack() {
          if (this.currentTab === 0) {
            HomeTab({
              pal: this.getPalette(),
              isConnected: this.isConnected,
              isConnecting: this.isConnecting,
              uptimeSec: this.uptimeSec,
              currentMode: this.currentMode,
              traffic: this.traffic,
              speedHistory: this.speedHistory,
              currentProxy: this.currentProxy,
              nodes: this.nodes,
              activeProfile: ProfileStore.getInstance().getActiveProfile(),
              onToggleVpn: () => { this.toggleVpn(); },
              onSelectMode: (mode: string) => { this.handleModeChange(mode); },
              onTestCurrentProxy: () => { this.handleTestDelay(this.currentProxy); },
              onOpenNodes: () => { this.currentTab = 1; },
              onOpenProfiles: () => { this.currentTab = 1; },
              onOpenMonitor: () => { this.openActivityMonitor(); }
            })
          } else if (this.currentTab === 1) {
            NodesTab({
              pal: this.getPalette(),
              isConnected: this.isConnected,
              profiles: this.profiles,
              activeProfileId: this.settings.activeProfileId,
              activeGroup: this.activeGroup,
              currentProxy: this.currentProxy,
              nodes: this.nodes,
              isTestingAll: this.isTestingAll,
              onMetaChanged: () => {
                this.reloadLocalState();
                this.syncWidget();
              },
              onReloadProfiles: () => {
                this.reloadLocalState();
                if (this.isConnected) {
                  this.hotReloadActiveProfile();
                } else {
                  this.loadOfflineNodes();
                }
              },
              onActivateProfile: (id: string) => {
                ProfileStore.getInstance().setActiveProfile(id);
                this.reloadLocalState();
                if (this.isConnected) {
                  this.hotReloadActiveProfile();
                } else {
                  this.loadOfflineNodes();
                  const active = ProfileStore.getInstance().getActiveProfile();
                  if (active) {
                    promptAction.showToast({ message: `已切换至「${active.name}」（${this.nodes.length} 个节点）` });
                  }
                }
              },
              onSelectProxy: (g: string, p: string) => { this.handleSelectProxy(g, p); },
              onTestDelay: (p: string) => { this.handleTestDelay(p); },
              onTestAll: () => { this.handleTestAll(); },
              onRefreshNodes: () => {
                if (this.isConnected) {
                  this.refreshRuntimeData();
                } else {
                  this.loadOfflineNodes();
                }
              }
            })
          } else {
            SettingsTab({
              pal: this.getPalette(),
              settings: this.settings,
              isConnected: this.isConnected,
              activeConnCount: this.connections.length,
              customRuleCount: this.rulesConfig.customRules.length,
              enabledProviderCount: this.getEnabledProviderCount(),
              appSplitSummary: this.getAppSplitSummary(),
              onUpdateSettings: (next: AppSettings) => {
                const dnsChanged = this.settings.dnsMode !== next.dnsMode;
                ProfileStore.getInstance().updateSettings(next);
                this.reloadLocalState();
                EntryAbility.syncSystemBar(this.getPalette().isDark);
                this.syncWidget();
                if (dnsChanged) {
                  if (this.isConnected) {
                    this.hotReloadActiveProfile(
                      next.dnsMode === 'fake-ip' ? 'DNS 已切换为 Fake-IP 模式' : 'DNS 已切换为真实 IP 模式'
                    );
                  } else {
                    promptAction.showToast({ message: 'DNS 模式已保存，连接后生效' });
                  }
                }
              },
              onOpenMonitor: () => { this.openActivityMonitor(); },
              onOpenRules: () => { this.openRulesPage(); },
              onOpenAppSplit: () => { this.openAppSplitPage(); }
            })
          }
        }
        .layoutWeight(1)
        .width('100%')
        .padding({ top: this.topAvoidVp })

        // Paper hairline bottom navigation
        Row() {
          ForEach(this.tabs, (item: TabItemDef) => {
            Column({ space: 4 }) {
              SymbolGlyph(item.symbol)
                .fontSize(20)
                .fontColor([this.currentTab === item.index ? this.getPalette().ink : this.getPalette().mute])
              Text(item.label)
                .fontSize(11)
                .fontWeight(this.currentTab === item.index ? FontWeight.Medium : FontWeight.Normal)
                .fontColor(this.currentTab === item.index ? this.getPalette().ink : this.getPalette().mute)
            }
            .layoutWeight(1)
            .height(58)
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              this.currentTab = item.index;
              if (item.index === 1) {
                if (this.isConnected) {
                  this.refreshRuntimeData();
                } else {
                  this.loadOfflineNodes();
                }
              } else if (item.index === 2 && this.isConnected) {
                VpnController.getInstance().getConnections().then((snap: ConnectionsSnapshot) => {
                  this.connections = snap.connections ?? [];
                }).catch(() => {});
              }
            })
          }, (item: TabItemDef) => `${item.index}_${this.currentTab === item.index ? 1 : 0}`)
        }
        .width('100%')
        .padding({ bottom: this.bottomAvoidVp })
        .backgroundColor(this.getPalette().card)
        .border({ width: { top: 1 }, color: this.getPalette().hair })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(this.getPalette().paper)
  }
}
