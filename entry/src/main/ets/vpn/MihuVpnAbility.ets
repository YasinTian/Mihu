import { Want } from '@kit.AbilityKit';
import { socket, vpnExtension, VpnExtensionAbility } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { util } from '@kit.ArkTS';
import { hilog } from '@kit.PerformanceAnalysisKit';
import libMihuNapi from 'libmihu_napi.so';
import { AppSplitConfig, CoreStatusResult, IpcRequest, IpcResponse } from '../model/Models';

const LOG_DOMAIN = 0xFF00;
const LOG_TAG = 'MihuVpnAbility';

interface VpnLaunchPayload {
  yamlPath: string;
  mtu: number;
  ipv6: boolean;
}

class VpnAddress {
  address: string;
  family: number;

  constructor(address: string, family: number) {
    this.address = address;
    this.family = family;
  }
}

class VpnAddressWithPrefix {
  address: VpnAddress;
  prefixLength: number;

  constructor(address: VpnAddress, prefixLength: number) {
    this.address = address;
    this.prefixLength = prefixLength;
  }
}

class VpnRouteInfo {
  interface: string;
  destination: VpnAddressWithPrefix;
  gateway: VpnAddress;
  hasGateway: boolean;
  isDefaultRoute: boolean;

  constructor(destAddress: string, family: number, prefixLength: number, gatewayAddress: string) {
    this.interface = '';
    this.destination = new VpnAddressWithPrefix(new VpnAddress(destAddress, family), prefixLength);
    this.gateway = new VpnAddress(gatewayAddress, family);
    this.hasGateway = false;
    this.isDefaultRoute = true;
  }
}

class VpnConfigImpl {
  addresses: VpnAddressWithPrefix[];
  routes: VpnRouteInfo[];
  dnsAddresses: string[];
  mtu: number;
  isIPv4Accepted: boolean;
  isIPv6Accepted: boolean;
  isInternal: boolean;
  isBlocking: boolean;
  trustedApplications: string[];
  blockedApplications: string[];

  constructor(mtu: number, ipv6: boolean, selfBundle: string, appSplit: AppSplitConfig) {
    this.addresses = [new VpnAddressWithPrefix(new VpnAddress('172.19.0.1', 1), 30)];
    this.routes = [new VpnRouteInfo('0.0.0.0', 1, 0, '0.0.0.0')];
    if (ipv6) {
      this.routes.push(new VpnRouteInfo('::', 2, 0, '::'));
    }
    this.dnsAddresses = ['172.19.0.2'];
    this.mtu = mtu;
    this.isIPv4Accepted = true;
    this.isIPv6Accepted = ipv6;
    this.isInternal = false;
    this.isBlocking = false;

    const maxApps = 256;
    if (appSplit.mode === 'only') {
      const trusted: string[] = [];
      const seen = new Set<string>();
      for (let i = 0; i < appSplit.apps.length && trusted.length < maxApps; i++) {
        const pkg = appSplit.apps[i].trim();
        if (pkg && pkg !== selfBundle && !seen.has(pkg)) {
          seen.add(pkg);
          trusted.push(pkg);
        }
      }
      if (trusted.length > 0) {
        this.trustedApplications = trusted;
        this.blockedApplications = [];
      } else {
        this.trustedApplications = [];
        this.blockedApplications = [selfBundle];
      }
    } else if (appSplit.mode === 'bypass') {
      const blocked: string[] = [selfBundle];
      const seen = new Set<string>([selfBundle]);
      for (let i = 0; i < appSplit.apps.length && blocked.length < maxApps; i++) {
        const pkg = appSplit.apps[i].trim();
        if (pkg && !seen.has(pkg)) {
          seen.add(pkg);
          blocked.push(pkg);
        }
      }
      this.trustedApplications = [];
      this.blockedApplications = blocked;
    } else {
      this.trustedApplications = [];
      this.blockedApplications = [selfBundle];
    }
  }
}

export default class MihuVpnAbility extends VpnExtensionAbility {
  private vpnConnection: vpnExtension.VpnConnection | undefined;
  private server: socket.LocalSocketServer | undefined;
  private clients: Map<number, socket.LocalSocketConnection> = new Map();
  private decoder: util.TextDecoder = new util.TextDecoder('utf-8');
  private encoder: util.TextEncoder = new util.TextEncoder();
  private rxBuffers: Map<number, string> = new Map();
  private sockPath: string = '';
  private errFilePath: string = '';
  private isStartingOrRunning: boolean = false;

  onCreate(want: Want): void {
    this.startFromWant(want);
  }

  onRequest(want: Want, startId: number): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'MihuVpnAbility onRequest startId=%{public}d', startId);
    if (startId === 1 && this.isStartingOrRunning) {
      return;
    }
    this.startFromWant(want);
  }

  private async startFromWant(want: Want): Promise<void> {
    if (this.isStartingOrRunning) {
      await this.shutdown();
    }
    this.isStartingOrRunning = true;
    try {
      this.sockPath = `${this.context.filesDir}/mihu_ipc.sock`;
      this.errFilePath = `${this.context.filesDir}/vpn_last_error.txt`;
      this.clearLastError();
      this.cleanupSocketFile();

      const launch = this.readLaunchPayload();
      const yamlPath = (want.parameters?.['yamlPath'] as string) || (launch?.yamlPath ?? '');
      let yamlText = yamlPath ? this.readYamlFromPath(yamlPath) : '';
      if (!yamlText) {
        yamlText = (want.parameters?.['yamlText'] as string) ?? '';
      }
      if (!yamlText) {
        throw new Error(`配置文件为空或无法读取 (${yamlPath})`);
      }
      const mtu = (want.parameters?.['mtu'] as number) ?? (launch?.mtu ?? 1400);
      const ipv6 = (want.parameters?.['ipv6'] as boolean) ?? (launch?.ipv6 ?? false);

      const homeDir = `${this.context.filesDir}/mihomo`;
      const initRaw = libMihuNapi.initCore(homeDir);
      const initRes = JSON.parse(initRaw) as CoreStatusResult;
      if (!initRes.ok) {
        throw new Error(initRes.error ?? 'initCore failed');
      }

      const selfBundle = this.context.applicationInfo.name || 'com.mihu.harmony';
      const appSplit = this.readAppSplitConfig();
      this.vpnConnection = vpnExtension.createVpnConnection(this.context);
      const vpnCfg = new VpnConfigImpl(mtu, ipv6, selfBundle, appSplit);
      hilog.info(
        LOG_DOMAIN,
        LOG_TAG,
        'AppSplit mode=%{public}s trusted=%{public}d blocked=%{public}d',
        appSplit.mode,
        vpnCfg.trustedApplications.length,
        vpnCfg.blockedApplications.length
      );
      const tunFd = await this.vpnConnection.create(vpnCfg);
      hilog.info(LOG_DOMAIN, LOG_TAG, 'Created TUN fd=%{public}d mtu=%{public}d', tunFd, mtu);

      const startRaw = await libMihuNapi.startCore(
        yamlText,
        tunFd,
        mtu,
        '172.19.0.1/30',
        '172.19.0.2',
        (reqId: number, fd: number) => {
          this.handleProtectFd(reqId, fd);
        }
      );
      const startRes = JSON.parse(startRaw) as CoreStatusResult;
      if (!startRes.ok) {
        throw new Error(startRes.error ?? 'startCore failed');
      }

      await this.startIpcServer();
      hilog.info(LOG_DOMAIN, LOG_TAG, 'MihuVpnAbility started');
    } catch (e) {
      const err = e as Error;
      hilog.error(LOG_DOMAIN, LOG_TAG, 'startFromWant failed: %{public}s', err.message);
      this.writeLastError(err.message);
      await this.shutdown();
    }
  }

  private readAppSplitConfig(): AppSplitConfig {
    const fallback: AppSplitConfig = { mode: 'all', apps: [] };
    try {
      const cfgPath = `${this.context.filesDir}/app_split_config.json`;
      if (!fileIo.accessSync(cfgPath)) {
        return fallback;
      }
      const stat = fileIo.statSync(cfgPath);
      if (stat.size <= 0) {
        return fallback;
      }
      const file = fileIo.openSync(cfgPath, fileIo.OpenMode.READ_ONLY);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      const raw = this.decoder.decodeToString(new Uint8Array(buf));
      const parsed = JSON.parse(raw) as AppSplitConfig;
      return {
        mode: (parsed.mode === 'bypass' || parsed.mode === 'only') ? parsed.mode : 'all',
        apps: parsed.apps ?? []
      };
    } catch {
      return fallback;
    }
  }

  private readLaunchPayload(): VpnLaunchPayload | undefined {
    try {
      const launchPath = `${this.context.filesDir}/vpn_launch.json`;
      if (!fileIo.accessSync(launchPath)) {
        return undefined;
      }
      const stat = fileIo.statSync(launchPath);
      if (stat.size <= 0) {
        return undefined;
      }
      const file = fileIo.openSync(launchPath, fileIo.OpenMode.READ_ONLY);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      const raw = this.decoder.decodeToString(new Uint8Array(buf));
      return JSON.parse(raw) as VpnLaunchPayload;
    } catch (e) {
      const err = e as Error;
      hilog.warn(LOG_DOMAIN, LOG_TAG, 'readLaunchPayload failed: %{public}s', err.message);
      return undefined;
    }
  }

  private readYamlFromPath(filePath: string): string {
    try {
      const stat = fileIo.statSync(filePath);
      if (stat.size <= 0) {
        return '';
      }
      const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
      const buf = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buf);
      fileIo.closeSync(file);
      return this.decoder.decodeToString(new Uint8Array(buf));
    } catch (e) {
      const err = e as Error;
      hilog.error(LOG_DOMAIN, LOG_TAG, 'readYamlFromPath(%{public}s) failed: %{public}s', filePath, err.message);
      return '';
    }
  }

  private clearLastError(): void {
    if (!this.errFilePath) {
      return;
    }
    try {
      if (fileIo.accessSync(this.errFilePath)) {
        fileIo.unlinkSync(this.errFilePath);
      }
    } catch {
      // Ignore
    }
  }

  private writeLastError(msg: string): void {
    if (!this.errFilePath) {
      return;
    }
    try {
      const file = fileIo.openSync(
        this.errFilePath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      const bytes = this.encoder.encodeInto(msg || 'VPN 启动失败');
      fileIo.writeSync(file.fd, bytes.buffer);
      fileIo.closeSync(file);
    } catch {
      // Ignore
    }
  }

  private handleProtectFd(reqId: number, fd: number): void {
    this.protectWithRetry(fd, 3).then(() => {
      libMihuNapi.markProtected(reqId);
    }).catch((err: Error) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'protect fd=%{public}d failed after retries: %{public}s', fd, err.message);
      libMihuNapi.markProtected(reqId);
    });
  }

  private async protectWithRetry(fd: number, retries: number): Promise<void> {
    if (!this.vpnConnection) {
      return;
    }
    let lastErr: Error | undefined = undefined;
    for (let i = 0; i < retries; i++) {
      try {
        await this.vpnConnection.protect(fd);
        return;
      } catch (e) {
        lastErr = e as Error;
      }
    }
    if (lastErr) {
      throw lastErr;
    }
  }

  private async startIpcServer(): Promise<void> {
    this.server = socket.constructLocalSocketServerInstance();
    await this.server.listen({ address: this.sockPath });
    this.server.on('connect', (client: socket.LocalSocketConnection) => {
      this.clients.set(client.clientId, client);
      this.rxBuffers.set(client.clientId, '');
      client.on('message', (info: socket.LocalSocketMessageInfo) => {
        this.onClientChunk(client, info);
      });
      client.on('close', () => {
        client.off('message');
        client.off('close');
        this.clients.delete(client.clientId);
        this.rxBuffers.delete(client.clientId);
      });
    });
  }

  private onClientChunk(client: socket.LocalSocketConnection, info: socket.LocalSocketMessageInfo): void {
    const chunk = this.decoder.decodeToString(new Uint8Array(info.message));
    const prev = this.rxBuffers.get(client.clientId) ?? '';
    const combined = prev + chunk;
    const lines = combined.split('\n');
    const remainder = lines.pop() ?? '';
    this.rxBuffers.set(client.clientId, remainder);

    for (let i = 0; i < lines.length; i++) {
      const line = lines[i].trim();
      if (line.length === 0) {
        continue;
      }
      this.handleRpcLine(client, line);
    }
  }

  private async handleRpcLine(client: socket.LocalSocketConnection, line: string): Promise<void> {
    let reqId = 0;
    try {
      const req = JSON.parse(line) as IpcRequest;
      reqId = req.id;
      const data = await this.dispatchMethod(req.method, req.params ?? []);
      const resp: IpcResponse = { id: reqId, ok: true, data: data, error: '' };
      this.sendResponse(client, resp);
    } catch (e) {
      const err = e as Error;
      const resp: IpcResponse = { id: reqId, ok: false, data: '', error: err.message };
      this.sendResponse(client, resp);
    }
  }

  private async dispatchMethod(method: string, params: string[]): Promise<string> {
    switch (method) {
      case 'getProxies':
        return libMihuNapi.getProxies();
      case 'reloadConfig':
        return await libMihuNapi.reloadConfig(params[0] ?? '');
      case 'selectProxy':
        return libMihuNapi.selectProxy(params[0] ?? '', params[1] ?? '');
      case 'setMode':
        return libMihuNapi.setMode(params[0] ?? 'rule');
      case 'testDelay':
        return await libMihuNapi.testDelay(
          params[0] ?? '',
          params[1] ?? 'https://www.gstatic.com/generate_204',
          Number(params[2] ?? '5000')
        );
      case 'getTraffic':
        return libMihuNapi.getTraffic();
      case 'getConnections':
        return libMihuNapi.getConnections();
      case 'closeConnection':
        return libMihuNapi.closeConnection(params[0] ?? '');
      case 'closeAllConnections':
        return libMihuNapi.closeAllConnections();
      case 'getLogs':
        return libMihuNapi.getLogs(Number(params[0] ?? '100'));
      case 'getVersion':
        return libMihuNapi.getVersion();
      case 'forceGC':
        libMihuNapi.forceGC();
        return '{"ok":true}';
      default:
        throw new Error(`Unknown IPC method: ${method}`);
    }
  }

  private sendResponse(client: socket.LocalSocketConnection, resp: IpcResponse): void {
    const payload = JSON.stringify(resp) + '\n';
    const bytes = this.encoder.encodeInto(payload);
    client.send({ data: bytes.buffer }).catch(() => {
      // Ignore broken client pipe
    });
  }

  private cleanupSocketFile(): void {
    if (!this.sockPath) {
      return;
    }
    try {
      if (fileIo.accessSync(this.sockPath)) {
        fileIo.unlinkSync(this.sockPath);
      }
    } catch {
      // Ignore
    }
  }

  private async shutdown(): Promise<void> {
    this.isStartingOrRunning = false;
    try {
      libMihuNapi.stopCore();
    } catch {
      // Ignore
    }
    this.clients.forEach((c: socket.LocalSocketConnection) => {
      try {
        c.off('message');
        c.off('close');
        c.close();
      } catch {
        // Ignore
      }
    });
    this.clients.clear();
    this.rxBuffers.clear();

    if (this.server) {
      try {
        this.server.off('connect');
      } catch {
        // Ignore
      }
      this.server = undefined;
    }

    if (this.vpnConnection) {
      try {
        await this.vpnConnection.destroy();
      } catch {
        // Ignore
      }
      this.vpnConnection = undefined;
    }
    this.cleanupSocketFile();
  }

  onDestroy(): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'MihuVpnAbility onDestroy');
    this.shutdown();
  }
}
